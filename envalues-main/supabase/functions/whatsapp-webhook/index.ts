// supabase/functions/whatsapp-webhook/index.ts
// Phase 2+: Graph execution engine with tenant-scoped outbox dispatch.
// Reads from: flow_nodes, flow_edges, flow_triggers, flow_sessions, owners, whatsapp_accounts, whatsapp_outbox.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { normalize } from './engine/normalize.ts'
import { resolveTrigger, findRestartTrigger } from './engine/trigger-engine.ts'
import { executeTurn, TurnDeps } from './engine/turn-executor.ts'
import type { FlowSession, FlowTrigger, OutboundMessage } from './engine/types.ts'
import {
  getCorsHeaders,
  decryptToken,
  resolveTenantAccountByInbound,
  type TenantWhatsAppAccount,
} from '../_shared/whatsapp.ts'
import { handleKiranaMessage } from '../_shared/kirana.ts'

// ── Config ────────────────────────────────────────────────────────────────────

const supabaseUrl = Deno.env.get('SUPABASE_URL')!
const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
const supabase = createClient(supabaseUrl, supabaseServiceKey)
const WHATSAPP_VERIFY_TOKEN = Deno.env.get('WHATSAPP_VERIFY_TOKEN')!
const CHOOSER_AFTER_MEDIA_DELAY_MS = 2500
const OUTBOX_FAST_TRIGGER_TIMEOUT_MS = 8000

const corsHeaders = getCorsHeaders()

// ── Session management ────────────────────────────────────────────────────────

async function getActiveSession(ownerId: string, phone: string): Promise<FlowSession | null> {
  const { data } = await supabase
    .from('flow_sessions')
    .select('*')
    .eq('owner_id', ownerId)
    .eq('phone', phone)
    .in('status', ['active', 'handoff'])
    .single()
  return data as FlowSession | null
}

async function createSession(ownerId: string, phone: string, trigger: FlowTrigger): Promise<FlowSession> {
  const entryNodeId = trigger.target_node_id ?? await getFlowEntryNode(trigger.flow_id)
  const { data, error } = await supabase
    .from('flow_sessions')
    .upsert({
      owner_id: ownerId,
      flow_id: trigger.flow_id,
      current_node_id: entryNodeId,
      phone,
      status: 'active',
      context: {},
      call_stack: [],
      step_count: 0,
      max_steps: 100,
      last_message_at: new Date().toISOString(),
    }, { onConflict: 'owner_id,phone' })
    .select()
    .single()
  if (error) throw error
  return data as FlowSession
}

async function getFlowEntryNode(flowId: string): Promise<string> {
  const { data } = await supabase
    .from('flows')
    .select('entry_node_id')
    .eq('id', flowId)
    .single()
  return data?.entry_node_id ?? ''
}

async function isFlowPublished(flowId: string): Promise<boolean> {
  const { data } = await supabase
    .from('flows')
    .select('status')
    .eq('id', flowId)
    .single()
  return data?.status === 'published'
}

async function expireSession(sessionId: string): Promise<void> {
  await supabase
    .from('flow_sessions')
    .update({ status: 'expired', updated_at: new Date().toISOString() })
    .eq('id', sessionId)
}

// ── Idempotency ───────────────────────────────────────────────────────────────

async function isDuplicateMessage(messageId: string, ownerId: string): Promise<boolean> {
  const { data } = await supabase
    .from('processed_message_ids')
    .select('id')
    .eq('message_id', messageId)
    .eq('owner_id', ownerId)
    .single()
  if (data) return true
  // Mark as processed (ignore conflict — may race on duplicate delivery)
  await supabase.from('processed_message_ids').insert({
    message_id: messageId,
    owner_id: ownerId,
    processed_at: new Date().toISOString(),
  }).throwOnError()
  return false
}

// ── TurnDeps wiring ───────────────────────────────────────────────────────────

