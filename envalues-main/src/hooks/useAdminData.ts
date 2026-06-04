import { useEffect, useState, useCallback } from 'react'
import { useNavigate } from 'react-router-dom'
import { supabase } from '@/integrations/supabase/client'

// ─── Types ────────────────────────────────────────────────────────────────────

export type AdminUser = {
  id: string
  email: string
  full_name: string | null
  is_active: boolean
  is_admin: boolean
  created_at: string
  plan_type: string
  brand_name: string | null
  brand_logo_url: string | null
  brand_primary_color: string | null
  max_clients: number
  enterprise_id: string | null
  whatsapp_account: {
    id: string
    business_number: string | null
    display_name: string | null
    status: string
  } | null
  subscription: {
    id: string
    status: string
    amount: number
    created_at: string
    current_period_end: string | null
  } | null
}

export type AdminMetrics = {
  totalUsers: number
  activeUsers: number
  activeWhatsAppAccounts: number
  activeSubscriptions: number
  cancelledSubscriptions: number
  mrr: number
  newUsersThisWeek: number
  newUsersThisMonth: number
  sessionsToday: number
  sessionsThisMonth: number
  // Enterprise-grade additions
  totalEndCustomers: number
  messagesSentToday: number
  deadLettersToday: number
  avgLatencyMs: number
  p95LatencyMs: number
  pendingOutbox: number
  stuckJobs: number
}

export type TenantHealthRow = {
  owner_id: string
  email: string
  full_name: string | null
  end_customer_count: number
  sessions_30d: number
  active_sessions: number
  sent_today: number
  failed_today: number
  avg_latency_ms: number
  rate_limit_usage_pct: number
  template_apps_count: number
  published_flows: number
  error_rate_30d: number
}

export type MonthlyDataPoint = {
  month: string
  newUsers: number
  newSubscriptions: number
  revenue: number
}

export type SubscriptionRow = {
  id: string
  owner_id: string
  status: string
  amount: number
  created_at: string
  current_period_start: string | null
  current_period_end: string | null
  razorpay_subscription_id: string | null
  owner_email: string
  owner_name: string | null
}

export type AuditLogRow = {
  id: string
  owner_id: string
  action: string
  resource_type: string
  resource_id: string | null
  metadata: Record<string, unknown>
  ip_address: string | null
  created_at: string
  owner_email: string
  owner_name: string | null
}

function norm(x: unknown): number {
  return Number(x ?? 0)
}

// ─── Hook ─────────────────────────────────────────────────────────────────────

