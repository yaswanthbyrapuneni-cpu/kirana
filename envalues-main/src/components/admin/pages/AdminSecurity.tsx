import { useState, useEffect, useCallback } from 'react'
import { Shield, AlertTriangle, RefreshCw } from 'lucide-react'
import { format } from 'date-fns'
import { useAdmin } from '@/contexts/AdminContext'
import { supabase } from '@/integrations/supabase/client'

type RateLimitRow = {
  owner_id: string
  owner_email: string
  owner_name: string | null
  endpoint: string
  request_count: number
  window_start: string
  usage_pct: number
}

function UsageBar({ pct }: { pct: number }) {
  const color =
    pct > 80 ? 'bg-red-400' :
    pct > 50 ? 'bg-yellow-400' :
    'bg-emerald-400'
  return (
    <div className="flex items-center gap-2 min-w-[120px]">
      <div className="flex-1 h-1.5 bg-muted rounded-full overflow-hidden">
        <div className={`h-full rounded-full ${color}`} style={{ width: `${Math.min(pct, 100)}%` }} />
      </div>
      <span className={`text-[10px] font-bold w-9 text-right ${
        pct > 80 ? 'text-red-400' : pct > 50 ? 'text-yellow-400' : 'text-emerald-400'
      }`}>{pct.toFixed(0)}%</span>
    </div>
  )
}

