import { useEffect, useState, useCallback } from 'react'
import { supabase } from '@/integrations/supabase/client'

export type FlowKpis = {
  total_published_flows: number
  active_sessions_now: number
  completed_7d: number
  error_sessions_7d: number
  handoff_sessions_7d: number
  template_adoption_count: number
}

export type SessionTrend = {
  trend_date: string
  active_count: number
  completed_count: number
  error_count: number
  handoff_count: number
  expired_count: number
}

export type TenantFlowRow = {
  owner_id: string
  email: string
  full_name: string | null
  active_sessions: number
  sessions_30d: number
  published_flows: number
  error_rate_30d: number
  end_customer_count: number
}

function norm(x: unknown): number {
  return Number(x ?? 0)
}

export function useAdminFlowsData() {
  const [kpis, setKpis] = useState<FlowKpis | null>(null)
  const [trend, setTrend] = useState<SessionTrend[]>([])
  const [tenants, setTenants] = useState<TenantFlowRow[]>([])
  const [loading, setLoading] = useState(true)

  const fetchAll = useCallback(async () => {
    const [kpisRes, trendRes, tenantsRes] = await Promise.all([
      supabase.rpc('get_admin_flow_analytics'),
      supabase.rpc('get_admin_session_trend', { p_days: 7 }),
      supabase.rpc('get_tenant_health_summary', { p_limit: 100 }),
    ])

    const k = kpisRes.data?.[0]
    if (k) {
      setKpis({
        total_published_flows: norm(k.total_published_flows),
        active_sessions_now: norm(k.active_sessions_now),
        completed_7d: norm(k.completed_7d),
        error_sessions_7d: norm(k.error_sessions_7d),
        handoff_sessions_7d: norm(k.handoff_sessions_7d),
        template_adoption_count: norm(k.template_adoption_count),
      })
    }

    setTrend((trendRes.data ?? []).map((t: any) => ({
      trend_date: t.trend_date,
      active_count: norm(t.active_count),
      completed_count: norm(t.completed_count),
      error_count: norm(t.error_count),
      handoff_count: norm(t.handoff_count),
      expired_count: norm(t.expired_count),
    })))

    setTenants((tenantsRes.data ?? []).map((t: any) => ({
      owner_id: t.owner_id,
      email: t.email ?? '',
      full_name: t.full_name ?? null,
      active_sessions: norm(t.active_sessions),
      sessions_30d: norm(t.sessions_30d),
      published_flows: norm(t.published_flows),
      error_rate_30d: norm(t.error_rate_30d),
      end_customer_count: norm(t.end_customer_count),
    })))

    setLoading(false)
  }, [])

  useEffect(() => { fetchAll() }, [fetchAll])

  return { kpis, trend, tenants, loading, refresh: fetchAll }
}
