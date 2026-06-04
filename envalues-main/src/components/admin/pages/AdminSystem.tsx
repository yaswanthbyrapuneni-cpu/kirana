import { Clock, Zap, CheckCircle2, XCircle, MailX, AlertTriangle, RefreshCw, Activity } from 'lucide-react'
import { formatDistanceToNow } from 'date-fns'
import { useAdminMessagesData } from '@/hooks/useAdminMessagesData'

function HealthIndicator({ ok, label }: { ok: boolean; label: string }) {
  return (
    <div className="flex items-center gap-2">
      <span className={`w-2 h-2 rounded-full ${ok ? 'bg-emerald-400' : 'bg-red-400 animate-pulse'}`} />
      <span className={`text-xs ${ok ? 'text-muted-foreground' : 'text-red-400 font-bold'}`}>{label}</span>
    </div>
  )
}

function StatRow({ label, value, highlight }: { label: string; value: string | number; highlight?: 'good' | 'warn' | 'bad' | 'neutral' }) {
  const colorMap = {
    good:    'text-emerald-400 font-bold',
    warn:    'text-yellow-400 font-bold',
    bad:     'text-red-400 font-bold',
    neutral: 'text-foreground',
  }
  return (
    <div className="flex items-center justify-between py-2.5 border-b border-border/50 last:border-0">
      <span className="text-xs text-muted-foreground">{label}</span>
      <span className={`text-xs ${colorMap[highlight ?? 'neutral']}`}>{value}</span>
    </div>
  )
}

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div className="bg-card border border-border rounded-2xl overflow-hidden">
      <div className="px-5 py-4 border-b border-border">
        <h2 className="text-sm font-semibold text-foreground">{title}</h2>
      </div>
      <div className="px-5 py-1">{children}</div>
    </div>
  )
}

function fmtAge(secs: number): string {
  if (secs < 60)  return `${Math.round(secs)}s`
  if (secs < 3600) return `${Math.round(secs / 60)}m`
  return `${(secs / 3600).toFixed(1)}h`
}