export function useAdminData() {
  const navigate = useNavigate()

  const [loading, setLoading] = useState(true)
  const [isAdmin, setIsAdmin] = useState(false)
  const [adminEmail, setAdminEmail] = useState<string>('')
  const [adminName, setAdminName] = useState<string | null>(null)

  const [metrics, setMetrics] = useState<AdminMetrics | null>(null)
  const [monthlyData, setMonthlyData] = useState<MonthlyDataPoint[]>([])

  const [users, setUsers] = useState<AdminUser[]>([])
  const [usersLoading, setUsersLoading] = useState(false)

  const [tenantHealth, setTenantHealth] = useState<Record<string, TenantHealthRow>>({})
  const [tenantHealthLoading, setTenantHealthLoading] = useState(false)

  const [subscriptions, setSubscriptions] = useState<SubscriptionRow[]>([])
  const [subsLoading, setSubsLoading] = useState(false)

  const [auditLogs, setAuditLogs] = useState<AuditLogRow[]>([])
  const [logsLoading, setLogsLoading] = useState(false)

  // ── Auth guard ──────────────────────────────────────────────────────────────
  useEffect(() => {
    async function checkAdmin() {
      const { data: { session } } = await supabase.auth.getSession()
      if (!session) { navigate('/login'); return }

      const { data: owner } = await supabase
        .from('owners')
        .select('is_admin, email, full_name')
        .eq('id', session.user.id)
        .single()

      if (!owner?.is_admin) { navigate('/dashboard'); return }

      setIsAdmin(true)
      setAdminEmail(owner.email)
      setAdminName(owner.full_name)
      setLoading(false)

      fetchMetrics()
      fetchUsers()
      fetchSubscriptions()
      fetchAuditLogs()
      // Tenant health is lazy — loaded on demand by AdminUsers row expansion
    }
    checkAdmin()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // ── Metrics (via RPC) ────────────────────────────────────────────────────────
  const fetchMetrics = useCallback(async () => {
    const { data } = await supabase.rpc('get_admin_platform_metrics')
    const m = data?.[0]
    if (!m) return

    setMetrics({
      totalUsers: norm(m.total_owners),
      activeUsers: norm(m.active_users),
      activeWhatsAppAccounts: norm(m.active_wa_accounts),
      activeSubscriptions: norm(m.active_subscriptions),
      cancelledSubscriptions: norm(m.cancelled_subscriptions),
      mrr: norm(m.active_subscriptions) * 500,
      newUsersThisWeek: norm(m.new_users_this_week),
      newUsersThisMonth: norm(m.new_users_this_month),
      sessionsToday: norm(m.sessions_today),
      sessionsThisMonth: norm(m.sessions_this_month),
      totalEndCustomers: norm(m.total_end_customers),
      messagesSentToday: norm(m.messages_sent_today),
      deadLettersToday: norm(m.failed_today),
      avgLatencyMs: norm(m.avg_latency_ms),
      p95LatencyMs: norm(m.p95_latency_ms),
      pendingOutbox: norm(m.pending_outbox_count),
      stuckJobs: norm(m.stuck_jobs_count),
    })
  }, [])

  // ── Tenant health (per-client analytics) ────────────────────────────────────
  const fetchTenantHealth = useCallback(async () => {
    setTenantHealthLoading(true)
    const { data } = await supabase.rpc('get_tenant_health_summary', { p_limit: 200 })
    if (data) {
      const map: Record<string, TenantHealthRow> = {}
      data.forEach((t: any) => {
        map[t.owner_id] = {
          owner_id: t.owner_id,
          email: t.email ?? '',
          full_name: t.full_name ?? null,
          end_customer_count: norm(t.end_customer_count),
          sessions_30d: norm(t.sessions_30d),
          active_sessions: norm(t.active_sessions),
          sent_today: norm(t.sent_today),
          failed_today: norm(t.failed_today),
          avg_latency_ms: norm(t.avg_latency_ms),
          rate_limit_usage_pct: norm(t.rate_limit_usage_pct),
          template_apps_count: norm(t.template_apps_count),
          published_flows: norm(t.published_flows),
          error_rate_30d: norm(t.error_rate_30d),
        }
      })
      setTenantHealth(map)
    }
    setTenantHealthLoading(false)
  }, [])

  // ── Users ───────────────────────────────────────────────────────────────────
  const fetchUsers = useCallback(async () => {
    setUsersLoading(true)
    const { data } = await (supabase.from('owners') as any)
      .select(`
        id, email, full_name, is_active, is_admin, created_at,
        plan_type, brand_name, brand_logo_url, brand_primary_color, max_clients, enterprise_id,
        whatsapp_accounts (id, business_number, display_name, status),
        subscriptions (id, status, amount, created_at, current_period_end)
      `)
      .order('created_at', { ascending: false })

    if (data) {
      const mapped: AdminUser[] = data.map((o: any) => ({
        id: o.id,
        email: o.email,
        full_name: o.full_name,
        is_active: o.is_active,
        is_admin: o.is_admin,
        created_at: o.created_at,
        plan_type: o.plan_type ?? 'individual',
        brand_name: o.brand_name ?? null,
        brand_logo_url: o.brand_logo_url ?? null,
        brand_primary_color: o.brand_primary_color ?? null,
        max_clients: o.max_clients ?? 0,
        enterprise_id: o.enterprise_id ?? null,
        whatsapp_account: o.whatsapp_accounts?.[0] ?? null,
        subscription: o.subscriptions?.[0] ?? null,
      }))
      setUsers(mapped)
      buildMonthlyData(mapped)
    }
    setUsersLoading(false)
  }, [])

  // ── Subscriptions ───────────────────────────────────────────────────────────
  const fetchSubscriptions = useCallback(async () => {
    setSubsLoading(true)
    const { data } = await supabase
      .from('subscriptions')
      .select(`
        id, owner_id, status, amount, created_at,
        current_period_start, current_period_end, razorpay_subscription_id
      `)
      .order('created_at', { ascending: false })
      .limit(100)

    if (data) {
      const ownerIds = [...new Set(data.map((s: any) => s.owner_id))]
      const { data: owners } = await supabase
        .from('owners')
        .select('id, email, full_name')
        .in('id', ownerIds)

      const ownerMap = new Map((owners ?? []).map((o: any) => [o.id, o]))
      const mapped: SubscriptionRow[] = data.map((s: any) => {
        const owner = ownerMap.get(s.owner_id)
        return { ...s, owner_email: owner?.email ?? '', owner_name: owner?.full_name ?? null }
      })
      setSubscriptions(mapped)
    }
    setSubsLoading(false)
  }, [])

  // ── Audit logs ──────────────────────────────────────────────────────────────
  const fetchAuditLogs = useCallback(async () => {
    setLogsLoading(true)
    const { data } = await supabase
      .from('audit_logs')
      .select('id, owner_id, action, resource_type, resource_id, metadata, ip_address, created_at')
      .order('created_at', { ascending: false })
      .limit(200)

    if (data) {
      const ownerIds = [...new Set(data.map((l: any) => l.owner_id))]
      const { data: owners } = await supabase
        .from('owners')
        .select('id, email, full_name')
        .in('id', ownerIds)

      const ownerMap = new Map((owners ?? []).map((o: any) => [o.id, o]))
      const mapped: AuditLogRow[] = data.map((l: any) => {
        const owner = ownerMap.get(l.owner_id)
        return { ...l, owner_email: owner?.email ?? '', owner_name: owner?.full_name ?? null }
      })
      setAuditLogs(mapped)
    }
    setLogsLoading(false)
  }, [])

  // ── Monthly chart data ──────────────────────────────────────────────────────
  const buildMonthlyData = useCallback((userList: AdminUser[]) => {
    const months: Record<string, MonthlyDataPoint> = {}
    const now = new Date()

    for (let i = 5; i >= 0; i--) {
      const d = new Date(now.getFullYear(), now.getMonth() - i, 1)
      const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`
      months[key] = {
        month: d.toLocaleDateString('en-IN', { month: 'short', year: '2-digit' }),
        newUsers: 0,
        newSubscriptions: 0,
        revenue: 0,
      }
    }

    userList.forEach(u => {
      const key = u.created_at.slice(0, 7)
      if (months[key]) months[key].newUsers++
      if (u.subscription) {
        const subKey = u.subscription.created_at.slice(0, 7)
        if (months[subKey]) {
          months[subKey].newSubscriptions++
          months[subKey].revenue += u.subscription.amount ?? 500
        }
      }
    })

    setMonthlyData(Object.values(months))
  }, [])

  // ── Actions ─────────────────────────────────────────────────────────────────
  const handleToggleUserActive = useCallback(async (userId: string, currentState: boolean) => {
    const { error } = await supabase
      .from('owners')
      .update({ is_active: !currentState })
      .eq('id', userId)

    if (!error) {
      setUsers(prev => prev.map(u => u.id === userId ? { ...u, is_active: !currentState } : u))
    }
    return !error
  }, [])

  const handleSetEnterprise = useCallback(async (
    userId: string,
    data: { plan_type: string; brand_name: string; brand_logo_url: string; brand_primary_color: string; max_clients: number }
  ) => {
    const { error } = await (supabase.from('owners') as any)
      .update(data)
      .eq('id', userId)

    if (!error) {
      setUsers(prev => prev.map(u => u.id === userId ? { ...u, ...data } : u))
    }
    return !error
  }, [])

  const handleLogout = useCallback(async () => {
    await supabase.auth.signOut()
    navigate('/login')
  }, [navigate])

  const refreshAll = useCallback(() => {
    fetchMetrics()
    fetchUsers()
    fetchTenantHealth()
    fetchSubscriptions()
    fetchAuditLogs()
  }, [fetchMetrics, fetchUsers, fetchTenantHealth, fetchSubscriptions, fetchAuditLogs])

  return {
    loading,
    isAdmin,
    adminEmail,
    adminName,
    metrics,
    monthlyData,
    users,
    usersLoading,
    tenantHealth,
    tenantHealthLoading,
    subscriptions,
    subsLoading,
    auditLogs,
    logsLoading,
    handleToggleUserActive,
    handleSetEnterprise,
    handleLogout,
    refreshAll,
    fetchTenantHealth,
  }
}
