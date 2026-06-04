import { RefreshCw, AlertTriangle, CheckCircle2, Clock, Inbox, Zap, XCircle, MailX } from 'lucide-react'
import {
  BarChart, Bar, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer, Legend,
} from 'recharts'
import { formatDistanceToNow, format } from 'date-fns'
import { useAdminMessagesData } from '@/hooks/useAdminMessagesData'

// ─── Helpers ─────────────────────────────────────────────────────────────────

function fmtMs(ms: number): string {
  if (ms === 0) return '—'
  if (ms < 1000) return `${Math.round(ms)}ms`
  return `${(ms / 1000).toFixed(2)}s`
}

function latencyColor(ms: number): string {
  if (ms === 0) return 'text-muted-foreground'
  if (ms < 2000) return 'text-emerald-400'
  if (ms < 5000) return 'text-yellow-400'
  return 'text-red-400'
}

// ─── Sub-components ──────────────────────────────────────────────────────────

function QueueKpiCard({ label, value, icon: Icon, color, alert }: {
  label: string; value: number | string; icon: React.ElementType; color: string; alert?: boolean
}) {
  return (
    <div className={`bg-card border rounded-2xl p-4 flex items-start gap-3 ${alert ? 'border-red-500/40' : 'border-border'}`}>
      <div className={`w-9 h-9 rounded-xl flex items-center justify-center shrink-0 ${color}`}>
        <Icon size={16} />
      </div>
      <div className="min-w-0">
        <p className="text-xl font-bold text-foreground leading-none">{value}</p>
        <p className="text-[11px] text-muted-foreground mt-1">{label}</p>
        {alert && <p className="text-[10px] text-red-400 mt-0.5 font-bold">● ALERT</p>}
      </div>
    </div>
  )
}

function AlertBanner({ message }: { message: string }) {
  return (
    <div className="flex items-center gap-2.5 bg-red-500/10 border border-red-500/30 rounded-xl px-4 py-3">
      <AlertTriangle size={14} className="text-red-400 shrink-0" />
      <p className="text-xs text-red-300">{message}</p>
    </div>
  )
}

const CHART_MUTED = '#6b7280'

// ─── Main ─────────────────────────────────────────────────────────────────────