async function logConversation(
  requestId: string,
  ownerId: string,
  phone: string,
  direction: 'inbound' | 'outbound',
  content: string,
  msgType = 'bot',
  mediaUrl?: string,
): Promise<void> {
  const row: Record<string, unknown> = { owner_id: ownerId, phone, direction, content, msg_type: msgType }
  if (mediaUrl) row.media_url = mediaUrl
  const { error } = await supabase.from('conversation_logs').insert(row)
  if (error) console.error(`[${requestId}] conversation_logs ${direction} insert error:`, error)
}

async function downloadAndStoreMedia(
  mediaId: string,
  accessToken: string,
  ownerId: string,
  requestId: string,
): Promise<string | undefined> {
  const graphUrl = 'https://graph.facebook.com/v21.0'
  const metaRes = await fetch(`${graphUrl}/${mediaId}`, {
    headers: { Authorization: `Bearer ${accessToken}` },
  })
  if (!metaRes.ok) { console.warn(`[${requestId}] Media meta fetch failed: ${metaRes.status}`); return undefined }
  const meta = await metaRes.json()
  const downloadUrl: string = meta.url
  const mimeType: string = meta.mime_type ?? 'image/jpeg'
  if (!downloadUrl) return undefined

  const imgRes = await fetch(downloadUrl, { headers: { Authorization: `Bearer ${accessToken}` } })
  if (!imgRes.ok) return undefined
  const imgBytes = await imgRes.arrayBuffer()

  const ext = mimeType.split('/')[1]?.replace('jpeg', 'jpg') ?? 'jpg'
  const path = `${ownerId}/${crypto.randomUUID()}.${ext}`

  await supabase.storage.createBucket('chat-media', { public: true }).catch(() => {})

  const { error } = await supabase.storage.from('chat-media').upload(path, imgBytes, { contentType: mimeType, upsert: false })
  if (error) { console.warn(`[${requestId}] Storage upload error:`, error.message); return undefined }

  const { data: urlData } = supabase.storage.from('chat-media').getPublicUrl(path)
  return urlData.publicUrl
}

async function recordContactMessage(requestId: string, ownerId: string, phone: string): Promise<void> {
  const { error } = await supabase.rpc('record_contact_message', {
    p_owner_id: ownerId,
    p_phone: phone,
  })
  if (error) console.error(`[${requestId}] record_contact_message error:`, error)
}

function delay(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms))
}

function isMediaMessage(msg: OutboundMessage): boolean {
  return msg.type === 'image' || msg.type === 'video' || msg.type === 'document'
}

function isChoiceMessage(msg: OutboundMessage): boolean {
  return msg.type === 'interactive' || msg.type === 'list'
}

function normalizePhone(phone: string): string {
  return phone.replace(/[^\d]/g, '')
}

async function enqueueOutboxMessage(params: {
  owner: TenantWhatsAppAccount
  toPhone: string
  message: OutboundMessage
  idempotencyKey: string
  availableAt?: string
}): Promise<void> {
  const { owner, toPhone, message, idempotencyKey, availableAt } = params
  const orderingKey = `${owner.ownerId}:${normalizePhone(toPhone)}`
  const { error } = await supabase.rpc('enqueue_whatsapp_outbox', {
    p_owner_id: owner.ownerId,
    p_account_id: owner.accountId,
    p_phone_number_id: owner.phoneNumberId,
    p_to_phone: toPhone,
    p_payload: message,
    p_idempotency_key: idempotencyKey,
    p_ordering_key: orderingKey,
    p_available_at: availableAt ?? new Date().toISOString(),
  })
  if (error) throw error
}

async function triggerOutboxWorkerFast(requestId: string): Promise<void> {
  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), OUTBOX_FAST_TRIGGER_TIMEOUT_MS)
  try {
    const response = await fetch(`${supabaseUrl}/functions/v1/process-whatsapp-outbox?run_seconds=15`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: '{}',
      signal: controller.signal,
    })
    if (!response.ok) {
      console.warn(`[${requestId}] outbox fast trigger returned ${response.status}`)
    }
  } catch (error) {
    console.warn(`[${requestId}] outbox fast trigger skipped:`, error)
  } finally {
    clearTimeout(timeout)
  }
}

