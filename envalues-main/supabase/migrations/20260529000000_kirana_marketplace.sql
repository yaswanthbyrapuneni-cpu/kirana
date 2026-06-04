-- Kirana Marketplace tables
-- Integrated into AlaChat as a marketplace module.
-- All tables are owner-scoped (owner_id = the AlaChat account running the kirana marketplace).

-- ── kirana_stores ─────────────────────────────────────────────────────────────
-- Manually managed by the operator (no self-registration).
-- Each store has an owner_whatsapp (personal number) where orders are relayed.

CREATE TABLE IF NOT EXISTS public.kirana_stores (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id            uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  store_name          text NOT NULL,
  owner_name          text NOT NULL,
  owner_whatsapp      text NOT NULL,          -- personal WhatsApp number, E.164
  address             text,
  latitude            numeric(10, 7) NOT NULL,
  longitude           numeric(10, 7) NOT NULL,
  city                text NOT NULL DEFAULT 'vizag',
  categories          text[] NOT NULL DEFAULT '{}',
  status              text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'inactive')),
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_kirana_stores_owner_status
  ON public.kirana_stores(owner_id, status);

DROP TRIGGER IF EXISTS kirana_stores_updated_at ON public.kirana_stores;
CREATE TRIGGER kirana_stores_updated_at
  BEFORE UPDATE ON public.kirana_stores
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.kirana_stores ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "kirana_stores_owner_all" ON public.kirana_stores;
CREATE POLICY "kirana_stores_owner_all" ON public.kirana_stores
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "admin_select_all_kirana_stores" ON public.kirana_stores;
CREATE POLICY "admin_select_all_kirana_stores" ON public.kirana_stores
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- ── kirana_sessions ───────────────────────────────────────────────────────────
-- Tracks each customer's active discovery/ordering conversation.
-- One active session per customer phone at a time.

CREATE TABLE IF NOT EXISTS public.kirana_sessions (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id            uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  customer_phone      text NOT NULL,
  state               text NOT NULL DEFAULT 'discovering'
                        CHECK (state IN ('discovering', 'awaiting_reply', 'completed')),
  selected_store_id   uuid REFERENCES public.kirana_stores(id) ON DELETE SET NULL,
  stores_shown        text[] NOT NULL DEFAULT '{}',  -- store ids already shown
  last_order_text     text,                           -- raw order text from customer
  forwarded_at        timestamptz,                    -- when order was sent to owner
  expires_at          timestamptz NOT NULL DEFAULT (now() + interval '24 hours'),
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT kirana_sessions_owner_customer_unique UNIQUE (owner_id, customer_phone)
);

CREATE INDEX IF NOT EXISTS idx_kirana_sessions_owner_state
  ON public.kirana_sessions(owner_id, state);

CREATE INDEX IF NOT EXISTS idx_kirana_sessions_expires
  ON public.kirana_sessions(expires_at);

DROP TRIGGER IF EXISTS kirana_sessions_updated_at ON public.kirana_sessions;
CREATE TRIGGER kirana_sessions_updated_at
  BEFORE UPDATE ON public.kirana_sessions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.kirana_sessions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "kirana_sessions_owner_all" ON public.kirana_sessions;
CREATE POLICY "kirana_sessions_owner_all" ON public.kirana_sessions
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "admin_select_all_kirana_sessions" ON public.kirana_sessions;
CREATE POLICY "admin_select_all_kirana_sessions" ON public.kirana_sessions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- ── kirana_conversations ──────────────────────────────────────────────────────
-- Immutable audit log of every message relayed through the system.

CREATE TABLE IF NOT EXISTS public.kirana_conversations (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id            uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  session_id          uuid REFERENCES public.kirana_sessions(id) ON DELETE SET NULL,
  store_id            uuid REFERENCES public.kirana_stores(id) ON DELETE SET NULL,
  customer_phone      text NOT NULL,
  direction           text NOT NULL CHECK (direction IN ('inbound', 'outbound')),
  actor               text NOT NULL CHECK (actor IN ('customer', 'owner', 'system')),
  body                text NOT NULL,
  meta_message_id     text UNIQUE,               -- deduplication
  created_at          timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_kirana_conv_owner_customer
  ON public.kirana_conversations(owner_id, customer_phone, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_kirana_conv_session
  ON public.kirana_conversations(session_id, created_at DESC);

ALTER TABLE public.kirana_conversations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "kirana_conv_owner_all" ON public.kirana_conversations;
CREATE POLICY "kirana_conv_owner_all" ON public.kirana_conversations
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "admin_select_all_kirana_conv" ON public.kirana_conversations;
CREATE POLICY "admin_select_all_kirana_conv" ON public.kirana_conversations
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- ── kirana_mode flag on owners ────────────────────────────────────────────────
-- Marks which owner accounts are running the kirana marketplace.
-- The webhook checks this to route messages to kirana handler instead of flow engine.

ALTER TABLE public.owners ADD COLUMN IF NOT EXISTS is_kirana_account boolean NOT NULL DEFAULT false;
