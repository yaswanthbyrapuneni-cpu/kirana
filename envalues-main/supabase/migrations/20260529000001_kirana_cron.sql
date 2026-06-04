-- Schedule kirana-timeout edge function every 15 minutes via pg_cron.
-- This finds sessions where the store owner hasn't replied in 120 minutes
-- and automatically offers the customer the next available store.
--
-- Requires pg_cron extension enabled in Supabase Dashboard:
--   Database → Extensions → pg_cron → Enable
--
-- The function URL matches the Supabase project URL from SUPABASE_URL env var.
-- Update 'https://tbfmturpclqponehhdjq.supabase.co' if your project URL differs.

SELECT cron.schedule(
  'kirana-timeout-check',
  '*/15 * * * *',
  $$
    SELECT net.http_post(
      url := 'https://yzvxoezffmlptmwwfwgq.supabase.co/functions/v1/kirana-timeout',
      headers := '{"Content-Type": "application/json", "Authorization": "Bearer ' || current_setting('app.service_role_key', true) || '"}'::jsonb,
      body := '{}'::jsonb
    );
  $$
);
