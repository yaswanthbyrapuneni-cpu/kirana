import { useState, useEffect } from 'react'
import { Phone, Key, Hash, Save, Loader2, Check, Copy, ShoppingBasket, Webhook, RefreshCw } from 'lucide-react'
import { supabase } from '@/integrations/supabase/client'
import { useToast } from '@/hooks/use-toast'

const SUPABASE_URL = import.meta.env.VITE_SUPABASE_URL || 'https://yzvxoezffmlptmwwfwgq.supabase.co'
const WEBHOOK_URL = `${SUPABASE_URL}/functions/v1/whatsapp-webhook`

export default function AdminKiranaSetup() {
  const { toast } = useToast()

  const [userId, setUserId] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [copied, setCopied] = useState(false)

  const [form, setForm] = useState({
    whatsapp_business_number: '',
    whatsapp_phone_number_id: '',
    whatsapp_api_token: '',
  })
  const [showToken, setShowToken] = useState(false)
  const [kiranaEnabled, setKiranaEnabled] = useState(false)
  const [connectionStatus, setConnectionStatus] = useState('disconnected')

  useEffect(() => {
    async function load() {
      const { data: { session } } = await supabase.auth.getSession()
      if (!session) return
      setUserId(session.user.id)

      const { data: owner } = await (supabase as any)
        .from('owners')
        .select('whatsapp_business_number, whatsapp_phone_number_id, whatsapp_api_token, is_kirana_account')
        .eq('id', session.user.id)
        .single()

      const { data: account } = await (supabase as any)
        .from('whatsapp_accounts')
        .select('status, phone_number_id, business_number, token_ciphertext')
        .eq('owner_id', session.user.id)
        .maybeSingle()

      if (owner) {
        setForm({
          whatsapp_business_number: account?.business_number || owner.whatsapp_business_number || '',
          whatsapp_phone_number_id: account?.phone_number_id || owner.whatsapp_phone_number_id || '',
          whatsapp_api_token: owner.whatsapp_api_token || '',
        })
        setKiranaEnabled(owner.is_kirana_account ?? false)
      }

      setConnectionStatus(account?.status || 'disconnected')
      setLoading(false)
    }
    load()
  }, [])

  const handleSave = async () => {
    if (!userId) return
    setSaving(true)
    try {
      // Update owners table
      await (supabase as any).from('owners').update({
        whatsapp_business_number: form.whatsapp_business_number.trim(),
        whatsapp_phone_number_id: form.whatsapp_phone_number_id.trim(),
        whatsapp_api_token: form.whatsapp_api_token.trim(),
      }).eq('id', userId)

      // Upsert whatsapp_accounts
      await (supabase as any).from('whatsapp_accounts').upsert({
        owner_id: userId,
        phone_number_id: form.whatsapp_phone_number_id.trim() || null,
        business_number: form.whatsapp_business_number.trim() || null,
        token_ciphertext: form.whatsapp_api_token.trim(),
        token_key_version: 'legacy_plaintext',
        status: form.whatsapp_api_token.trim() && form.whatsapp_phone_number_id.trim() ? 'active' : 'disconnected',
        connected_at: new Date().toISOString(),
        updated_at: new Date().toISOString(),
      }, { onConflict: 'owner_id' })

      setConnectionStatus(form.whatsapp_api_token.trim() && form.whatsapp_phone_number_id.trim() ? 'active' : 'disconnected')
      toast({ title: 'WhatsApp credentials saved' })
    } catch (err: any) {
      toast({ title: 'Failed to save', description: err.message, variant: 'destructive' })
    }
    setSaving(false)
  }

  const handleToggleKirana = async () => {
    if (!userId) return
    const next = !kiranaEnabled
    await (supabase as any).from('owners').update({ is_kirana_account: next }).eq('id', userId)
    setKiranaEnabled(next)
    toast({ title: next ? 'Kirana mode enabled' : 'Kirana mode disabled' })
  }

  const handleCopyWebhook = () => {
    navigator.clipboard.writeText(WEBHOOK_URL)
    setCopied(true)
    setTimeout(() => setCopied(false), 2000)
  }

  const inputCls = 'w-full bg-muted rounded-xl px-4 py-2.5 text-sm text-foreground border border-border focus:outline-none focus:ring-2 focus:ring-primary/20 focus:border-primary transition-all'
  const labelCls = 'block text-xs font-semibold text-muted-foreground mb-1.5 uppercase tracking-wider'

  if (loading) return (
    <div className="flex items-center justify-center py-20">
      <Loader2 size={24} className="animate-spin text-muted-foreground" />
    </div>
  )

  return (
    <div className="max-w-2xl space-y-6">
      <div>
        <h1 className="text-lg font-semibold text-foreground">Kirana WhatsApp Setup</h1>
        <p className="text-sm text-muted-foreground mt-0.5">
          Configure the central WhatsApp number that handles all kirana customer discovery and order relay.
        </p>
      </div>

      {/* Connection status */}
      <div className={`flex items-center gap-2 px-4 py-2.5 rounded-xl border text-sm font-medium ${
        connectionStatus === 'active'
          ? 'bg-green-500/10 border-green-500/20 text-green-400'
          : 'bg-yellow-500/10 border-yellow-500/20 text-yellow-400'
      }`}>
        <span className={`w-2 h-2 rounded-full ${connectionStatus === 'active' ? 'bg-green-400 animate-pulse' : 'bg-yellow-400'}`} />
        {connectionStatus === 'active' ? 'WhatsApp Connected' : 'WhatsApp Not Connected'}
      </div>

      {/* WhatsApp Credentials */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden">
        <div className="px-6 py-5 border-b border-border">
          <h2 className="font-semibold text-foreground">WhatsApp Credentials</h2>
          <p className="text-xs text-muted-foreground mt-0.5">From your Meta Developer Portal → WhatsApp → API Setup</p>
        </div>
        <div className="p-6 space-y-4">
          <div>
            <label className={labelCls}>WhatsApp Business Phone Number</label>
            <div className="relative">
              <Phone size={15} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-muted-foreground/50" />
              <input
                type="text"
                value={form.whatsapp_business_number}
                onChange={e => setForm(f => ({ ...f, whatsapp_business_number: e.target.value }))}
                className={inputCls + ' pl-10'}
                placeholder="919XXXXXXXXX (with country code, no +)"
              />
            </div>
          </div>

          <div>
            <label className={labelCls}>Phone Number ID</label>
            <div className="relative">
              <Hash size={15} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-muted-foreground/50" />
              <input
                type="text"
                value={form.whatsapp_phone_number_id}
                onChange={e => setForm(f => ({ ...f, whatsapp_phone_number_id: e.target.value }))}
                className={inputCls + ' pl-10'}
                placeholder="123456789012345"
              />
            </div>
            <p className="text-[10px] text-muted-foreground mt-1">Found in Meta Developer Portal → WhatsApp → API Setup → Phone Number ID</p>
          </div>

          <div>
            <label className={labelCls}>Access Token</label>
            <div className="relative">
              <Key size={15} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-muted-foreground/50" />
              <input
                type={showToken ? 'text' : 'password'}
                value={form.whatsapp_api_token}
                onChange={e => setForm(f => ({ ...f, whatsapp_api_token: e.target.value }))}
                className={inputCls + ' pl-10 pr-10'}
                placeholder="Paste your permanent access token"
              />
              <button
                type="button"
                onClick={() => setShowToken(s => !s)}
                className="absolute right-3 top-1/2 -translate-y-1/2 text-xs text-muted-foreground hover:text-foreground"
              >
                {showToken ? 'Hide' : 'Show'}
              </button>
            </div>
            <p className="text-[10px] text-muted-foreground mt-1">Use a permanent (never-expiring) system user token for production</p>
          </div>

          <button
            onClick={handleSave}
            disabled={saving}
            className="flex items-center gap-2 px-5 py-2.5 rounded-xl bg-primary text-primary-foreground text-sm font-semibold hover:bg-primary/90 disabled:opacity-50 transition-colors"
          >
            {saving ? <><Loader2 size={15} className="animate-spin" /> Saving...</> : <><Save size={15} /> Save Credentials</>}
          </button>
        </div>
      </div>

      {/* Kirana Mode Toggle */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden">
        <div className="px-6 py-5 border-b border-border">
          <h2 className="font-semibold text-foreground">Kirana Mode</h2>
          <p className="text-xs text-muted-foreground mt-0.5">When ON, all messages on this number go through kirana discovery logic — not the chatbot flow builder</p>
        </div>
        <div className="p-6 flex items-center justify-between">
          <div>
            <p className="text-sm font-medium text-foreground">
              {kiranaEnabled ? 'Kirana mode is active' : 'Kirana mode is disabled'}
            </p>
            <p className="text-xs text-muted-foreground mt-0.5">
              {kiranaEnabled
                ? 'Customers messaging this number get the kirana store discovery experience'
                : 'Enable this after saving your WhatsApp credentials'}
            </p>
          </div>
          <button
            onClick={handleToggleKirana}
            className={`relative inline-flex h-6 w-11 items-center rounded-full transition-colors ${kiranaEnabled ? 'bg-primary' : 'bg-muted-foreground/30'}`}
          >
            <span className={`inline-block h-4 w-4 transform rounded-full bg-white shadow transition-transform ${kiranaEnabled ? 'translate-x-6' : 'translate-x-1'}`} />
          </button>
        </div>
      </div>

      {/* Webhook Setup */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden">
        <div className="px-6 py-5 border-b border-border">
          <h2 className="font-semibold text-foreground flex items-center gap-2">
            <Webhook size={16} />
            Meta Webhook Setup
          </h2>
          <p className="text-xs text-muted-foreground mt-0.5">Configure this in Meta Developer Portal → WhatsApp → Configuration</p>
        </div>
        <div className="p-6 space-y-4">
          <div>
            <label className={labelCls}>Callback URL</label>
            <div className="flex items-center gap-2">
              <div className="flex-1 bg-muted rounded-xl px-4 py-2.5 text-sm font-mono text-foreground border border-border break-all">
                {WEBHOOK_URL}
              </div>
              <button
                onClick={handleCopyWebhook}
                className="shrink-0 flex items-center gap-1.5 px-3 py-2.5 rounded-xl border border-border text-sm text-muted-foreground hover:text-foreground hover:bg-muted transition-colors"
              >
                {copied ? <Check size={14} className="text-green-400" /> : <Copy size={14} />}
              </button>
            </div>
          </div>

          <div>
            <label className={labelCls}>Verify Token</label>
            <div className="bg-muted rounded-xl px-4 py-2.5 text-sm font-mono text-foreground border border-border">
              Set this to the value of <span className="text-primary">WHATSAPP_VERIFY_TOKEN</span> in your Supabase edge function secrets
            </div>
          </div>

          <div className="rounded-xl border border-border bg-muted/30 p-4 space-y-2 text-xs text-muted-foreground">
            <p className="font-semibold text-foreground text-sm">Steps to configure in Meta:</p>
            <ol className="list-decimal list-inside space-y-1.5 ml-1">
              <li>Go to <span className="text-primary">developers.facebook.com</span> → Your App</li>
              <li>WhatsApp → Configuration → Webhook</li>
              <li>Paste the Callback URL above</li>
              <li>Set Verify Token to match your Supabase secret</li>
              <li>Click <strong>Verify and Save</strong></li>
              <li>Under Webhook Fields, subscribe to <strong>messages</strong></li>
            </ol>
          </div>
        </div>
      </div>
    </div>
  )
}