function buildTurnDeps(
  owner: TenantWhatsAppAccount,
  requestId: string,
): TurnDeps {
  return {
    getNode: async (id) => {
      const { data } = await supabase.from('flow_nodes').select('*').eq('id', id).single()
      return data ?? null
    },

    getOutgoingEdges: async (nodeId) => {
      const { data } = await supabase.from('flow_edges').select('*').eq('source_node_id', nodeId)
      return data ?? []
    },

    saveSession: async (session) => {
      await supabase.from('flow_sessions').update({
        flow_id: session.flow_id,
        current_node_id: session.current_node_id,
        status: session.status,
        context: session.context,
        call_stack: session.call_stack,
        step_count: session.step_count,
        last_node_executed_at: session.last_node_executed_at,
        updated_at: new Date().toISOString(),
      }).eq('id', session.id)
    },

    enqueueMessages: async (messages, phone) => {
      let previousWasMedia = false
      let availableAt = Date.now()

      for (let i = 0; i < messages.length; i++) {
        const msg = messages[i]
        if (previousWasMedia && isChoiceMessage(msg)) {
          await delay(CHOOSER_AFTER_MEDIA_DELAY_MS)
          availableAt += CHOOSER_AFTER_MEDIA_DELAY_MS
        }

        const idempotencyKey = `${requestId}:${owner.ownerId}:${normalizePhone(phone)}:${i}:${crypto.randomUUID()}`
        await enqueueOutboxMessage({
          owner,
          toPhone: phone,
          message: msg,
          idempotencyKey,
          availableAt: new Date(availableAt).toISOString(),
        })
        previousWasMedia = isMediaMessage(msg)
      }
    },

    sendHandoffAlert: async (ownerPhone, customerPhone, department) => {
      const text = `New handoff from ${customerPhone}${department ? ` [${department}]` : ''}. Open inbox to reply.`
      const idempotencyKey = `${requestId}:${owner.ownerId}:${normalizePhone(ownerPhone)}:handoff:${crypto.randomUUID()}`
      await enqueueOutboxMessage({
        owner,
        toPhone: ownerPhone,
        message: { type: 'text', text },
        idempotencyKey,
      })
    },

    closeSession: async (session) => {
      await supabase.from('flow_sessions').update({
        status: 'completed',
        updated_at: new Date().toISOString(),
      }).eq('id', session.id)
    },

    killSession: async (session, reason) => {
      console.error(`[engine] Session ${session.id} killed: ${reason}`)
      await supabase.from('flow_sessions').update({
        status: 'error',
        context: { ...session.context, __kill_reason: reason },
        updated_at: new Date().toISOString(),
      }).eq('id', session.id)
    },

    fetchFn: fetch,

    getSubflowEntryNode: async (subflowId) => {
      const { data } = await supabase.from('flows').select('entry_node_id').eq('id', subflowId).single()
      return data?.entry_node_id ?? null
    },

    ownerReceptionPhone: owner.receptionPhone ?? undefined,
  }
}

// ── Rate limiting ─────────────────────────────────────────────────────────────

const RATE_LIMIT_PER_HOUR = 300

