// _shared/kirana.ts
// Core kirana marketplace logic — imported by whatsapp-webhook and kirana-handler.

import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { decryptToken, sendWhatsAppApiMessage, type TenantWhatsAppAccount } from './whatsapp.ts'

const GROQ_API_KEY = Deno.env.get('GROQ_API_KEY') || ''
const WHATSAPP_API_URL = 'https://graph.facebook.com/v21.0'
const INITIAL_SEARCH_RADIUS_KM = 10
const MAX_SEARCH_RADIUS_KM = 30
const SEARCH_RADIUS_INCREMENT_KM = 5
const MAX_STORES_SHOWN = 3

// ── Phone normalization ───────────────────────────────────────────────────────

function toE164(phone: string): string {
  const digits = phone.replace(/[^\d]/g, '')
  if (digits.length === 10 && /^[6-9]/.test(digits)) return '91' + digits
  return digits
}

// ── Order ID ──────────────────────────────────────────────────────────────────

function generateOrderId(): string {
  return String(Math.floor(Math.random() * 900) + 100) // 100–999
}

// ── Haversine distance ────────────────────────────────────────────────────────

function haversineKm(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const R = 6371
  const dLat = ((lat2 - lat1) * Math.PI) / 180
  const dLon = ((lon2 - lon1) * Math.PI) / 180
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos((lat1 * Math.PI) / 180) *
      Math.cos((lat2 * Math.PI) / 180) *
      Math.sin(dLon / 2) ** 2
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
}

// ── Groq order parser (LLaMA 3.3 70B) ───────────────────────────────────────

async function parseOrderWithGroq(rawText: string): Promise<string> {
  if (!GROQ_API_KEY) return rawText
  const systemPrompt = `You are an order parser for an Indian kirana (grocery) store.
The customer message may be in Telugu, English, Hindi, or a mix of these languages.

Telugu grocery words: biyyam=rice, palu=milk, nune=oil, uppu=salt, pindi=flour,
pappu=lentils, kodi=chicken, chepa=fish, kura=vegetables, pandu=fruit, venna=butter,
perugu=curd, chaini=sugar, coffee podi=coffee powder, tea podi=tea powder.

Rules:
1. Extract ONLY grocery items and their quantities. Ignore conversational words like "ok", "please", "also", "some changes", "add", "can you", "and", "too", "as well", etc.
2. Fix spelling mistakes (e.g. "sugur"→"sugar", "mlik"→"milk", "rce"→"rice", "oill"→"oil").
3. Standardize units: "1l" or "1 liter" → "1L", "1kg" or "1 kilo" → "1kg", "500g" → "500g".
4. Format as a clean list, one item per line (e.g. "1L Oil", "2kg Sugar", "500g Salt").
5. If no grocery items are found at all, return the original text as-is.

Examples:
- "ok some changes add 1l oil also" → "1L Oil"
- "add 2 kg sugur and mlik 1 ltr" → "2kg Sugar\n1L Milk"
- "biyyam 5kg, palu 2 packets" → "5kg Rice\n2 packets Milk"

Return ONLY the clean item list, nothing else.`
  try {
    const res = await fetch('https://api.groq.com/openai/v1/chat/completions', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${GROQ_API_KEY}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        model: 'llama-3.3-70b-versatile',
        messages: [
          { role: 'system', content: systemPrompt },
          { role: 'user', content: rawText },
        ],
        temperature: 0,
        max_tokens: 300,
      }),
    })
    if (!res.ok) return rawText
    const data = await res.json()
    return data?.choices?.[0]?.message?.content?.trim() || rawText
  } catch {
    return rawText
  }
}

// ── Audio transcription (Groq Whisper) ───────────────────────────────────────

async function downloadAudioFromWhatsApp(
  mediaId: string,
  accessToken: string,
): Promise<{ bytes: ArrayBuffer; mimeType: string } | null> {
  const graphUrl = 'https://graph.facebook.com/v21.0'
  const metaRes = await fetch(`${graphUrl}/${mediaId}`, {
    headers: { Authorization: `Bearer ${accessToken}` },
  })
  if (!metaRes.ok) {
    console.error(`[kirana-audio] WhatsApp media meta fetch failed: ${metaRes.status}`)
    return null
  }
  const meta = await metaRes.json()
  const downloadUrl: string = meta.url
  const mimeType: string = meta.mime_type ?? 'audio/ogg'
  console.log(`[kirana-audio] Downloading audio mediaId=${mediaId} mimeType=${mimeType}`)
  if (!downloadUrl) {
    console.error('[kirana-audio] No download URL in WhatsApp media meta')
    return null
  }
  const audioRes = await fetch(downloadUrl, {
    headers: { Authorization: `Bearer ${accessToken}` },
  })
  if (!audioRes.ok) {
    console.error(`[kirana-audio] Audio download failed: ${audioRes.status}`)
    return null
  }
  const bytes = await audioRes.arrayBuffer()
  console.log(`[kirana-audio] Audio downloaded: ${bytes.byteLength} bytes`)
  return { bytes, mimeType }
}

type TranscribeResult =
  | { text: string; errorType: null }
  | { text: null; errorType: 'background_noise' | 'audio_error' }