export default function AdminMessages() {
  const { queueHealth, latency, deadLetters, throughput, loading, lastRefreshed, alerts, refresh } = useAdminMessagesData()

  const activeAlerts = [
    alerts.latency && 'P95 reply latency exceeds 5s for one or more clients.',
    alerts.deadLetters && 'More than 50 dead-letter messages in the last 24 hours.',
    alerts.queue && 'Queue has stuck jobs or messages older than 2 minutes.',
  ].filter(Boolean) as string[]

  return (
    <div className="space-y-5 max-w-7xl">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold text-foreground font-display">Messages</h1>
          <p className="text-sm text-muted-foreground mt-0.5">
            Delivery health, latency, and dead letters · auto-refreshes every 30s
          </p>
        </div>
        <div className="flex items-center gap-3">
          <span className="text-[11px] text-muted-foreground hidden sm:block">
            Updated {formatDistanceToNow(lastRefreshed, { addSuffix: true })}
          </span>
          <button
            onClick={refresh}
            disabled={loading}
            className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-border text-xs text-muted-foreground hover:text-foreground hover:bg-muted/50 transition-colors disabled:opacity-50"
          >
            <RefreshCw size={12} className={loading ? 'animate-spin' : ''} />
            Refresh
          </button>
        </div>
      </div>

      {/* Alert banners */}
      {activeAlerts.length > 0 && (
        <div className="space-y-2">
          {activeAlerts.map((msg, i) => <AlertBanner key={i} message={msg} />)}
        </div>
      )}

      {/* Section A — Queue health KPIs */}
      <div>
        <h2 className="text-xs font-bold text-muted-foreground uppercase tracking-widest mb-3">Queue Health</h2>
        <div className="grid grid-cols-2 sm:grid-cols-4 lg:grid-cols-8 gap-3">
          <QueueKpiCard label="Pending" value={queueHealth?.pending_count ?? '—'} icon={Clock} color="bg-yellow-500/10 text-yellow-400" />
          <QueueKpiCard label="Processing" value={queueHealth?.processing_count ?? '—'} icon={Zap} color="bg-blue-500/10 text-blue-400" />
          <QueueKpiCard label="Sent (24h)" value={queueHealth?.sent_24h ?? '—'} icon={CheckCircle2} color="bg-emerald-500/10 text-emerald-400" />
          <QueueKpiCard label="Failed (24h)" value={queueHealth?.failed_24h ?? '—'} icon={XCircle} color="bg-red-500/10 text-red-400" alert={alerts.queue} />
          <QueueKpiCard label="Dead Letters (24h)" value={queueHealth?.dead_letters_24h ?? '—'} icon={MailX} color="bg-rose-500/10 text-rose-400" alert={alerts.deadLetters} />
          <QueueKpiCard label="Stuck Jobs" value={queueHealth?.stuck_jobs ?? '—'} icon={AlertTriangle} color="bg-orange-500/10 text-orange-400" alert={(queueHealth?.stuck_jobs ?? 0) > 5} />
          <QueueKpiCard label="Retry Depth" value={queueHealth?.retry_queue_depth ?? '—'} icon={RefreshCw} color="bg-violet-500/10 text-violet-400" />
          <QueueKpiCard
            label="Oldest Pending"
            value={queueHealth ? (queueHealth.pending_count > 0 ? `${Math.round(queueHealth.oldest_pending_age_secs)}s` : '—') : '—'}
            icon={Inbox}
            color="bg-muted text-muted-foreground"
            alert={(queueHealth?.oldest_pending_age_secs ?? 0) > 120}
          />
        </div>
      </div>

      {/* Section B — Reply latency per client */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden">
        <div className="px-5 py-4 border-b border-border flex items-center justify-between">
          <h2 className="text-sm font-semibold text-foreground">Reply Latency by Client (24h)</h2>
          <span className="text-[10px] text-muted-foreground">Green &lt;2s · Yellow &lt;5s · Red ≥5s</span>
        </div>
        {latency.length === 0 ? (
          <div className="py-12 text-center text-sm text-muted-foreground">No sent messages in the last 24 hours</div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-border bg-muted/20">
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Client</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Avg</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">P50</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">P95</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Messages</th>
                </tr>
              </thead>
              <tbody>
                {latency.map(row => (
                  <tr key={row.owner_id} className="border-b border-border/50 hover:bg-muted/20">
                    <td className="px-5 py-3">
                      <p className="text-xs font-medium text-foreground">{row.full_name ?? '—'}</p>
                      <p className="text-[10px] text-muted-foreground">{row.email}</p>
                    </td>
                    <td className={`px-5 py-3 text-right text-xs font-mono font-bold ${latencyColor(row.avg_ms)}`}>
                      {fmtMs(row.avg_ms)}
                    </td>
                    <td className={`px-5 py-3 text-right text-xs font-mono font-bold ${latencyColor(row.p50_ms)}`}>
                      {fmtMs(row.p50_ms)}
                    </td>
                    <td className={`px-5 py-3 text-right text-xs font-mono font-bold ${latencyColor(row.p95_ms)}`}>
                      {fmtMs(row.p95_ms)}
                    </td>
                    <td className="px-5 py-3 text-right text-xs text-muted-foreground">
                      {row.sent_count.toLocaleString()}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Section C — Dead letter queue */}
      <div className="bg-card border border-border rounded-2xl overflow-hidden">
        <div className="px-5 py-4 border-b border-border">
          <h2 className="text-sm font-semibold text-foreground">
            Dead Letter Queue
            {deadLetters.length > 0 && (
              <span className="ml-2 text-[10px] font-bold bg-red-500/10 text-red-400 border border-red-500/20 px-1.5 py-0.5 rounded-full">
                {deadLetters.length}
              </span>
            )}
          </h2>
        </div>
        {deadLetters.length === 0 ? (
          <div className="py-12 text-center">
            <CheckCircle2 size={24} className="text-emerald-400/40 mx-auto mb-2" />
            <p className="text-sm text-muted-foreground">No dead letters — all messages delivered successfully</p>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-border bg-muted/20">
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Time</th>
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Client</th>
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">To</th>
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Reason</th>
                  <th className="text-right px-5 py-3 text-xs font-medium text-muted-foreground">Attempts</th>
                  <th className="text-left px-5 py-3 text-xs font-medium text-muted-foreground">Status</th>
                </tr>
              </thead>
              <tbody>
                {deadLetters.map(dl => (
                  <tr key={dl.id} className="border-b border-border/50 hover:bg-muted/20">
                    <td className="px-5 py-3 text-[11px] text-muted-foreground whitespace-nowrap">
                      {format(new Date(dl.created_at), 'd MMM HH:mm')}
                    </td>
                    <td className="px-5 py-3">
                      <p className="text-xs text-foreground">{dl.owner_name ?? dl.owner_email}</p>
                    </td>
                    <td className="px-5 py-3 text-xs font-mono text-muted-foreground">{dl.to_phone}</td>
                    <td className="px-5 py-3 text-xs text-red-400 max-w-[200px] truncate">
                      {dl.failure_reason ?? 'Unknown'}
                    </td>
                    <td className="px-5 py-3 text-right text-xs text-muted-foreground">{dl.attempt_count}</td>
                    <td className="px-5 py-3">
                      <span className={`text-[10px] font-bold px-2 py-0.5 rounded-full ${
                        dl.status === 'requeued' ? 'bg-blue-500/10 text-blue-400' :
                        dl.status === 'discarded' ? 'bg-muted text-muted-foreground' :
                        'bg-red-500/10 text-red-400'
                      }`}>{dl.status}</span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Section D — 14-day throughput chart */}
      <div className="bg-card border border-border rounded-2xl p-5">
        <h2 className="text-sm font-semibold text-foreground mb-4">14-Day Throughput (all clients)</h2>
        {throughput.length === 0 ? (
          <div className="h-[200px] flex items-center justify-center text-sm text-muted-foreground">No data yet</div>
        ) : (
          <ResponsiveContainer width="100%" height={220}>
            <BarChart data={throughput} barGap={2}>
              <CartesianGrid strokeDasharray="3 3" stroke="hsl(var(--border))" vertical={false} />
              <XAxis
                dataKey="usage_date"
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
              <Bar dataKey="sent_count"   name="Sent"   fill="#25D366" radius={[3, 3, 0, 0]} />
              <Bar dataKey="failed_count" name="Failed" fill="#ef4444" radius={[3, 3, 0, 0]} />
            </BarChart>
          </ResponsiveContainer>
        )}
      </div>
    </div>
  )
}