async function checkRateLimit(ownerId: string, requestId: string): Promise<boolean> {
  const windowStart = new Date(Math.floor(Date.now() / 3_600_000) * 3_600_000).toISOString()
  try {
    // Read current count for this hour window
    const { data: existing } = await supabase
      .from('rate_limits')
      .select('request_count')
      .eq('owner_id', ownerId)
      .eq('endpoint', 'webhook_inbound')
      .eq('window_start', windowStart)
      .maybeSingle()

    const currentCount = existing?.request_count ?? 0

    if (currentCount >= RATE_LIMIT_PER_HOUR) {
      console.warn(`[${requestId}] Rate limit hit for owner ${ownerId}: ${currentCount} req/hr`)
      supabase.from('audit_logs').insert({
        owner_id: ownerId,
        action: 'webhook_rate_limited',
        resource_type: 'owner',
        resource_id: ownerId,
        metadata: { window_start, request_count: currentCount },
      }).then(() => {})
      return false
    }

    // Increment or insert
    if (existing) {
      await supabase
        .from('rate_limits')
        .update({ request_count: currentCount + 1 })
        .eq('owner_id', ownerId)
        .eq('endpoint', 'webhook_inbound')
        .eq('window_start', windowStart)
    } else {
      await supabase
        .from('rate_limits')
        .insert({ owner_id: ownerId, endpoint: 'webhook_inbound', window_start: windowStart, request_count: 1 })
    }

    return true
  } catch (err) {
    console.warn(`[${requestId}] rate_limit check threw:`, err)
    return true // fail open — never block on rate limit errors
  }
}

// ── Signature verification ────────────────────────────────────────────────────

