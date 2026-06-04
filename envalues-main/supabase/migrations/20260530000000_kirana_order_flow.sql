-- Kirana order flow: order IDs, location storage, expanded states

ALTER TABLE public.kirana_sessions ADD COLUMN IF NOT EXISTS order_id TEXT;
ALTER TABLE public.kirana_sessions ADD COLUMN IF NOT EXISTS customer_lat DECIMAL(10,7);
ALTER TABLE public.kirana_sessions ADD COLUMN IF NOT EXISTS customer_lng DECIMAL(10,7);

ALTER TABLE public.kirana_sessions DROP CONSTRAINT IF EXISTS kirana_sessions_state_check;
ALTER TABLE public.kirana_sessions ADD CONSTRAINT kirana_sessions_state_check
  CHECK (state IN ('discovering', 'awaiting_reply', 'accepted', 'ready', 'completed'));

CREATE INDEX IF NOT EXISTS idx_kirana_sessions_order_id
  ON public.kirana_sessions(owner_id, order_id);
