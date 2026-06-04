-- Admin Analytics RPC Functions
-- SECURITY DEFINER: bypass RLS to aggregate across all tenants.
-- Each function verifies the caller is an admin via auth.uid() + owners.is_admin.

-- ─── 1. Platform-wide KPIs ──────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_platform_metrics()
RETURNS TABLE (
  total_owners            bigint,
  active_users            bigint,
  active_wa_accounts      bigint,
  active_subscriptions    bigint,
  cancelled_subscriptions bigint,
  new_users_this_week     bigint,
  new_users_this_month    bigint,
  sessions_today          bigint,
  sessions_this_month     bigint,
  total_end_customers     bigint,
  messages_sent_today     bigint,
  failed_today            bigint,
  avg_latency_ms          numeric,
  p95_latency_ms          numeric,
  pending_outbox_count    bigint,
  stuck_jobs_count        bigint
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_today       timestamptz := date_trunc('day', now());
  v_month_start timestamptz := date_trunc('month', now());
  v_week_ago    timestamptz := now() - interval '7 days';
  v_24h_ago     timestamptz := now() - interval '24 hours';
BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY SELECT
    (SELECT COUNT(*)::bigint FROM owners),
    (SELECT COUNT(*)::bigint FROM owners WHERE is_active = true),
    (SELECT COUNT(*)::bigint FROM whatsapp_accounts WHERE status IN ('active','expiring')),
    (SELECT COUNT(*)::bigint FROM subscriptions WHERE status = 'active'),
    (SELECT COUNT(*)::bigint FROM subscriptions WHERE status = 'cancelled'),
    (SELECT COUNT(*)::bigint FROM owners WHERE created_at >= v_week_ago),
    (SELECT COUNT(*)::bigint FROM owners WHERE created_at >= v_month_start),
    (SELECT COUNT(*)::bigint FROM flow_sessions WHERE created_at >= v_today),
    (SELECT COUNT(*)::bigint FROM flow_sessions WHERE created_at >= v_month_start),
    (SELECT COUNT(*)::bigint FROM contacts),
    (SELECT COALESCE(SUM(sent_count),0)::bigint FROM tenant_whatsapp_usage_daily WHERE usage_date = CURRENT_DATE),
    (SELECT COUNT(*)::bigint FROM whatsapp_dead_letter WHERE created_at >= v_today),
    (SELECT COALESCE(
       AVG(EXTRACT(EPOCH FROM (sent_at - created_at)) * 1000), 0
     )::numeric
     FROM whatsapp_outbox
     WHERE status = 'sent' AND sent_at IS NOT NULL AND sent_at > created_at AND created_at >= v_24h_ago),
    (SELECT COALESCE(
       percentile_cont(0.95) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (sent_at - created_at)) * 1000), 0
     )::numeric
     FROM whatsapp_outbox
     WHERE status = 'sent' AND sent_at IS NOT NULL AND sent_at > created_at AND created_at >= v_24h_ago),
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status = 'pending'),
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status = 'processing' AND lease_expires_at < now());
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_platform_metrics() TO authenticated;