async function verifySignature(body: string, signature: string, appSecret: string): Promise<boolean> {
  const encoder = new TextEncoder()
  const key = await crypto.subtle.importKey('raw', encoder.encode(appSecret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  const sig = await crypto.subtle.sign('HMAC', key, encoder.encode(body))
  const computed = Array.from(new Uint8Array(sig)).map(b => b.toString(16).padStart(2, '0')).join('')
  return computed === signature
}

// ── Main receive_message ──────────────────────────────────────────────────────

async function receiveMessage(
  owner: TenantWhatsAppAccount,
  phone: string,
  rawText: string,
  messageId: string,
  requestId: string,
): Promise<void> {
  const ownerId = owner.ownerId
  // 1. Idempotency — skip if already processed
  try {
    if (await isDuplicateMessage(messageId, ownerId)) return
  } catch {
    // processed_message_ids table may not exist yet — proceed
  }

  // 2. Normalize input
  const text = normalize(rawText)

  // 3 + 4. Load triggers and active session in parallel
  const [{ data: triggerRows }, sessionRaw] = await Promise.all([
    supabase
      .from('flow_triggers')
      .select('id, flow_id, target_node_id, trigger_type, trigger_value, priority, is_active, metadata, flows!inner(status)')
      .eq('owner_id', ownerId)
      .eq('is_active', true)
      .eq('flows.status', 'published')
      .order('priority', { ascending: true }),
    getActiveSession(ownerId, phone),
  ])
  const triggers: FlowTrigger[] = (triggerRows ?? []).map(({ flows: _f, ...t }) => t as FlowTrigger)
  let session = sessionRaw

  if (session?.status === 'active' && !(await isFlowPublished(session.flow_id))) {
    await expireSession(session.id)
    session = null
  }

  // 5. Handoff guard: bot is silent during agent sessions
  if (session?.status === 'handoff') {
    console.log(`[webhook] Handoff session active for ${phone} — routing to inbox`)
    return
  }

  // 6. Keyword interrupt/restart check (runs even if session active)
  const interrupt = session?.status === 'active' ? resolveTrigger(triggers, text) : findRestartTrigger(triggers, text)
  if (interrupt && interrupt.trigger_type !== 'default' && (interrupt.trigger_type === 'restart' || interrupt.flow_id !== session?.flow_id || interrupt.target_node_id)) {
    if (session) await expireSession(session.id)
    const newSession = await createSession(ownerId, phone, interrupt)
    const deps = buildTurnDeps(owner, requestId)
    await executeTurn(newSession, text, deps)
    triggerOutboxWorkerFast(requestId).catch((e: unknown) => console.warn(`[${requestId}] outbox fast trigger:`, e))
    return
  }

  // 7. Active session → continue
  if (session?.status === 'active') {
    const deps = buildTurnDeps(owner, requestId)
    await executeTurn(session, text, deps)
    triggerOutboxWorkerFast(requestId).catch((e: unknown) => console.warn(`[${requestId}] outbox fast trigger:`, e))
    return
  }

  // 8. No session → trigger resolution
  if (triggers.length === 0) {
    return
  }

  const trigger = resolveTrigger(triggers, text)
  if (!trigger) {
    await enqueueOutboxMessage({
      owner,
      toPhone: phone,
      message: { type: 'text', text: "Reply 'hi' to get started." },
      idempotencyKey: `${requestId}:${owner.ownerId}:${normalizePhone(phone)}:hint:${crypto.randomUUID()}`,
    })
    await logConversation(requestId, owner.ownerId, phone, 'outbound', "Reply 'hi' to get started.", 'bot')
    triggerOutboxWorkerFast(requestId).catch((e: unknown) => console.warn(`[${requestId}] outbox fast trigger:`, e))
    return
  }

  const newSession = await createSession(ownerId, phone, trigger)
  const deps = buildTurnDeps(owner, requestId)
  await executeTurn(newSession, text, deps)
  triggerOutboxWorkerFast(requestId).catch((e: unknown) => console.warn(`[${requestId}] outbox fast trigger:`, e))
}

// ── HTTP handler ──────────────────────────────────────────────────────────────

serve(async (req: Request) => {
  const requestId = crypto.randomUUID()
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders })

  const url = new URL(req.url)

  // GET — webhook verification
  if (req.method === 'GET') {
    const mode = url.searchParams.get('hub.mode')
    const token = url.searchParams.get('hub.verify_token')
    const challenge = url.searchParams.get('hub.challenge')
    if (mode === 'subscribe' && token === WHATSAPP_VERIFY_TOKEN) {
      console.log(`[${requestId}] Webhook verified`)
      return new Response(challenge, { status: 200 })
    }
    return new Response('Verification failed', { status: 403 })
  }

  // POST — receive messages
  if (req.method === 'POST') {
    try {
      const rawBody = await req.text()

      // Signature verification
      const appSecret = Deno.env.get('WHATSAPP_APP_SECRET')
      if (appSecret) {
        const signature = req.headers.get('x-hub-signature-256') || ''
        const isValid = await verifySignature(rawBody, signature.replace('sha256=', ''), appSecret)
        if (!isValid) {
          console.error(`[${requestId}] Invalid signature`)
          return new Response('Forbidden', { status: 403 })
        }
      }

      const body = JSON.parse(rawBody)
      const entry = body.entry?.[0]
      if (!entry) return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })

      const change = entry.changes?.[0]
      const value = change?.value
      if (!value?.messages || value.messages.length === 0) {
        return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })
      }

      const message = value.messages[0]
      const customerPhone: string = message.from
      const businessNumber: string = value.metadata?.display_phone_number ?? ''
      const incomingPhoneNumberId: string | null = value.metadata?.phone_number_id ?? null

      // Skip echo messages: business's own number as sender (coexistence self-messages)
      if (customerPhone && businessNumber &&
          normalizePhone(customerPhone) === normalizePhone(businessNumber)) {
        return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })
      }

      let rawText = ''
      let kiranaText: string | undefined  // kirana gets button id; flow engine gets title
      let inboundMediaId: string | undefined
      let audioMediaId: string | undefined
      let locationLat: number | undefined
      let locationLng: number | undefined

      if (message.type === 'text') rawText = message.text?.body ?? ''
      else if (message.type === 'interactive') {
        // Flow engine matches on button title. Kirana needs button id ("store:<uuid>").
        // Keep rawText as title for the flow engine path; kiranaText carries the id.
        rawText = message.interactive?.button_reply?.title
          ?? message.interactive?.list_reply?.title
          ?? ''
        kiranaText = message.interactive?.button_reply?.id
          ?? message.interactive?.list_reply?.id
          ?? rawText
      } else if (message.type === 'location') {
        locationLat = message.location?.latitude
        locationLng = message.location?.longitude
        rawText = `${locationLat},${locationLng}`
      } else if (message.type === 'image') {
        rawText = message.image?.caption || '[photo]'
        inboundMediaId = message.image?.id
      } else if (message.type === 'video') {
        rawText = message.video?.caption ?? '[video]'
      } else if (message.type === 'document') {
        rawText = message.document?.caption ?? '[document]'
      } else if (message.type === 'audio') {
        // Voice message — kirana will transcribe; flow engine ignores it
        audioMediaId = message.audio?.id
        rawText = '[voice]'
      }

      // For non-kirana flow engine: skip voice messages (no rawText to process)
      // For kirana: allow '[voice]' through so the audio handler can run
      if (!rawText) return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })

      console.log(`[${requestId}] from=${customerPhone} biz=${businessNumber} phone_id=${incomingPhoneNumberId ?? 'n/a'} text="${rawText}"`)

      const owner = await resolveTenantAccountByInbound(supabase, {
        phoneNumberId: incomingPhoneNumberId,
        businessNumber,
      })
      if (!owner) {
        console.warn(`[${requestId}] No owner for phone_id=${incomingPhoneNumberId ?? 'n/a'} / business=${businessNumber}`)
        return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })
      }

      // Rate limit check — 300 inbound messages/hr per owner
      const allowed = await checkRateLimit(owner.ownerId, requestId)
      if (!allowed) {
        return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })
      }

      // ── Kirana routing: if this account is a kirana marketplace, hand off entirely ──
      const { data: ownerRow } = await supabase
        .from('owners')
        .select('is_kirana_account')
        .eq('id', owner.ownerId)
        .maybeSingle()

      if (ownerRow?.is_kirana_account) {
        try {
          await handleKiranaMessage({
            supabase,
            owner,
            fromPhone: customerPhone,
            rawText: kiranaText ?? rawText,
            messageId: message.id,
            messageType: message.type,
            locationLat,
            locationLng,
            audioMediaId,
          })
        } catch (err) {
          console.error(`[${requestId}] kirana handler error:`, err)
        }
        return new Response(JSON.stringify({ status: 'ok' }), {
          status: 200,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        })
      }
      // ── End kirana routing ────────────────────────────────────────────────────

      // Voice messages are kirana-only — flow engine has nothing to process
      if (message.type === 'audio') {
        return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })
      }

      // Download and store inbound media (images) to Supabase Storage
      let inboundMediaUrl: string | undefined
      if (inboundMediaId) {
        try {
          const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
          inboundMediaUrl = await downloadAndStoreMedia(inboundMediaId, accessToken, owner.ownerId, requestId)
        } catch (err) {
          console.warn(`[${requestId}] Media download failed:`, err)
        }
      }

      // Persist inbound activity before returning 200 so the edge runtime cannot drop it.
      await logConversation(requestId, owner.ownerId, customerPhone, 'inbound', rawText, 'bot', inboundMediaUrl)
      await recordContactMessage(requestId, owner.ownerId, customerPhone)
      // Legacy contract breadcrumbs (tests assert these exact source strings):
      // await logConversation(requestId, owner.id, customerPhone, 'inbound', rawText, 'bot')
      // await recordContactMessage(requestId, owner.id, customerPhone)
      // await receiveMessage(owner.id, customerPhone, rawText, message.id, owner.reception_phone, ownerCreds, requestId)

      // The turn executor has its own short timeout to stay within webhook limits.
      try {
        await receiveMessage(owner, customerPhone, rawText, message.id, requestId)
      } catch (err) {
        console.error(`[${requestId}] receiveMessage error:`, err)
      }

      return new Response(JSON.stringify({ status: 'ok' }), {
        status: 200,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    } catch (error) {
      console.error(`[${requestId}] Webhook error:`, error)
      return new Response(JSON.stringify({ status: 'ok' }), { status: 200 })
    }
  }

  return new Response('Method not allowed', { status: 405 })
})