async function transcribeAudioWithGroq(
  bytes: ArrayBuffer,
  mimeType: string,
): Promise<TranscribeResult> {
  if (!GROQ_API_KEY) {
    console.error('[kirana-audio] GROQ_API_KEY not set')
    return { text: null, errorType: 'audio_error' }
  }

  const cleanMimeType = mimeType.split(';')[0].trim()

  try {
    // Step 1: Transcribe with Groq Whisper Large v3
    const formData = new FormData()
    const blob = new Blob([bytes], { type: cleanMimeType })
    formData.append('file', blob, 'audio.ogg')
    formData.append('model', 'whisper-large-v3')
    formData.append('response_format', 'text')
    // No language set — Whisper auto-detects Telugu/English/Hindi

    const transcribeRes = await fetch('https://api.groq.com/openai/v1/audio/transcriptions', {
      method: 'POST',
      headers: { Authorization: `Bearer ${GROQ_API_KEY}` },
      body: formData,
    })

    if (!transcribeRes.ok) {
      const errBody = await transcribeRes.text()
      console.error(`[kirana-audio] Groq Whisper error ${transcribeRes.status}: ${errBody}`)
      return { text: null, errorType: 'audio_error' }
    }

    const rawTranscription = (await transcribeRes.text()).trim()
    console.log(`[kirana-audio] Groq transcription: "${rawTranscription}"`)

    if (!rawTranscription || rawTranscription.length < 2) {
      return { text: null, errorType: 'background_noise' }
    }

    // Step 2: Parse transcription into structured order list using LLaMA
    const parsedOrder = await parseOrderWithGroq(rawTranscription)
    return { text: parsedOrder, errorType: null }

  } catch (err) {
    console.error('[kirana-audio] Groq transcribe exception:', err)
    return { text: null, errorType: 'audio_error' }
  }
}

// ── DB helpers ────────────────────────────────────────────────────────────────

async function getSession(supabase: SupabaseClient, ownerId: string, customerPhone: string) {
  const { data } = await supabase
    .from('kirana_sessions')
    .select('*')
    .eq('owner_id', ownerId)
    .eq('customer_phone', customerPhone)
    .maybeSingle()
  return data
}

async function getSessionByOrderId(supabase: SupabaseClient, ownerId: string, orderId: string) {
  const { data } = await supabase
    .from('kirana_sessions')
    .select('*')
    .eq('owner_id', ownerId)
    .eq('order_id', orderId)
    .maybeSingle()
  return data
}

async function getSessionBySecondaryOrderId(supabase: SupabaseClient, ownerId: string, orderId: string) {
  const { data } = await supabase
    .from('kirana_sessions')
    .select('*')
    .eq('owner_id', ownerId)
    .eq('secondary_order_id', orderId)
    .maybeSingle()
  return data
}

async function upsertSession(
  supabase: SupabaseClient,
  ownerId: string,
  customerPhone: string,
  patch: Record<string, unknown>,
) {
  const { data, error } = await supabase
    .from('kirana_sessions')
    .upsert(
      { owner_id: ownerId, customer_phone: customerPhone, ...patch },
      { onConflict: 'owner_id,customer_phone' },
    )
    .select()
    .single()
  if (error) throw error
  return data
}

async function logConv(
  supabase: SupabaseClient,
  params: {
    ownerId: string
    sessionId: string | null
    storeId: string | null
    customerPhone: string
    direction: 'inbound' | 'outbound'
    actor: 'customer' | 'owner' | 'system'
    body: string
    metaMessageId?: string
  },
) {
  await supabase.from('kirana_conversations').insert({
    owner_id: params.ownerId,
    session_id: params.sessionId,
    store_id: params.storeId,
    customer_phone: params.customerPhone,
    direction: params.direction,
    actor: params.actor,
    body: params.body,
    meta_message_id: params.metaMessageId ?? null,
  })
}

async function isDuplicate(supabase: SupabaseClient, metaMessageId: string): Promise<boolean> {
  const { data } = await supabase
    .from('kirana_conversations')
    .select('id')
    .eq('meta_message_id', metaMessageId)
    .maybeSingle()
  return !!data
}

async function findNearbyStores(
  supabase: SupabaseClient,
  ownerId: string,
  lat: number,
  lng: number,
  alreadyShown: string[],
  radiusKm: number,
) {
  const { data: stores } = await supabase
    .from('kirana_stores')
    .select('*')
    .eq('owner_id', ownerId)
    .eq('status', 'active')
  if (!stores) return []
  return stores
    .filter((s) => !alreadyShown.includes(s.id))
    .map((s) => ({ ...s, distKm: haversineKm(lat, lng, Number(s.latitude), Number(s.longitude)) }))
    .filter((s) => s.distKm <= radiusKm)
    .sort((a, b) => a.distKm - b.distKm)
    .slice(0, MAX_STORES_SHOWN)
}

export async function findStoreByOwnerPhone(supabase: SupabaseClient, ownerId: string, phone: string) {
  const digits = phone.replace(/[^\d]/g, '')
  const variants = new Set<string>([digits])
  if (digits.length === 12 && digits.startsWith('91')) {
    variants.add(digits.slice(2))
    variants.add('+' + digits)
  } else if (digits.length === 10 && /^[6-9]/.test(digits)) {
    variants.add('91' + digits)
    variants.add('+91' + digits)
  }
  for (const variant of variants) {
    const { data } = await supabase
      .from('kirana_stores')
      .select('*')
      .eq('owner_id', ownerId)
      .eq('status', 'active')
      .eq('owner_whatsapp', variant)
      .maybeSingle()
    if (data) return data
  }
  return null
}

// ── Send helpers ──────────────────────────────────────────────────────────────

async function sendText(owner: TenantWhatsAppAccount, to: string, text: string) {
  const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
  await sendWhatsAppApiMessage({ accessToken, phoneNumberId: owner.phoneNumberId, to, message: { type: 'text', text } })
}

async function sendLocation(
  owner: TenantWhatsAppAccount,
  to: string,
  lat: number,
  lng: number,
  name: string,
  address?: string,
) {
  const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
  await fetch(`${WHATSAPP_API_URL}/${owner.phoneNumberId}/messages`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${accessToken}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      messaging_product: 'whatsapp',
      to,
      type: 'location',
      location: { latitude: lat, longitude: lng, name, address: address ?? '' },
    }),
  })
}

async function sendButtons(
  owner: TenantWhatsAppAccount,
  to: string,
  body: string,
  buttons: Array<{ id: string; title: string }>,
) {
  const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
  await sendWhatsAppApiMessage({
    accessToken,
    phoneNumberId: owner.phoneNumberId,
    to,
    message: { type: 'interactive', body, buttons },
  })
}