-- ─── 2. Per-tenant health summary ───────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_tenant_health_summary(p_limit int DEFAULT 100)
RETURNS TABLE (
  owner_id             uuid,
  email                text,
  full_name            text,
  end_customer_count   bigint,
  sessions_30d         bigint,
  active_sessions      bigint,
  sent_today           bigint,
  failed_today         bigint,
  avg_latency_ms       numeric,
  rate_limit_usage_pct numeric,
  template_apps_count  bigint,
  published_flows      bigint,
  error_rate_30d       numeric
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_today timestamptz := date_trunc('day', now());
  v_30d   timestamptz := now() - interval '30 days';
  v_hour  timestamptz := date_trunc('hour', now());
  v_24h   timestamptz := now() - interval '24 hours';
BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY
  SELECT
    o.id,
    o.email,
    o.full_name,
    COALESCE(c.cnt,   0)::bigint,
    COALESCE(fs30.cnt, 0)::bigint,
    COALESCE(fsa.cnt,  0)::bigint,
    COALESCE(ud.sent,  0)::bigint,
    COALESCE(dl.cnt,   0)::bigint,
    COALESCE(lat.avg_ms, 0)::numeric,
    COALESCE(rl_u.pct,  0)::numeric,
    COALESCE(ta.cnt,   0)::bigint,
    COALESCE(pf.cnt,   0)::bigint,
    CASE WHEN COALESCE(fs30.cnt, 0) > 0
      THEN ROUND(COALESCE(err30.cnt, 0)::numeric / fs30.cnt * 100, 1)
      ELSE 0
    END::numeric
  FROM owners o
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::bigint cnt FROM contacts WHERE owner_id = o.id
  ) c ON true
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::bigint cnt FROM flow_sessions WHERE owner_id = o.id AND created_at >= v_30d
  ) fs30 ON true
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::bigint cnt FROM flow_sessions WHERE owner_id = o.id AND status = 'active'
  ) fsa ON true
  LEFT JOIN LATERAL (
    SELECT COALESCE(sent_count, 0)::bigint sent
    FROM tenant_whatsapp_usage_daily WHERE owner_id = o.id AND usage_date = CURRENT_DATE
  ) ud ON true
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::bigint cnt FROM whatsapp_dead_letter WHERE owner_id = o.id AND created_at >= v_today
  ) dl ON true
  LEFT JOIN LATERAL (
    SELECT COALESCE(AVG(EXTRACT(EPOCH FROM (wo.sent_at - wo.created_at)) * 1000), 0)::numeric avg_ms
    FROM whatsapp_outbox wo
    WHERE wo.owner_id = o.id AND wo.status = 'sent'
      AND wo.sent_at IS NOT NULL AND wo.sent_at > wo.created_at AND wo.created_at >= v_24h
  ) lat ON true
  LEFT JOIN LATERAL (
    SELECT COALESCE(SUM(rl.request_count)::numeric / 300 * 100, 0)::numeric pct
    FROM rate_limits rl
    WHERE rl.owner_id::text = o.id::text AND rl.window_start = v_hour
  ) rl_u ON true
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::bigint cnt FROM flow_template_applications WHERE owner_id = o.id AND status = 'succeeded'
  ) ta ON true
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::bigint cnt FROM flows WHERE owner_id = o.id AND status = 'published'
  ) pf ON true
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::bigint cnt FROM flow_sessions WHERE owner_id = o.id AND status = 'error' AND created_at >= v_30d
  ) err30 ON true
  ORDER BY fsa.cnt DESC, fs30.cnt DESC
  LIMIT p_limit;
END; $$;

GRANT EXECUTE ON FUNCTION get_tenant_health_summary(int) TO authenticated;

-- ─── 3. Queue health snapshot ────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_queue_health()
RETURNS TABLE (
  pending_count           bigint,
  processing_count        bigint,
  sent_24h                bigint,
  failed_24h              bigint,
  dead_letters_24h        bigint,
  stuck_jobs              bigint,
  oldest_pending_age_secs numeric,
  retry_queue_depth       bigint
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_24h timestamptz := now() - interval '24 hours'; BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY SELECT
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status = 'pending'),
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status = 'processing'),
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status = 'sent' AND sent_at >= v_24h),
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status IN ('failed','dead_letter') AND updated_at >= v_24h),
    (SELECT COUNT(*)::bigint FROM whatsapp_dead_letter WHERE created_at >= v_24h),
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status = 'processing' AND lease_expires_at < now()),
    (SELECT COALESCE(EXTRACT(EPOCH FROM (now() - MIN(created_at))), 0)::numeric FROM whatsapp_outbox WHERE status = 'pending'),
    (SELECT COUNT(*)::bigint FROM whatsapp_outbox WHERE status = 'pending' AND attempt_count > 0);
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_queue_health() TO authenticated;

-- ─── 4. Flow analytics KPIs ─────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_flow_analytics()
RETURNS TABLE (
  total_published_flows   bigint,
  active_sessions_now     bigint,
  completed_7d            bigint,
  error_sessions_7d       bigint,
  handoff_sessions_7d     bigint,
  template_adoption_count bigint
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_7d timestamptz := now() - interval '7 days'; BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY SELECT
    (SELECT COUNT(*)::bigint FROM flows WHERE status = 'published'),
    (SELECT COUNT(*)::bigint FROM flow_sessions WHERE status = 'active'),
    (SELECT COUNT(*)::bigint FROM flow_sessions WHERE status = 'completed' AND created_at >= v_7d),
    (SELECT COUNT(*)::bigint FROM flow_sessions WHERE status = 'error' AND created_at >= v_7d),
    (SELECT COUNT(*)::bigint FROM flow_sessions WHERE status = 'handoff' AND created_at >= v_7d),
    (SELECT COUNT(*)::bigint FROM flow_template_applications WHERE status = 'succeeded');
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_flow_analytics() TO authenticated;

-- ─── 5. Per-owner latency breakdown ─────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_latency_by_owner()
RETURNS TABLE (
  owner_id   uuid,
  email      text,
  full_name  text,
  avg_ms     numeric,
  p50_ms     numeric,
  p95_ms     numeric,
  sent_count bigint
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_24h timestamptz := now() - interval '24 hours'; BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY
  SELECT
    o.id,
    o.email,
    o.full_name,
    COALESCE(AVG(EXTRACT(EPOCH FROM (wo.sent_at - wo.created_at)) * 1000), 0)::numeric,
    COALESCE(percentile_cont(0.5)  WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (wo.sent_at - wo.created_at)) * 1000), 0)::numeric,
    COALESCE(percentile_cont(0.95) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (wo.sent_at - wo.created_at)) * 1000), 0)::numeric,
    COUNT(wo.id)::bigint
  FROM owners o
  INNER JOIN whatsapp_outbox wo
    ON wo.owner_id = o.id
    AND wo.status = 'sent'
    AND wo.sent_at IS NOT NULL
    AND wo.sent_at > wo.created_at
    AND wo.created_at >= v_24h
  GROUP BY o.id, o.email, o.full_name
  ORDER BY AVG(EXTRACT(EPOCH FROM (wo.sent_at - wo.created_at)) * 1000) DESC;
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_latency_by_owner() TO authenticated;

