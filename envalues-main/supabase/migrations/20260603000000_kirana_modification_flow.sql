-- Kirana modification flow: pending mod tracking + secondary parallel order
ALTER TABLE kirana_sessions
  ADD COLUMN IF NOT EXISTS pending_modification TEXT,
  ADD COLUMN IF NOT EXISTS secondary_order_id TEXT,
  ADD COLUMN IF NOT EXISTS secondary_store_id UUID REFERENCES kirana_stores(id),
  ADD COLUMN IF NOT EXISTS secondary_order_state TEXT;