async function sendStoreList(
  owner: TenantWhatsAppAccount,
  customerPhone: string,
  stores: Array<{ id: string; store_name: string; address?: string; distKm: number }>,
) {
  const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
  if (stores.length === 1) {
    const s = stores[0]
    await sendWhatsAppApiMessage({
      accessToken,
      phoneNumberId: owner.phoneNumberId,
      to: customerPhone,
      message: {
        type: 'interactive',
        body: `We found a store near you:\n\n*${s.store_name}*\n${s.address ?? ''}\n(${s.distKm.toFixed(1)} km away)\n\nSend your order and we'll forward it!`,
        buttons: [{ id: `store:${s.id}`, title: 'Order from here' }],
      },
    })
    return
  }
  const rows = stores.map((s) => ({
    id: `store:${s.id}`,
    title: s.store_name.slice(0, 24),
    description: `${s.address?.slice(0, 50) ?? ''} (${s.distKm.toFixed(1)} km)`.trim(),
  }))
  await sendWhatsAppApiMessage({
    accessToken,
    phoneNumberId: owner.phoneNumberId,
    to: customerPhone,
    message: {
      type: 'list',
      body: `We found ${stores.length} kirana stores near you. Which one would you like to order from?`,
      list: { buttonText: 'View stores', sections: [{ title: 'Nearby Stores', rows }] },
    },
  })
}

// ── Modification action handlers ──────────────────────────────────────────────

async function handleModAccept(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string; owner_whatsapp: string },
  orderId: string,
) {
  const session = await getSessionByOrderId(supabase, owner.ownerId, orderId)
  if (!session) return
  const pending = session.pending_modification
  if (!pending) return

  const updatedOrder = session.last_order_text
    ? `${session.last_order_text}\n${pending} *(added)*`
    : pending

  await upsertSession(supabase, owner.ownerId, session.customer_phone, {
    last_order_text: updatedOrder,
    pending_modification: null,
  })

  // Send owner the revised order + Order Ready / Running Late buttons again
  await sendButtons(owner, toE164(store.owner_whatsapp),
    `✅ Change accepted!\n\nUpdated Order #${orderId}:\n${updatedOrder}\n\nTap when ready to notify the customer:`,
    [
      { id: `ready:${orderId}`, title: '📦 Order Ready' },
      { id: `late:${orderId}`, title: '⏰ Running Late' },
    ],
  )

  // Send customer the revised order
  await sendText(owner, session.customer_phone,
    `✅ *${store.store_name}* accepted your change!\n\nUpdated Order #${orderId}:\n${updatedOrder}\n\nThey will notify you when it's ready. 🎉`)

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Modification accepted. Updated order: ${updatedOrder}`,
  })
}

async function handleModDecline(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string; owner_whatsapp: string },
  orderId: string,
) {
  const session = await getSessionByOrderId(supabase, owner.ownerId, orderId)
  if (!session) return
  const pending = session.pending_modification ?? 'that item'

  // Keep pending_modification set — customer may pick "Find other store" and needs it
  // Send owner back Order Ready / Running Late (original order continues)
  await sendButtons(owner, toE164(store.owner_whatsapp),
    `❌ Change declined. Original Order #${orderId} continues:\n${session.last_order_text ?? ''}\n\nTap when ready:`,
    [
      { id: `ready:${orderId}`, title: '📦 Order Ready' },
      { id: `late:${orderId}`, title: '⏰ Running Late' },
    ],
  )

  // Ask customer what they'd like to do
  await sendButtons(owner, session.customer_phone,
    `Sorry, *${store.store_name}* couldn't add *${pending}* to your order.\n\nYour original order is still being prepared there. What would you like to do?`,
    [
      { id: `modfind:${orderId}`, title: '🔍 Find other store' },
      { id: `modkeep:${orderId}`, title: '✅ No thanks' },
    ],
  )

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Modification declined for: ${pending}`,
  })
}

// ── Secondary order handlers ───────────────────────────────────────────────────

async function handleSecAccept(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string; owner_whatsapp: string },
  orderId: string,
) {
  const session = await getSessionBySecondaryOrderId(supabase, owner.ownerId, orderId)
  if (!session) return

  await upsertSession(supabase, owner.ownerId, session.customer_phone, {
    secondary_order_state: 'accepted',
  })

  await sendButtons(owner, toE164(store.owner_whatsapp),
    `✅ Order #${orderId} accepted!\n\nTap when ready to notify the customer:`,
    [
      { id: `sec_ready:${orderId}`, title: '📦 Order Ready' },
      { id: `sec_late:${orderId}`, title: '⏰ Running Late' },
    ],
  )

  await sendText(owner, session.customer_phone,
    `✅ Order #${orderId} accepted by *${store.store_name}*!\n\nThey will notify you when it's ready.`)

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Secondary order #${orderId} accepted by ${store.store_name}`,
  })
}

async function handleSecDecline(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string },
  orderId: string,
) {
  const session = await getSessionBySecondaryOrderId(supabase, owner.ownerId, orderId)
  if (!session) return

  await upsertSession(supabase, owner.ownerId, session.customer_phone, {
    secondary_order_id: null,
    secondary_store_id: null,
    secondary_order_state: null,
    pending_modification: null,
  })

  await sendText(owner, session.customer_phone,
    `Sorry, *${store.store_name}* couldn't fulfil Order #${orderId}.\n\nYour original order is still being prepared at your first store. ✅`)

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Secondary order #${orderId} declined by ${store.store_name}`,
  })
}

async function handleSecReady(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string; latitude: number; longitude: number; address?: string },
  orderId: string,
) {
  const session = await getSessionBySecondaryOrderId(supabase, owner.ownerId, orderId)
  if (!session) return

  await upsertSession(supabase, owner.ownerId, session.customer_phone, {
    secondary_order_state: 'ready',
  })

  await sendText(owner, session.customer_phone,
    `🎉 Your Order #${orderId} is ready at *${store.store_name}*!\n\nHere's where to pick it up 👇`)

  await sendLocation(owner, session.customer_phone,
    Number(store.latitude), Number(store.longitude), store.store_name, store.address)

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Secondary order #${orderId} ready — location sent`,
  })
}