export default function AdminSecurity() {
  const { users } = useAdmin()
  const [rateLimits, setRateLimits] = useState<RateLimitRow[]>([])
  const [rlLoading, setRlLoading] = useState(true)

  const bannedUsers = users.filter(u => !u.is_active && !u.is_admin)

  const fetchRateLimits = useCallback(async () => {
    setRlLoading(true)
    const { data } = await supabase.rpc('get_admin_rate_limits', { p_limit: 20 })
    setRateLimits((data ?? []).map((r: any) => ({
      owner_id: r.owner_id,
      owner_email: r.owner_email ?? '',
      owner_name: r.owner_name ?? null,
      endpoint: r.endpoint ?? '',
      request_count: Number(r.request_count ?? 0),
      window_start: r.window_start,
      usage_pct: Number(r.usage_pct ?? 0),
    })))
    setRlLoading(false)
  }, [])

  useEffect(() => { fetchRateLimits() }, [fetchRateLimits])

  const highUsageCount = rateLimits.filter(r => r.usage_pct > 80).length

  return (
    <div className="space-y-5 sm:space-y-6 w-full max-w-5xl">
      <div>
        <h1 className="text-2xl font-bold text-foreground font-display">Security</h1>
        <p className="text-sm text-muted-foreground mt-0.5">Account security, banned users, and rate limits</p>
      </div>

      {/* Summary cards */}
      <div className="grid grid-cols-1 min-[380px]:grid-cols-3 gap-3 sm:gap-4">
        <div className="bg-card border border-border rounded-2xl p-5 flex items-start gap-4">
          <div className="w-10 h-10 rounded-xl bg-emerald-500/10 flex items-center justify-center shrink-0">
            <Shield size={18} className="text-emerald-400" />
          </div>
          <div>
            <p className="text-2xl font-bold text-foreground">{users.filter(u => u.is_active).length}</p>
            <p className="text-xs text-muted-foreground mt-1">Active Accounts</p>
          </div>
        </div>

        <div className="bg-card border border-border rounded-2xl p-5 flex items-start gap-4">
          <div className="w-10 h-10 rounded-xl bg-red-500/10 flex items-center justify-center shrink-0">
            <AlertTriangle size={18} className="text-red-400" />
          </div>
          <div>
            <p className="text-2xl font-bold text-foreground">{bannedUsers.length}</p>
            <p className="text-xs text-muted-foreground mt-1">Banned Accounts</p>
          </div>
        </div>

        <div className={`bg-card border rounded-2xl p-5 flex items-start gap-4 ${highUsageCount > 0 ? 'border-orange-500/40' : 'border-border'}`}>
          <div className="w-10 h-10 rounded-xl bg-orange-500/10 flex items-center justify-center shrink-0">
            <RefreshCw size={18} className="text-orange-400" />
          </div>
          <div>
            <p className="text-2xl font-bold text-foreground">{rateLimits.length}</p>
            <p className="text-xs text-muted-foreground mt-1">Rate Limit Entries</p>
            {highUsageCount > 0 && (
              <p className="text-[10px] text-orange-400 font-bold mt-0.5">{highUsageCount} near limit</p>
            )}
          </div>
        </div>
      </div>

      {/* Rate limits table */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden">
        <div className="px-5 py-4 border-b border-border flex items-center justify-between">
          <div>
            <h2 className="text-sm font-semibold text-foreground">Rate Limits — Current Hour</h2>
            <p className="text-[11px] text-muted-foreground mt-0.5">300 requests/hour limit per client · top 20 consumers</p>
          </div>
          <button
            onClick={fetchRateLimits}
            disabled={rlLoading}
            className="flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg border border-border text-xs text-muted-foreground hover:text-foreground hover:bg-muted/50 transition-colors disabled:opacity-50"
          >
            <RefreshCw size={11} className={rlLoading ? 'animate-spin' : ''} />
            Refresh
          </button>
        </div>
        {rlLoading ? (
          <div className="py-10 text-center text-sm text-muted-foreground">Loading rate limits…</div>
        ) : rateLimits.length === 0 ? (
          <div className="py-10 text-center">
            <Shield size={24} className="text-muted-foreground/30 mx-auto mb-2" />
            <p className="text-sm text-muted-foreground">No rate limit activity in current hour</p>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-border bg-muted/20">
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Client</th>
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Endpoint</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Requests</th>
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Usage</th>
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground hidden md:table-cell">Window</th>
                </tr>
              </thead>
              <tbody>
                {rateLimits.map((r, i) => (
                  <tr key={i} className="border-b border-border/50 hover:bg-muted/20">
                    <td className="px-5 py-3">
                      <p className="text-xs font-medium text-foreground">{r.owner_name ?? '—'}</p>
                      <p className="text-[10px] text-muted-foreground">{r.owner_email}</p>
                    </td>
                    <td className="px-5 py-3">
                      <span className="text-[10px] font-mono bg-muted px-1.5 py-0.5 rounded text-muted-foreground">{r.endpoint}</span>
                    </td>
                    <td className="px-5 py-3 text-right text-xs font-bold text-foreground">
                      {r.request_count} <span className="text-muted-foreground font-normal">/ 300</span>
                    </td>
                    <td className="px-5 py-3">
                      <UsageBar pct={r.usage_pct} />
                    </td>
                    <td className="px-5 py-3 text-[11px] text-muted-foreground hidden md:table-cell">
                      {format(new Date(r.window_start), 'HH:mm')} – {format(new Date(new Date(r.window_start).getTime() + 3600000), 'HH:mm')}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Banned users */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden mobile-table-scroll">
        <div className="px-5 py-4 border-b border-border">
          <h2 className="text-sm font-semibold text-foreground">Banned Users</h2>
        </div>
        {bannedUsers.length === 0 ? (
          <div className="py-12 text-center">
            <Shield size={24} className="text-muted-foreground/30 mx-auto mb-2" />
            <p className="text-sm text-muted-foreground">No banned users</p>
          </div>
        ) : (
          <table className="w-full text-sm">
            <thead>
              <tr className="border-b border-border bg-muted/20">
                <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">User</th>
                <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Joined</th>
                <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Subscription</th>
              </tr>
            </thead>
            <tbody>
              {bannedUsers.map(u => (
                <tr key={u.id} className="border-b border-border/50">
                  <td className="px-5 py-3">
                    <p className="text-xs font-medium text-foreground">{u.full_name ?? '—'}</p>
                    <p className="text-[10px] text-muted-foreground">{u.email}</p>
                  </td>
                  <td className="px-5 py-3 text-xs text-muted-foreground">
                    {format(new Date(u.created_at), 'd MMM yyyy')}
                  </td>
                  <td className="px-5 py-3 text-xs text-muted-foreground capitalize">
                    {u.subscription?.status ?? 'inactive'}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  )
}
