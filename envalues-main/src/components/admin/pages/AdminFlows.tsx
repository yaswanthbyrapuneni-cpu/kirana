import { GitBranch, Users, CheckCircle2, AlertCircle, ArrowLeftRight, Layers, RefreshCw } from 'lucide-react'
import {
  LineChart, Line, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer, Legend,
} from 'recharts'
import { format } from 'date-fns'
import { useAdminFlowsData } from '@/hooks/useAdminFlowsData'

const CHART_MUTED = '#6b7280'

function KpiCard({ label, value, sub, icon: Icon, color }: {
  label: string; value: number | string; sub?: string; icon: React.ElementType; color: string
}) {
  return (
    <div className="bg-card border border-border rounded-2xl p-5 flex items-start gap-4">
      <div className={`w-10 h-10 rounded-xl flex items-center justify-center shrink-0 ${color}`}>
        <Icon size={18} />
      </div>
      <div className="min-w-0">
        <p className="text-2xl font-bold text-foreground leading-none">{value}</p>
        <p className="text-xs text-muted-foreground mt-1">{label}</p>
        {sub && <p className="text-[10px] text-muted-foreground/60 mt-0.5">{sub}</p>}
      </div>
    </div>
  )
}

export default function AdminFlows() {
  const { kpis, trend, tenants, loading, refresh } = useAdminFlowsData()

  const totalSessions7d = kpis
    ? kpis.completed_7d + kpis.error_sessions_7d + kpis.handoff_sessions_7d
    : 0
  const errorRate7d = totalSessions7d > 0
    ? ((kpis?.error_sessions_7d ?? 0) / totalSessions7d * 100).toFixed(1)
    : '0'

  return (
    <div className="space-y-5 max-w-7xl">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold text-foreground font-display">Flows</h1>
          <p className="text-sm text-muted-foreground mt-0.5">Cross-client flow analytics and session performance</p>
        </div>
        <button
          onClick={refresh}
          disabled={loading}
          className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-border text-xs text-muted-foreground hover:text-foreground hover:bg-muted/50 transition-colors disabled:opacity-50"
        >
          <RefreshCw size={12} className={loading ? 'animate-spin' : ''} />
          Refresh
        </button>
      </div>

      {/* KPI Cards */}
      <div className="grid grid-cols-2 lg:grid-cols-3 xl:grid-cols-6 gap-3">
        <KpiCard label="Published Flows" value={kpis?.total_published_flows ?? '—'} icon={GitBranch} color="bg-primary/10 text-primary" />
        <KpiCard label="Active Sessions" value={kpis?.active_sessions_now ?? '—'} sub="right now" icon={Users} color="bg-emerald-500/10 text-emerald-400" />
        <KpiCard label="Completed (7d)" value={kpis?.completed_7d ?? '—'} icon={CheckCircle2} color="bg-blue-500/10 text-blue-400" />
        <KpiCard label="Errors (7d)" value={kpis?.error_sessions_7d ?? '—'} icon={AlertCircle} color="bg-red-500/10 text-red-400" />
        <KpiCard label="Handoffs (7d)" value={kpis?.handoff_sessions_7d ?? '—'} icon={ArrowLeftRight} color="bg-violet-500/10 text-violet-400" />
        <KpiCard label="Template Apps" value={kpis?.template_adoption_count ?? '—'} sub="total all time" icon={Layers} color="bg-amber-500/10 text-amber-400" />
      </div>

      {/* Session trend chart */}
      <div className="bg-card border border-border rounded-2xl p-5">
        <div className="flex items-center justify-between mb-4">
          <h2 className="text-sm font-semibold text-foreground">Session Trend — Last 7 Days</h2>
          {totalSessions7d > 0 && (
            <span className="text-[11px] text-muted-foreground">Error rate: <span className={Number(errorRate7d) > 10 ? 'text-red-400 font-bold' : 'text-foreground font-bold'}>{errorRate7d}%</span></span>
          )}
        </div>
        {trend.length === 0 ? (
          <div className="h-[200px] flex items-center justify-center text-sm text-muted-foreground">No session data yet</div>
        ) : (
          <ResponsiveContainer width="100%" height={220}>
            <LineChart data={trend}>
              <CartesianGrid strokeDasharray="3 3" stroke="hsl(var(--border))" vertical={false} />
              <XAxis
                dataKey="trend_date"
                tick={{ fontSize: 10, fill: CHART_MUTED }}
                tickFormatter={v => format(new Date(v), 'd MMM')}
                axisLine={false} tickLine={false}
              />
              <YAxis tick={{ fontSize: 10, fill: CHART_MUTED }} axisLine={false} tickLine={false} allowDecimals={false} />
              <Tooltip
                contentStyle={{ background: 'hsl(var(--card))', border: '1px solid hsl(var(--border))', borderRadius: '12px', fontSize: 12 }}
                labelFormatter={v => format(new Date(v as string), 'd MMM yyyy')}
              />
              <Legend wrapperStyle={{ fontSize: 11 }} />
              <Line type="monotone" dataKey="completed_count" name="Completed" stroke="#25D366" strokeWidth={2} dot={false} />
              <Line type="monotone" dataKey="active_count"    name="Active"    stroke="#3b82f6" strokeWidth={2} dot={false} />
              <Line type="monotone" dataKey="handoff_count"   name="Handoff"   stroke="#a78bfa" strokeWidth={2} dot={false} />
              <Line type="monotone" dataKey="error_count"     name="Error"     stroke="#ef4444" strokeWidth={2} dot={false} />
              <Line type="monotone" dataKey="expired_count"   name="Expired"   stroke={CHART_MUTED} strokeWidth={1.5} dot={false} strokeDasharray="4 2" />
            </LineChart>
          </ResponsiveContainer>
        )}
      </div>

      {/* Per-client flow table */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden">
        <div className="px-5 py-4 border-b border-border">
          <h2 className="text-sm font-semibold text-foreground">Per-Client Performance (30d)</h2>
        </div>
        {tenants.length === 0 ? (
          <div className="py-12 text-center text-sm text-muted-foreground">
            {loading ? 'Loading…' : 'No client data yet'}
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-border bg-muted/20">
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Client</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Flows</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Active Now</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Sessions (30d)</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">End-Customers</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Error Rate</th>
                </tr>
              </thead>
              <tbody>
                {tenants.map(t => (
                  <tr key={t.owner_id} className="border-b border-border/50 hover:bg-muted/20">
                    <td className="px-5 py-3">
                      <p className="text-xs font-medium text-foreground">{t.full_name ?? '—'}</p>
                      <p className="text-[10px] text-muted-foreground">{t.email}</p>
                    </td>
                    <td className="px-5 py-3 text-right text-xs text-foreground">{t.published_flows}</td>
                    <td className="px-5 py-3 text-right">
                      {t.active_sessions > 0 ? (
                        <span className="inline-flex items-center gap-1 text-xs font-bold text-emerald-400">
                          <span className="w-1.5 h-1.5 rounded-full bg-emerald-400 animate-pulse" />
                          {t.active_sessions}
                        </span>
                      ) : (
                        <span className="text-xs text-muted-foreground">0</span>
                      )}
                    </td>
                    <td className="px-5 py-3 text-right text-xs text-foreground">{t.sessions_30d.toLocaleString()}</td>
                    <td className="px-5 py-3 text-right text-xs text-foreground">{t.end_customer_count.toLocaleString()}</td>
                    <td className={`px-5 py-3 text-right text-xs font-bold ${
                      t.error_rate_30d > 10 ? 'text-red-400' :
                      t.error_rate_30d > 5  ? 'text-yellow-400' : 'text-emerald-400'
                    }`}>
                      {t.error_rate_30d.toFixed(1)}%
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  )
}