async function handleSecLate(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string; owner_whatsapp: string },
  orderId: string,
  mins?: string,
) {
  if (!mins) {
    await sendButtons(owner, toE164(store.owner_whatsapp),
      `How long will Order #${orderId} take?`,
      [
        { id: `sec_late:${orderId}:10`, title: '10 mins' },
        { id: `sec_late:${orderId}:20`, title: '20 mins' },
        { id: `sec_late:${orderId}:30`, title: '30 mins' },
      ],
    )
    return
  }
  const session = await getSessionBySecondaryOrderId(supabase, owner.ownerId, orderId)
  if (!session) return
  await sendText(owner, session.customer_phone,
    `⏰ Your Order #${orderId} from *${store.store_name}* will be ready in about *${mins} minutes*. We'll notify you!`)
}

// ── Owner action handlers ─────────────────────────────────────────────────────

async function handleAccept(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string; owner_whatsapp: string },
  orderId: string,
) {
  const session = await getSessionByOrderId(supabase, owner.ownerId, orderId)
  if (!session) return

  await upsertSession(supabase, owner.ownerId, session.customer_phone, { state: 'accepted' })

  // Tell customer
  await sendText(owner, session.customer_phone,
    `✅ Order #${orderId} accepted by *${store.store_name}*!\n\nThey will notify you when it's ready.`)

  // Give owner the next action buttons
  await sendButtons(owner, toE164(store.owner_whatsapp),
    `Order #${orderId} accepted ✅\nTap when ready to notify the customer:`,
    [
      { id: `ready:${orderId}`, title: '📦 Order Ready' },
      { id: `late:${orderId}`, title: '⏰ Running Late' },
    ],
  )

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Order #${orderId} accepted by ${store.store_name}`,
  })
}

async function handleDecline(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string },
  orderId: string,
) {
  const session = await getSessionByOrderId(supabase, owner.ownerId, orderId)
  if (!session) return

  const storesShown = [...(session.stores_shown ?? []), store.id]

  // Try to find other nearby stores if we have location
  const lat = session.customer_lat ? Number(session.customer_lat) : null
  const lng = session.customer_lng ? Number(session.customer_lng) : null

  if (lat && lng) {
    let nearbyStores: any[] = []
    let radius = INITIAL_SEARCH_RADIUS_KM
    while (nearbyStores.length === 0 && radius <= MAX_SEARCH_RADIUS_KM) {
      nearbyStores = await findNearbyStores(supabase, owner.ownerId, lat, lng, storesShown, radius)
      if (nearbyStores.length === 0) radius += SEARCH_RADIUS_INCREMENT_KM
    }

    await upsertSession(supabase, owner.ownerId, session.customer_phone, {
      state: 'discovering',
      selected_store_id: null,
      order_id: null,
      stores_shown: storesShown,
    })

    if (nearbyStores.length > 0) {
      await sendText(owner, session.customer_phone,
        `Sorry, *${store.store_name}* couldn't take your order.\n\nHere are other stores near you:`)
      await sendStoreList(owner, session.customer_phone, nearbyStores)
    } else {
      await sendText(owner, session.customer_phone,
        `Sorry, *${store.store_name}* couldn't take your order and no other stores are available right now.\n\nPlease try again later.`)
    }
  } else {
    await upsertSession(supabase, owner.ownerId, session.customer_phone, {
      state: 'discovering',
      selected_store_id: null,
      order_id: null,
      stores_shown: storesShown,
    })
    await sendText(owner, session.customer_phone,
      `Sorry, *${store.store_name}* couldn't take your order.\n\nShare your location again to find another store nearby.`)
  }

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Order #${orderId} declined by ${store.store_name}`,
  })
}

async function handleOrderReady(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string; latitude: number; longitude: number; address?: string },
  orderId: string,
) {
  const session = await getSessionByOrderId(supabase, owner.ownerId, orderId)
  if (!session) return

  await upsertSession(supabase, owner.ownerId, session.customer_phone, { state: 'ready' })

  await sendText(owner, session.customer_phone,
    `🎉 Your order #${orderId} is ready!\n\n*${store.store_name}* is waiting for you.\n\nHere's the location to pick up your order 👇`)

  await sendLocation(
    owner,
    session.customer_phone,
    Number(store.latitude),
    Number(store.longitude),
    store.store_name,
    store.address,
  )

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Order #${orderId} ready — location sent to customer`,
  })
}

async function handleLateOptions(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; owner_whatsapp: string },
  orderId: string,
) {
  await sendButtons(owner, toE164(store.owner_whatsapp),
    `How long will order #${orderId} take?`,
    [
      { id: `late:${orderId}:10`, title: '10 mins' },
      { id: `late:${orderId}:20`, title: '20 mins' },
      { id: `late:${orderId}:30`, title: '30 mins' },
    ],
  )
}

async function handleLateTime(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: { id: string; store_name: string },
  orderId: string,
  mins: string,
) {
  const session = await getSessionByOrderId(supabase, owner.ownerId, orderId)
  if (!session) return

  await sendText(owner, session.customer_phone,
    `⏰ Your order #${orderId} from *${store.store_name}* will be ready in about *${mins} minutes*.\n\nWe'll notify you when it's ready!`)

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
    customerPhone: session.customer_phone, direction: 'outbound', actor: 'system',
    body: `Order #${orderId} running late — ${mins} mins`,
  })
}

// ── Owner message router ──────────────────────────────────────────────────────