-- ─── 6. Dead letters with owner info ────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_dead_letters(p_limit int DEFAULT 50)
RETURNS TABLE (
  id             uuid,
  owner_id       uuid,
  owner_email    text,
  owner_name     text,
  to_phone       text,
  failure_reason text,
  attempt_count  int,
  created_at     timestamptz,
  status         text
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY
  SELECT dl.id, dl.owner_id, o.email, o.full_name,
         dl.to_phone, dl.failure_reason, dl.attempt_count, dl.created_at, dl.status
  FROM whatsapp_dead_letter dl
  LEFT JOIN owners o ON o.id = dl.owner_id
  ORDER BY dl.created_at DESC
  LIMIT p_limit;
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_dead_letters(int) TO authenticated;

-- ─── 7. Daily throughput chart ───────────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_throughput_daily(p_days int DEFAULT 14)
RETURNS TABLE (
  usage_date    date,
  sent_count    bigint,
  failed_count  bigint,
  retried_count bigint
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY
  SELECT
    d.usage_date,
    COALESCE(SUM(d.sent_count),    0)::bigint,
    COALESCE(SUM(d.failed_count),  0)::bigint,
    COALESCE(SUM(d.retried_count), 0)::bigint
  FROM tenant_whatsapp_usage_daily d
  WHERE d.usage_date >= CURRENT_DATE - p_days
  GROUP BY d.usage_date
  ORDER BY d.usage_date;
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_throughput_daily(int) TO authenticated;

-- ─── 8. Session trend by date + status ──────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_session_trend(p_days int DEFAULT 7)
RETURNS TABLE (
  trend_date      date,
  active_count    bigint,
  completed_count bigint,
  error_count     bigint,
  handoff_count   bigint,
  expired_count   bigint
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_start timestamptz := now() - (p_days || ' days')::interval; BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY
  SELECT
    created_at::date AS trend_date,
    COUNT(*) FILTER (WHERE status = 'active')::bigint,
    COUNT(*) FILTER (WHERE status = 'completed')::bigint,
    COUNT(*) FILTER (WHERE status = 'error')::bigint,
    COUNT(*) FILTER (WHERE status = 'handoff')::bigint,
    COUNT(*) FILTER (WHERE status = 'expired')::bigint
  FROM flow_sessions
  WHERE created_at >= v_start
  GROUP BY created_at::date
  ORDER BY trend_date;
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_session_trend(int) TO authenticated;

-- ─── 9. Rate limits per tenant ───────────────────────────────────────────────
CREATE OR REPLACE FUNCTION get_admin_rate_limits(p_limit int DEFAULT 20)
RETURNS TABLE (
  owner_id      text,
  owner_email   text,
  owner_name    text,
  endpoint      text,
  request_count int,
  window_start  timestamptz,
  usage_pct     numeric
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_hour timestamptz := date_trunc('hour', now()); BEGIN
  IF NOT EXISTS (SELECT 1 FROM owners WHERE id = auth.uid() AND is_admin = true) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;
  RETURN QUERY
  SELECT
    rl.owner_id::text,
    o.email,
    o.full_name,
    rl.endpoint,
    rl.request_count,
    rl.window_start,
    ROUND((rl.request_count::numeric / 300 * 100), 1)
  FROM rate_limits rl
  LEFT JOIN owners o ON o.id::text = rl.owner_id::text
  WHERE rl.window_start >= v_hour
  ORDER BY rl.request_count DESC
  LIMIT p_limit;
END; $$;

GRANT EXECUTE ON FUNCTION get_admin_rate_limits(int) TO authenticated;