export default function AdminSystem() {
  const { queueHealth, deadLetters, loading, lastRefreshed, alerts, refresh } = useAdminMessagesData()

  const successRate = queueHealth
    ? queueHealth.sent_24h + queueHealth.failed_24h > 0
      ? ((queueHealth.sent_24h / (queueHealth.sent_24h + queueHealth.failed_24h)) * 100).toFixed(1) + '%'
      : '—'
    : '—'

  const failureBreakdown = deadLetters.reduce<Record<string, number>>((acc, dl) => {
    const key = dl.failure_reason ?? 'Unknown'
    acc[key] = (acc[key] ?? 0) + 1
    return acc
  }, {})
  const failureEntries = Object.entries(failureBreakdown).sort((a, b) => b[1] - a[1]).slice(0, 6)

  const anyAlert = alerts.latency || alerts.deadLetters || alerts.queue

  return (
    <div className="space-y-5 max-w-5xl">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold text-foreground font-display">System Health</h1>
          <p className="text-sm text-muted-foreground mt-0.5">
            Queue operations · auto-refreshes every 30s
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

      {/* System status bar */}
      <div className={`bg-card border rounded-2xl px-5 py-4 flex flex-wrap items-center gap-4 ${anyAlert ? 'border-red-500/40' : 'border-border'}`}>
        <div className="flex items-center gap-2 mr-2">
          <Activity size={14} className={anyAlert ? 'text-red-400' : 'text-emerald-400'} />
          <span className={`text-xs font-bold ${anyAlert ? 'text-red-400' : 'text-emerald-400'}`}>
            {anyAlert ? 'DEGRADED' : 'ALL SYSTEMS OPERATIONAL'}
          </span>
        </div>
        <HealthIndicator ok={!alerts.queue} label="Message Queue" />
        <HealthIndicator ok={!alerts.deadLetters} label="Dead Letter Rate" />
        <HealthIndicator ok={!alerts.latency} label="Reply Latency" />
        <HealthIndicator ok={(queueHealth?.stuck_jobs ?? 0) === 0} label="Workers" />
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
        {/* Queue depth */}
        <Section title="Outbox Queue Status">
          <StatRow
            label="Pending messages"
            value={queueHealth?.pending_count ?? '—'}
            highlight={
              (queueHealth?.pending_count ?? 0) > 100 ? 'warn' :
              (queueHealth?.pending_count ?? 0) > 0   ? 'neutral' : 'good'
            }
          />
          <StatRow
            label="Processing (locked)"
            value={queueHealth?.processing_count ?? '—'}
            highlight="neutral"
          />
          <StatRow
            label="Stuck jobs (lease expired)"
            value={queueHealth?.stuck_jobs ?? '—'}
            highlight={(queueHealth?.stuck_jobs ?? 0) > 0 ? 'bad' : 'good'}
          />
          <StatRow
            label="Oldest pending job age"
            value={queueHealth ? (queueHealth.pending_count > 0 ? fmtAge(queueHealth.oldest_pending_age_secs) : '—') : '—'}
            highlight={(queueHealth?.oldest_pending_age_secs ?? 0) > 120 ? 'bad' : (queueHealth?.oldest_pending_age_secs ?? 0) > 30 ? 'warn' : 'good'}
          />
          <StatRow
            label="Retry queue depth"
            value={queueHealth?.retry_queue_depth ?? '—'}
            highlight={(queueHealth?.retry_queue_depth ?? 0) > 20 ? 'warn' : 'neutral'}
          />
        </Section>

        {/* Delivery health */}
        <Section title="Delivery Health (24h)">
          <StatRow
            label="Messages sent"
            value={(queueHealth?.sent_24h ?? 0).toLocaleString()}
            highlight={(queueHealth?.sent_24h ?? 0) > 0 ? 'good' : 'neutral'}
          />
          <StatRow
            label="Failed attempts"
            value={(queueHealth?.failed_24h ?? 0).toLocaleString()}
            highlight={(queueHealth?.failed_24h ?? 0) > 10 ? 'warn' : 'good'}
          />
          <StatRow
            label="Dead letters"
            value={(queueHealth?.dead_letters_24h ?? 0).toLocaleString()}
            highlight={
              (queueHealth?.dead_letters_24h ?? 0) > 50 ? 'bad' :
              (queueHealth?.dead_letters_24h ?? 0) > 10 ? 'warn' : 'good'
            }
          />
          <StatRow
            label="Success rate"
            value={successRate}
            highlight={
              successRate === '—' ? 'neutral' :
              parseFloat(successRate) >= 99 ? 'good' :
              parseFloat(successRate) >= 95 ? 'warn' : 'bad'
            }
          />
        </Section>

        {/* Failure reason breakdown */}
        <Section title="Dead Letter Failure Reasons">
          {failureEntries.length === 0 ? (
            <div className="py-6 text-center text-sm text-muted-foreground">
              <CheckCircle2 size={20} className="text-emerald-400/40 mx-auto mb-1.5" />
              No dead letters in queue
            </div>
          ) : (
            <>
              {failureEntries.map(([reason, count]) => (
                <div key={reason} className="flex items-center justify-between py-2.5 border-b border-border/50 last:border-0">
                  <span className="text-xs text-muted-foreground truncate max-w-[200px]">{reason}</span>
                  <span className="text-xs font-bold text-red-400 ml-2">{count}</span>
                </div>
              ))}
            </>
          )}
        </Section>

        {/* Alert thresholds reference */}
        <Section title="Alert Thresholds">
          <StatRow label="P95 latency alert" value="> 5 000ms" highlight="neutral" />
          <StatRow label="Dead letters alert" value="> 50 in 24h" highlight="neutral" />
          <StatRow label="Stuck jobs alert"   value="> 5 jobs" highlight="neutral" />
          <StatRow label="Queue age alert"    value="> 120s oldest pending" highlight="neutral" />
          <div className="flex items-center gap-2 py-3">
            <span className="w-2 h-2 rounded-full bg-emerald-400" />
            <span className="text-[10px] text-muted-foreground">Within threshold</span>
            <span className="w-2 h-2 rounded-full bg-red-400 ml-3" />
            <span className="text-[10px] text-muted-foreground">Threshold breached</span>
          </div>
        </Section>
      </div>

      {/* Icon legend */}
      <div className="flex flex-wrap gap-4 text-[11px] text-muted-foreground">
        <span className="flex items-center gap-1.5"><Clock size={11} /> Pending in queue</span>
        <span className="flex items-center gap-1.5"><Zap size={11} /> Processing</span>
        <span className="flex items-center gap-1.5"><CheckCircle2 size={11} className="text-emerald-400" /> Delivered</span>
        <span className="flex items-center gap-1.5"><XCircle size={11} className="text-red-400" /> Failed attempt</span>
        <span className="flex items-center gap-1.5"><MailX size={11} className="text-rose-400" /> Dead letter</span>
        <span className="flex items-center gap-1.5"><AlertTriangle size={11} className="text-orange-400" /> Stuck / expired lease</span>
      </div>
    </div>
  )
}