async function handleOwnerMessage(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  store: any,
  text: string,
  messageId: string,
) {
  if (await isDuplicate(supabase, messageId)) return

  await logConv(supabase, {
    ownerId: owner.ownerId, sessionId: null, storeId: store.id,
    customerPhone: 'owner', direction: 'inbound', actor: 'owner',
    body: text, metaMessageId: messageId,
  })

  // Button replies: "accept:142" / Text replies: "accept 142" / Short: "accept" or "yes"
  const colonMatch = text.match(/^(accept|decline|ready|late|modaccept|moddecline|sec_accept|sec_decline|sec_ready|sec_late):(\d+)(?::(\d+))?$/)
  const spaceMatch = text.match(/^(accept|decline|ready|late|modaccept|moddecline|sec_accept|sec_decline|sec_ready|sec_late)\s+(\d+)(?:\s+(\d+))?$/i)
  const m = colonMatch || spaceMatch

  if (m) {
    const action = m[1].toLowerCase()
    const orderId = m[2]
    const extra = m[3]
    if (action === 'accept') { await handleAccept(supabase, owner, store, orderId); return }
    if (action === 'decline') { await handleDecline(supabase, owner, store, orderId); return }
    if (action === 'ready') { await handleOrderReady(supabase, owner, store, orderId); return }
    if (action === 'late') {
      if (extra) { await handleLateTime(supabase, owner, store, orderId, extra) }
      else { await handleLateOptions(supabase, owner, store, orderId) }
      return
    }
    if (action === 'modaccept') { await handleModAccept(supabase, owner, store, orderId); return }
    if (action === 'moddecline') { await handleModDecline(supabase, owner, store, orderId); return }
    if (action === 'sec_accept') { await handleSecAccept(supabase, owner, store, orderId); return }
    if (action === 'sec_decline') { await handleSecDecline(supabase, owner, store, orderId); return }
    if (action === 'sec_ready') { await handleSecReady(supabase, owner, store, orderId); return }
    if (action === 'sec_late') {
      await handleSecLate(supabase, owner, store, orderId, extra)
      return
    }
  }

  // Short replies with no order number
  const shortAccept = /^(accept|yes|ok|confirm|ha|haa|ayya|okay)$/i.test(text)
  const shortDecline = /^(decline|no|cancel|reject|ledu|vaddhu)$/i.test(text)
  const shortReady = /^(ready|done|complete|tayar)$/i.test(text)

  if (shortAccept || shortDecline) {
    const { data: pendingOrders } = await supabase
      .from('kirana_sessions')
      .select('*')
      .eq('owner_id', owner.ownerId)
      .eq('selected_store_id', store.id)
      .eq('state', 'awaiting_reply')
      .order('forwarded_at', { ascending: false })

    if (pendingOrders && pendingOrders.length === 1) {
      // Exactly one pending order — safe to act without order number
      if (shortAccept) { await handleAccept(supabase, owner, store, pendingOrders[0].order_id); return }
      if (shortDecline) { await handleDecline(supabase, owner, store, pendingOrders[0].order_id); return }
    } else if (pendingOrders && pendingOrders.length > 1) {
      // Multiple pending — ask owner to specify
      const list = pendingOrders.map(s => `• #${s.order_id}: ${s.last_order_text ?? ''}`).join('\n')
      await sendText(owner, store.owner_whatsapp,
        `Multiple orders pending. Please specify the order number:\n\n${list}\n\nE.g. *accept ${pendingOrders[0].order_id}*`)
      return
    }
  }

  if (shortReady) {
    const { data: acceptedOrders } = await supabase
      .from('kirana_sessions')
      .select('*')
      .eq('owner_id', owner.ownerId)
      .eq('selected_store_id', store.id)
      .eq('state', 'accepted')
      .order('forwarded_at', { ascending: false })

    if (acceptedOrders && acceptedOrders.length === 1) {
      await handleOrderReady(supabase, owner, store, acceptedOrders[0].order_id)
      return
    } else if (acceptedOrders && acceptedOrders.length > 1) {
      const list = acceptedOrders.map(s => `• #${s.order_id}: ${s.last_order_text ?? ''}`).join('\n')
      await sendText(owner, store.owner_whatsapp,
        `Multiple accepted orders. Which one is ready?\n\n${list}\n\nE.g. *ready ${acceptedOrders[0].order_id}*`)
      return
    }
  }

  // Free text from owner — relay to the customer whose order is active for this store
  const { data: session } = await supabase
    .from('kirana_sessions')
    .select('*')
    .eq('owner_id', owner.ownerId)
    .eq('selected_store_id', store.id)
    .in('state', ['awaiting_reply', 'accepted', 'ready'])
    .order('forwarded_at', { ascending: false })
    .limit(1)
    .maybeSingle()

  if (session) {
    await sendText(owner, session.customer_phone, `*${store.store_name}:* ${text}`)
    await logConv(supabase, {
      ownerId: owner.ownerId, sessionId: session.id, storeId: store.id,
      customerPhone: session.customer_phone, direction: 'outbound', actor: 'owner', body: text,
    })
  }
}

// ── Customer flow ─────────────────────────────────────────────────────────────

