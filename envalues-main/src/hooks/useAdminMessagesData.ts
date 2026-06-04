import { useEffect, useState, useCallback } from 'react'
import { supabase } from '@/integrations/supabase/client'

export type QueueHealth = {
  pending_count: number
  processing_count: number
  sent_24h: number
  failed_24h: number
  dead_letters_24h: number
  stuck_jobs: number
  oldest_pending_age_secs: number
  retry_queue_depth: number
}

export type OwnerLatency = {
  owner_id: string
  email: string
  full_name: string | null
  avg_ms: number
  p50_ms: number
  p95_ms: number
  sent_count: number
}

export type DeadLetter = {
  id: string
  owner_id: string
  owner_email: string
  owner_name: string | null
  to_phone: string
  failure_reason: string | null
  attempt_count: number
  created_at: string
  status: string
}

export type DailyThroughput = {
  usage_date: string
  sent_count: number
  failed_count: number
  retried_count: number
}

export type AlertState = {
  latency: boolean
  deadLetters: boolean
  queue: boolean
}

function norm(x: unknown): number {
  return Number(x ?? 0)
}

export function useAdminMessagesData() {
  const [queueHealth, setQueueHealth] = useState<QueueHealth | null>(null)
  const [latency, setLatency] = useState<OwnerLatency[]>([])
  const [deadLetters, setDeadLetters] = useState<DeadLetter[]>([])
  const [throughput, setThroughput] = useState<DailyThroughput[]>([])
  const [loading, setLoading] = useState(true)
  const [lastRefreshed, setLastRefreshed] = useState<Date>(new Date())
  const [alerts, setAlerts] = useState<AlertState>({ latency: false, deadLetters: false, queue: false })

  const fetchAll = useCallback(async () => {
    const [qRes, latRes, dlRes, tpRes] = await Promise.all([
      supabase.rpc('get_admin_queue_health'),
      supabase.rpc('get_admin_latency_by_owner'),
      supabase.rpc('get_admin_dead_letters', { p_limit: 50 }),
      supabase.rpc('get_admin_throughput_daily', { p_days: 14 }),
    ])

    const raw = qRes.data?.[0] ?? null
    const q: QueueHealth | null = raw ? {
      pending_count: norm(raw.pending_count),
      processing_count: norm(raw.processing_count),
      sent_24h: norm(raw.sent_24h),
      failed_24h: norm(raw.failed_24h),
      dead_letters_24h: norm(raw.dead_letters_24h),
      stuck_jobs: norm(raw.stuck_jobs),
      oldest_pending_age_secs: norm(raw.oldest_pending_age_secs),
      retry_queue_depth: norm(raw.retry_queue_depth),
    } : null

    const lat: OwnerLatency[] = (latRes.data ?? []).map((l: any) => ({
      owner_id: l.owner_id,
      email: l.email ?? '',
      full_name: l.full_name ?? null,
      avg_ms: norm(l.avg_ms),
      p50_ms: norm(l.p50_ms),
      p95_ms: norm(l.p95_ms),
      sent_count: norm(l.sent_count),
    }))

    const dl: DeadLetter[] = (dlRes.data ?? []).map((d: any) => ({
      id: d.id,
      owner_id: d.owner_id,
      owner_email: d.owner_email ?? '',
      owner_name: d.owner_name ?? null,
      to_phone: d.to_phone ?? '',
      failure_reason: d.failure_reason ?? null,
      attempt_count: norm(d.attempt_count),
      created_at: d.created_at,
      status: d.status ?? 'dead',
    }))

    const tp: DailyThroughput[] = (tpRes.data ?? []).map((t: any) => ({
      usage_date: t.usage_date,
      sent_count: norm(t.sent_count),
      failed_count: norm(t.failed_count),
      retried_count: norm(t.retried_count),
    }))

    setQueueHealth(q)
    setLatency(lat)
    setDeadLetters(dl)
    setThroughput(tp)
    setAlerts({
      latency: lat.some(l => l.p95_ms > 5000),
      deadLetters: (q?.dead_letters_24h ?? 0) > 50,
      queue: (q?.stuck_jobs ?? 0) > 5 || (q?.oldest_pending_age_secs ?? 0) > 120,
    })
    setLastRefreshed(new Date())
    setLoading(false)
  }, [])

  useEffect(() => {
    fetchAll()
    const interval = setInterval(fetchAll, 30_000)
    return () => clearInterval(interval)
  }, [fetchAll])

  return { queueHealth, latency, deadLetters, throughput, loading, lastRefreshed, alerts, refresh: fetchAll }
}
