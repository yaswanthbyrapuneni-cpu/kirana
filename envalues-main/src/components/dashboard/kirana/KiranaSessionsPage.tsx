import { useState } from 'react'
import { RefreshCw, Loader2, MessageSquare, Clock, CheckCircle, Store, ChevronDown, ChevronUp } from 'lucide-react'
import { formatDistanceToNow } from 'date-fns'
import { useKiranaSessions, useKiranaConversations } from '@/hooks/useKiranaData'

const STATE_STYLES: Record<string, string> = {
  discovering:    'bg-blue-500/15 text-blue-400 border-blue-500/30',
  awaiting_reply: 'bg-amber-500/15 text-amber-400 border-amber-500/30',
  completed:      'bg-green-500/15 text-green-400 border-green-500/30',
}

const STATE_LABELS: Record<string, string> = {
  discovering:    'Discovering',
  awaiting_reply: 'Awaiting Reply',
  completed:      'Completed',
}

function ConversationThread({ sessionId }: { sessionId: string }) {
  const { conversations, loading } = useKiranaConversations(sessionId)

  if (loading) return (
    <div className="flex items-center justify-center py-4">
      <Loader2 size={16} className="animate-spin text-muted-foreground" />
    </div>
  )

  if (conversations.length === 0) return (
    <p className="text-xs text-muted-foreground px-3 py-3">No messages yet.</p>
  )

  return (
    <div className="space-y-2 px-3 py-3 max-h-64 overflow-y-auto">
      {conversations.map((conv) => (
        <div
          key={conv.id}
          className={[
            'flex gap-2',
            conv.actor === 'customer' ? 'justify-start' : 'justify-end',
          ].join(' ')}
        >
          <div
            className={[
              'max-w-[80%] px-3 py-1.5 rounded-xl text-xs',
              conv.actor === 'customer'
                ? 'bg-muted text-foreground rounded-tl-none'
                : conv.actor === 'owner'
                  ? 'bg-green-500/15 text-green-300 rounded-tr-none'
                  : 'bg-primary/10 text-primary rounded-tr-none',
            ].join(' ')}
          >
            <p className="font-medium text-[10px] opacity-70 mb-0.5">
              {conv.actor === 'customer' ? 'Customer' : conv.actor === 'owner' ? 'Owner' : 'System'}
            </p>
            {conv.body}
          </div>
        </div>
      ))}
    </div>
  )
}