async function handleCustomerMessage(
  supabase: SupabaseClient,
  owner: TenantWhatsAppAccount,
  customerPhone: string,
  effectiveText: string,
  messageId: string,
  locationLat?: number,
  locationLng?: number,
  audioMediaId?: string,
) {
  const ownerId = owner.ownerId
  if (await isDuplicate(supabase, messageId)) return

  // ── Voice message transcription ──────────────────────────────────────────────
  if (audioMediaId) {
    try {
      const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
      const audio = await downloadAudioFromWhatsApp(audioMediaId, accessToken)
      if (!audio) {
        await sendText(owner, customerPhone,
          `There's some issue with your audio message. Please type your order for now — we'll resolve this soon! 📝`)
        return
      }
      const result = await transcribeAudioWithGroq(audio.bytes, audio.mimeType)
      if (!result.text) {
        if (result.errorType === 'background_noise') {
          await sendText(owner, customerPhone,
            `We had trouble hearing you clearly. Please speak with a clearer background and try again. 🎙️`)
        } else {
          await sendText(owner, customerPhone,
            `There's some issue with your audio message. Please type your order for now — we'll resolve this soon! 📝`)
        }
        return
      }
      // Successfully transcribed — use as the effective text for the rest of the flow
      effectiveText = result.text
    } catch {
      await sendText(owner, customerPhone,
        `There's some issue with your audio message. Please type your order for now — we'll resolve this soon! 📝`)
      return
    }
  }
  // ────────────────────────────────────────────────────────────────────────────

  const session = await getSession(supabase, ownerId, customerPhone)

  await logConv(supabase, {
    ownerId, sessionId: session?.id ?? null, storeId: session?.selected_store_id ?? null,
    customerPhone, direction: 'inbound', actor: 'customer',
    body: effectiveText, metaMessageId: messageId,
  })

  // Waiting for owner to accept/decline
  if (session?.state === 'awaiting_reply') {
    await sendText(owner, customerPhone,
      `Your order #${session.order_id} has been sent to the store. Please wait for their confirmation. ⏳`)
    return
  }

  // Order accepted or ready — customer sends a modification request
  if (session?.state === 'accepted' || session?.state === 'ready') {
    const { data: store } = await supabase
      .from('kirana_stores').select('*').eq('id', session.selected_store_id).maybeSingle()
    if (store) {
      const parsed = await parseOrderWithGroq(effectiveText)
      // Store pending modification — kept until owner accepts or declines
      await upsertSession(supabase, ownerId, customerPhone, { pending_modification: parsed })
      const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
      const btnResult = await sendWhatsAppApiMessage({
        accessToken,
        phoneNumberId: owner.phoneNumberId,
        to: toE164(store.owner_whatsapp),
        message: {
          type: 'interactive',
          body: `📝 *Order #${session.order_id} — Customer update:*\n\n${parsed}\n\nAccept or decline this change:`,
          buttons: [
            { id: `modaccept:${session.order_id}`, title: '✅ Accept change' },
            { id: `moddecline:${session.order_id}`, title: '❌ Decline change' },
          ],
        },
      })
      if (!btnResult.ok) {
        await sendText(owner, store.owner_whatsapp,
          `📝 *Order #${session.order_id} — Customer update:*\n\n${parsed}\n\nReply *modaccept ${session.order_id}* to accept or *moddecline ${session.order_id}* to decline.`)
      }
      await sendText(owner, customerPhone,
        `✅ Your change request has been sent to *${store.store_name}*. Waiting for their confirmation.`)
      await logConv(supabase, {
        ownerId, sessionId: session.id, storeId: store.id, customerPhone,
        direction: 'outbound', actor: 'system', body: `Modification request sent to owner: ${parsed}`,
      })
    }
    return
  }

  // Customer picks "No thanks, keep original order" after a declined modification
  if (effectiveText.startsWith('modkeep:')) {
    await upsertSession(supabase, ownerId, customerPhone, { pending_modification: null })
    const { data: store } = session?.selected_store_id
      ? await supabase.from('kirana_stores').select('*').eq('id', session.selected_store_id).maybeSingle()
      : { data: null }
    await sendText(owner, customerPhone,
      `No problem! Your original order at *${store?.store_name ?? 'the store'}* is still being prepared. We'll notify you when it's ready. ✅`)
    return
  }

  // Customer picks "Find other store" after a declined modification
  if (effectiveText.startsWith('modfind:')) {
    const pendingMod = session?.pending_modification
    if (!pendingMod || !session?.customer_lat || !session?.customer_lng) {
      await sendText(owner, customerPhone,
        `Sorry, we couldn't find your location. Please share your location again to find a nearby store.`)
      return
    }

    const lat = Number(session.customer_lat)
    const lng = Number(session.customer_lng)
    // Exclude the current store from the search
    const alreadyShown = [...(session.stores_shown ?? []), session.selected_store_id].filter(Boolean) as string[]

    let stores: any[] = []
    let radius = INITIAL_SEARCH_RADIUS_KM
    while (stores.length === 0 && radius <= MAX_SEARCH_RADIUS_KM) {
      stores = await findNearbyStores(supabase, ownerId, lat, lng, alreadyShown, radius)
      if (stores.length === 0) radius += SEARCH_RADIUS_INCREMENT_KM
    }

    if (stores.length === 0) {
      await upsertSession(supabase, ownerId, customerPhone, { pending_modification: null })
      await sendText(owner, customerPhone,
        `Sorry, no other nearby stores are available right now.\n\nYour original order is still being prepared at your current store. ✅`)
      return
    }

    // Send stores with secstore: prefix so we know it's for the secondary order
    const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)
    const rows = stores.map((s) => ({
      id: `secstore:${s.id}`,
      title: s.store_name.slice(0, 24),
      description: `${s.address?.slice(0, 50) ?? ''} (${s.distKm.toFixed(1)} km)`.trim(),
    }))
    await sendWhatsAppApiMessage({
      accessToken,
      phoneNumberId: owner.phoneNumberId,
      to: customerPhone,
      message: {
        type: 'list',
        body: `Here are nearby stores that may have *${pendingMod}*. Select one to place a separate order:`,
        list: { buttonText: 'View stores', sections: [{ title: 'Nearby Stores', rows }] },
      },
    })
    return
  }

  // Customer picks a store for the secondary (declined-item) order
  if (effectiveText.startsWith('secstore:')) {
    const storeId = effectiveText.replace('secstore:', '')
    const pendingMod = session?.pending_modification
    if (!pendingMod) {
      await sendText(owner, customerPhone, 'Sorry, something went wrong. Please try again.')
      return
    }
    const { data: newStore } = await supabase.from('kirana_stores').select('*').eq('id', storeId).maybeSingle()
    if (!newStore) {
      await sendText(owner, customerPhone, 'Sorry, that store is no longer available.')
      return
    }

    const newOrderId = generateOrderId()
    const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)

    // Forward secondary order to new store with Accept/Decline buttons
    const btnResult = await sendWhatsAppApiMessage({
      accessToken,
      phoneNumberId: owner.phoneNumberId,
      to: toE164(newStore.owner_whatsapp),
      message: {
        type: 'interactive',
        body: `🛒 *New Order #${newOrderId}*\n\n${pendingMod}\n\nAccept or decline:`,
        buttons: [
          { id: `sec_accept:${newOrderId}`, title: '✅ Accept' },
          { id: `sec_decline:${newOrderId}`, title: '❌ Decline' },
        ],
      },
    })
    if (!btnResult.ok) {
      await sendWhatsAppApiMessage({
        accessToken,
        phoneNumberId: owner.phoneNumberId,
        to: toE164(newStore.owner_whatsapp),
        message: {
          type: 'text',
          text: `🛒 *New Order #${newOrderId}*\n\n${pendingMod}\n\nReply *sec_accept ${newOrderId}* to confirm or *sec_decline ${newOrderId}* to reject.`,
        },
      })
    }

    // Store secondary order in session, clear pending modification
    await upsertSession(supabase, ownerId, customerPhone, {
      secondary_order_id: newOrderId,
      secondary_store_id: storeId,
      secondary_order_state: 'awaiting_reply',
      pending_modification: null,
    })

    await sendText(owner, customerPhone,
      `✅ Your request for *${pendingMod}* has been sent to *${newStore.store_name}* (Order #${newOrderId}).\n\nWaiting for their confirmation — we'll update you shortly.`)

    await logConv(supabase, {
      ownerId, sessionId: session?.id ?? null, storeId, customerPhone,
      direction: 'outbound', actor: 'system',
      body: `Secondary order #${newOrderId} forwarded to ${newStore.store_name}: ${pendingMod}`,
    })
    return
  }

  // Customer picks a store from the interactive list (id = "store:<uuid>")
  if (effectiveText.startsWith('store:')) {
    const storeId = effectiveText.replace('store:', '')
    const { data: store } = await supabase.from('kirana_stores').select('*').eq('id', storeId).maybeSingle()
    if (!store) {
      await sendText(owner, customerPhone, 'Sorry, that store is no longer available. Please share your location again.')
      return
    }
    await upsertSession(supabase, ownerId, customerPhone, {
      state: 'discovering',
      selected_store_id: storeId,
      stores_shown: session?.stores_shown ?? [],
    })
    await sendText(owner, customerPhone,
      `Great! You selected *${store.store_name}*.\n\nPlease send your order now (e.g. "2kg rice, 1L milk, 500g sugar")`)
    return
  }

  // Customer sends order text — they have a store selected
  if (session?.selected_store_id && session.state === 'discovering') {
    const { data: store } = await supabase
      .from('kirana_stores').select('*').eq('id', session.selected_store_id).maybeSingle()
    if (!store) {
      await sendText(owner, customerPhone, 'Sorry, that store is no longer available. Please share your location again.')
      await upsertSession(supabase, ownerId, customerPhone, { state: 'discovering', selected_store_id: null })
      return
    }

    const orderId = generateOrderId()
    const parsedOrder = await parseOrderWithGroq(effectiveText)
    const accessToken = await decryptToken(owner.tokenCiphertext, owner.tokenKeyVersion)

    const ownerTo = store.owner_whatsapp
    const btnResult = await sendWhatsAppApiMessage({
      accessToken,
      phoneNumberId: owner.phoneNumberId,
      to: ownerTo,
      message: {
        type: 'interactive',
        body: `🛒 *New Order #${orderId}*\n\n${parsedOrder}\n\nAccept or decline:`,
        buttons: [
          { id: `accept:${orderId}`, title: 'Accept' },
          { id: `decline:${orderId}`, title: 'Decline' },
        ],
      },
    })
    if (!btnResult.ok) {
      await sendWhatsAppApiMessage({
        accessToken,
        phoneNumberId: owner.phoneNumberId,
        to: ownerTo,
        message: {
          type: 'text',
          text: `🛒 *New Order #${orderId}*\n\n${parsedOrder}\n\nReply:\n• *accept ${orderId}* to confirm\n• *decline ${orderId}* to reject`,
        },
      })
    }

    await upsertSession(supabase, ownerId, customerPhone, {
      state: 'awaiting_reply',
      order_id: orderId,
      last_order_text: effectiveText,
      forwarded_at: new Date().toISOString(),
      stores_shown: [...(session.stores_shown ?? []), session.selected_store_id],
    })

    await logConv(supabase, {
      ownerId, sessionId: session.id, storeId: store.id, customerPhone,
      direction: 'outbound', actor: 'system',
      body: `Order #${orderId} forwarded to ${store.store_name}: ${parsedOrder}`,
    })

    await sendText(owner, customerPhone,
      `✅ Order #${orderId} sent to *${store.store_name}*!\n\nWaiting for them to confirm — we'll update you shortly.`)
    return
  }

  // Location pin received
  if (locationLat !== undefined && locationLng !== undefined && effectiveText.match(/^-?\d+\.?\d*,-?\d+\.?\d*$/)) {
    const lat = locationLat
    const lng = locationLng

    await upsertSession(supabase, ownerId, customerPhone, {
      customer_lat: lat,
      customer_lng: lng,
      selected_store_id: null,
      order_id: null,
      stores_shown: session?.stores_shown ?? [],
      state: 'discovering',
    })

    let stores: any[] = []
    let radius = INITIAL_SEARCH_RADIUS_KM
    while (stores.length === 0 && radius <= MAX_SEARCH_RADIUS_KM) {
      stores = await findNearbyStores(supabase, ownerId, lat, lng, session?.stores_shown ?? [], radius)
      if (stores.length === 0) radius += SEARCH_RADIUS_INCREMENT_KM
    }

    if (stores.length === 0) {
      await sendText(owner, customerPhone,
        `Sorry, we couldn't find any kirana stores near you. Please try again later.`)
      return
    }

    await sendStoreList(owner, customerPhone, stores)

    await logConv(supabase, {
      ownerId, sessionId: session?.id ?? null, storeId: null, customerPhone,
      direction: 'outbound', actor: 'system', body: `Showed ${stores.length} nearby stores`,
    })
    return
  }

  // Coordinate text fallback (WhatsApp sends location as lat,lng text)
  const coordMatch = effectiveText.match(/^(-?\d+\.?\d*),\s*(-?\d+\.?\d*)$/)
  if (coordMatch) {
    const lat = parseFloat(coordMatch[1])
    const lng = parseFloat(coordMatch[2])

    await upsertSession(supabase, ownerId, customerPhone, {
      customer_lat: lat,
      customer_lng: lng,
      selected_store_id: null,
      order_id: null,
      stores_shown: session?.stores_shown ?? [],
      state: 'discovering',
    })

    let stores: any[] = []
    let radius = INITIAL_SEARCH_RADIUS_KM
    while (stores.length === 0 && radius <= MAX_SEARCH_RADIUS_KM) {
      stores = await findNearbyStores(supabase, ownerId, lat, lng, session?.stores_shown ?? [], radius)
      if (stores.length === 0) radius += SEARCH_RADIUS_INCREMENT_KM
    }

    if (stores.length === 0) {
      await sendText(owner, customerPhone,
        `Sorry, we couldn't find any kirana stores near you. Please try again later.`)
      await upsertSession(supabase, ownerId, customerPhone, { state: 'completed' })
      return
    }

    await sendStoreList(owner, customerPhone, stores)

    await logConv(supabase, {
      ownerId, sessionId: session?.id ?? null, storeId: null, customerPhone,
      direction: 'outbound', actor: 'system', body: `Showed ${stores.length} nearby stores`,
    })
    return
  }

  // No location yet — prompt
  await sendText(owner, customerPhone,
    `Welcome to Kirana Connect! 🛒\n\nPlease share your location so we can find nearby stores for you.\n\nTap the 📎 attachment icon → Location → Send your current location.`)
}

