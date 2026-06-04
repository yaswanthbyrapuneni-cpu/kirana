import { useState, useEffect, useCallback } from 'react'
import { supabase } from '@/integrations/supabase/client'

export type KiranaStore = {
  id: string
  owner_id: string
  store_name: string
  owner_name: string
  owner_whatsapp: string
  address: string | null
  latitude: number
  longitude: number
  city: string
  categories: string[]
  status: string
  created_at: string
  updated_at: string
}

export type KiranaSession = {
  id: string
  owner_id: string
  customer_phone: string
  state: string
  selected_store_id: string | null
  stores_shown: string[]
  last_order_text: string | null
  forwarded_at: string | null
  expires_at: string
  created_at: string
  updated_at: string
  kirana_stores?: { store_name: string } | null
}

export type KiranaConversation = {
  id: string
  session_id: string | null
  store_id: string | null
  customer_phone: string
  direction: string
  actor: string
  body: string
  created_at: string
}

// ── Stores ────────────────────────────────────────────────────────────────────

export function useKiranaStores() {
  const [userId, setUserId] = useState<string | null>(null)
  const [stores, setStores] = useState<KiranaStore[]>([])
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)

  useEffect(() => {
    supabase.auth.getSession().then(({ data: { session } }) => {
      setUserId(session?.user?.id ?? null)
    })
  }, [])

  const fetchStores = useCallback(async () => {
    if (!userId) return
    setLoading(true)
    const { data } = await (supabase as any)
      .from('kirana_stores')
      .select('*')
      .eq('owner_id', userId)
      .order('created_at', { ascending: false })
    setStores(data ?? [])
    setLoading(false)
  }, [userId])

  useEffect(() => { fetchStores() }, [fetchStores])

  const addStore = async (payload: Omit<KiranaStore, 'id' | 'owner_id' | 'created_at' | 'updated_at'>): Promise<boolean> => {
    if (!userId) return false
    setSaving(true)
    const { error } = await (supabase as any)
      .from('kirana_stores')
      .insert({ ...payload, owner_id: userId })
    setSaving(false)
    if (!error) { await fetchStores(); return true }
    console.error('addStore error:', error)
    return false
  }

  const updateStore = async (id: string, payload: Partial<KiranaStore>): Promise<boolean> => {
    setSaving(true)
    const { error } = await (supabase as any)
      .from('kirana_stores')
      .update(payload)
      .eq('id', id)
    setSaving(false)
    if (!error) { await fetchStores(); return true }
    console.error('updateStore error:', error)
    return false
  }

  const deleteStore = async (id: string): Promise<boolean> => {
    const { error } = await (supabase as any)
      .from('kirana_stores')
      .delete()
      .eq('id', id)
    if (!error) { await fetchStores(); return true }
    console.error('deleteStore error:', error)
    return false
  }

  return { stores, loading, saving, addStore, updateStore, deleteStore, refetch: fetchStores }
}

// ── Sessions ──────────────────────────────────────────────────────────────────

export function useKiranaSessions() {
  const [userId, setUserId] = useState<string | null>(null)
  const [sessions, setSessions] = useState<KiranaSession[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    supabase.auth.getSession().then(({ data: { session } }) => {
      setUserId(session?.user?.id ?? null)
    })
  }, [])

  const fetchSessions = useCallback(async () => {
    if (!userId) return
    setLoading(true)
    const { data } = await (supabase as any)
      .from('kirana_sessions')
      .select('*, kirana_stores!selected_store_id(store_name)')
      .eq('owner_id', userId)
      .order('updated_at', { ascending: false })
      .limit(100)
    setSessions(data ?? [])
    setLoading(false)
  }, [userId])

  useEffect(() => { fetchSessions() }, [fetchSessions])

  return { sessions, loading, refetch: fetchSessions }
}

// ── Conversations ─────────────────────────────────────────────────────────────

export function useKiranaConversations(sessionId: string) {
  const [conversations, setConversations] = useState<KiranaConversation[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    if (!sessionId) return
    setLoading(true)
    ;(supabase as any)
      .from('kirana_conversations')
      .select('*')
      .eq('session_id', sessionId)
      .order('created_at', { ascending: true })
      .then(({ data }: { data: KiranaConversation[] | null }) => {
        setConversations(data ?? [])
        setLoading(false)
      })
  }, [sessionId])

  return { conversations, loading }
}