export default function KiranaSessionsPage() {
  const { sessions, loading, refetch } = useKiranaSessions()
  const [expandedId, setExpandedId] = useState<string | null>(null)
  const [refreshing, setRefreshing] = useState(false)

  const handleRefresh = async () => {
    setRefreshing(true)
    await refetch()
    setRefreshing(false)
  }

  const toggleExpand = (id: string) =>
    setExpandedId((prev) => (prev === id ? null : id))

  const active = sessions.filter((s) => s.state !== 'completed')
  const completed = sessions.filter((s) => s.state === 'completed')

  return (
    <div className="space-y-6 max-w-3xl">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-lg font-semibold text-foreground">Kirana Sessions</h1>
          <p className="text-sm text-muted-foreground mt-0.5">
            Live view of customer conversations through your kirana marketplace.
          </p>
        </div>
        <button
          onClick={handleRefresh}
          disabled={refreshing}
          className="flex items-center gap-1.5 px-3 py-2 rounded-lg text-sm text-muted-foreground hover:text-foreground hover:bg-muted border border-border transition-colors"
        >
          <RefreshCw size={14} className={refreshing ? 'animate-spin' : ''} />
          Refresh
        </button>
      </div>

      {/* Stats strip */}
      <div className="grid grid-cols-3 gap-3">
        {[
          { label: 'Total Sessions', value: sessions.length },
          { label: 'Active', value: active.length },
          { label: 'Awaiting Reply', value: sessions.filter((s) => s.state === 'awaiting_reply').length },
        ].map((stat) => (
          <div key={stat.label} className="bg-card border border-border rounded-xl px-4 py-3">
            <p className="text-xs text-muted-foreground">{stat.label}</p>
            <p className="text-2xl font-semibold text-foreground mt-1">{stat.value}</p>
          </div>
        ))}
      </div>

      {loading ? (
        <div className="flex items-center justify-center py-16">
          <Loader2 size={24} className="animate-spin text-muted-foreground" />
        </div>
      ) : sessions.length === 0 ? (
        <div className="flex flex-col items-center justify-center py-16 text-center">
          <MessageSquare size={40} className="text-muted-foreground/40 mb-4" />
          <p className="text-sm font-medium text-foreground">No sessions yet</p>
          <p className="text-xs text-muted-foreground mt-1">Customer conversations will appear here once they message your kirana number</p>
        </div>
      ) : (
        <div className="space-y-4">
          {/* Active sessions */}
          {active.length > 0 && (
            <div>
              <p className="text-xs font-medium text-muted-foreground uppercase tracking-wider mb-2">Active ({active.length})</p>
              <div className="space-y-2">
                {active.map((session) => (
                  <SessionCard
                    key={session.id}
                    session={session}
                    expanded={expandedId === session.id}
                    onToggle={() => toggleExpand(session.id)}
                  />
                ))}
              </div>
            </div>
          )}

          {/* Completed sessions */}
          {completed.length > 0 && (
            <div>
              <p className="text-xs font-medium text-muted-foreground uppercase tracking-wider mb-2">Completed ({completed.length})</p>
              <div className="space-y-2">
                {completed.map((session) => (
                  <SessionCard
                    key={session.id}
                    session={session}
                    expanded={expandedId === session.id}
                    onToggle={() => toggleExpand(session.id)}
                  />
                ))}
              </div>
            </div>
          )}
        </div>
      )}
    </div>
  )
}

function SessionCard({
  session,
  expanded,
  onToggle,
}: {
  session: any
  expanded: boolean
  onToggle: () => void
}) {
  return (
    <div className="bg-card border border-border rounded-xl overflow-hidden">
      <button
        onClick={onToggle}
        className="w-full px-4 py-3 flex items-center gap-3 text-left hover:bg-muted/30 transition-colors"
      >
        <div className="w-8 h-8 rounded-full bg-primary/10 flex items-center justify-center shrink-0">
          <MessageSquare size={14} className="text-primary" />
        </div>

        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-2 flex-wrap">
            <span className="text-sm font-medium text-foreground">{session.customer_phone}</span>
            <span className={`px-2 py-0.5 rounded-full text-[11px] font-medium border ${STATE_STYLES[session.state] ?? 'bg-muted text-muted-foreground border-border'}`}>
              {STATE_LABELS[session.state] ?? session.state}
            </span>
          </div>

          <div className="flex items-center gap-3 mt-0.5 flex-wrap">
            {session.kirana_stores && (
              <span className="flex items-center gap-1 text-[11px] text-muted-foreground">
                <Store size={11} />
                {session.kirana_stores.store_name}
              </span>
            )}
            {session.last_order_text && (
              <span className="text-[11px] text-muted-foreground truncate max-w-[200px]">
                "{session.last_order_text}"
              </span>
            )}
            <span className="flex items-center gap-1 text-[11px] text-muted-foreground">
              <Clock size={11} />
              {formatDistanceToNow(new Date(session.updated_at), { addSuffix: true })}
            </span>
          </div>
        </div>

        {expanded ? <ChevronUp size={14} className="text-muted-foreground shrink-0" /> : <ChevronDown size={14} className="text-muted-foreground shrink-0" />}
      </button>

      {expanded && (
        <div className="border-t border-border bg-muted/20">
          <ConversationThread sessionId={session.id} />
        </div>
      )}
    </div>
  )
}