// ── Main entry point ──────────────────────────────────────────────────────────

export async function handleKiranaMessage(params: {
  supabase: SupabaseClient
  owner: TenantWhatsAppAccount
  fromPhone: string
  rawText: string
  messageId: string
  messageType: string
  locationLat?: number
  locationLng?: number
  audioMediaId?: string
}): Promise<void> {
  const { supabase, owner, fromPhone, rawText, messageId, messageType, locationLat, locationLng, audioMediaId } = params

  let effectiveText = rawText
  if (messageType === 'location' && locationLat !== undefined && locationLng !== undefined) {
    effectiveText = `${locationLat},${locationLng}`
  }

  console.log(`[kirana] from=${fromPhone} type=${messageType} text="${effectiveText}"`)

  try {
    const store = await findStoreByOwnerPhone(supabase, owner.ownerId, fromPhone)
    if (store) {
      await handleOwnerMessage(supabase, owner, store, effectiveText, messageId)
    } else {
      await handleCustomerMessage(supabase, owner, fromPhone, effectiveText, messageId, locationLat, locationLng, audioMediaId)
    }
  } catch (err: any) {
    console.error(`[kirana] ERROR from=${fromPhone}:`, err?.message ?? err)
    throw err
  }
}

// ── Timeout checker ───────────────────────────────────────────────────────────

export async function checkTimedOutSessions(supabase: SupabaseClient): Promise<void> {
  const cutoff = new Date(Date.now() - 120 * 60 * 1000).toISOString()

  const { data: timedOut } = await supabase
    .from('kirana_sessions')
    .select('*, kirana_stores!selected_store_id(*), owners!owner_id(*)')
    .eq('state', 'awaiting_reply')
    .lt('forwarded_at', cutoff)

  if (!timedOut || timedOut.length === 0) return

  for (const session of timedOut) {
    try {
      const { data: account } = await supabase
        .from('whatsapp_accounts')
        .select('*')
        .eq('owner_id', session.owner_id)
        .maybeSingle()

      if (!account) continue

      const owner: TenantWhatsAppAccount = {
        ownerId: session.owner_id,
        accountId: account.id,
        status: account.status,
        phoneNumberId: account.phone_number_id,
        businessNumber: account.business_number,
        tokenCiphertext: account.token_ciphertext,
        tokenKeyVersion: account.token_key_version ?? 'legacy_plaintext',
        sendingEnabled: account.sending_enabled ?? true,
        throttled: account.throttled ?? false,
        dailySendCap: account.daily_send_cap ?? null,
        burstPerMinuteCap: account.burst_per_minute_cap ?? null,
        planMessageLimit: account.plan_message_limit ?? null,
        receptionPhone: null,
        coexistenceEnabled: false,
      }

      const lat = session.customer_lat ? Number(session.customer_lat) : null
      const lng = session.customer_lng ? Number(session.customer_lng) : null
      const storesShown = [...(session.stores_shown ?? []), session.selected_store_id].filter(Boolean)

      let nextStore = null
      if (lat && lng) {
        const { data } = await supabase
          .from('kirana_stores')
          .select('*')
          .eq('owner_id', session.owner_id)
          .eq('status', 'active')
          .not('id', 'in', `(${storesShown.join(',')})`)
          .limit(1)
          .maybeSingle()
        nextStore = data
      }

      if (nextStore) {
        await sendText(owner, session.customer_phone,
          `The store hasn't responded to order #${session.order_id ?? ''} yet.\n\nWould you like to try *${nextStore.store_name}* instead?\n\nSend your order and we'll forward it!`)
        await upsertSession(supabase, session.owner_id, session.customer_phone, {
          state: 'discovering',
          selected_store_id: nextStore.id,
          order_id: null,
          stores_shown: storesShown,
        })
      } else {
        await sendText(owner, session.customer_phone,
          `Sorry, the store didn't respond to order #${session.order_id ?? ''} and no other stores are available. Please try again later.`)
        await upsertSession(supabase, session.owner_id, session.customer_phone, {
          state: 'completed',
          order_id: null,
        })
      }
    } catch (err) {
      console.error(`[kirana-timeout] session ${session.id} error:`, err)
    }
  }
}
