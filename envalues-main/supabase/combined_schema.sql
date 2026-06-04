-- ============================================================
-- AlaChat + Kirana Marketplace -- Combined Schema Migration
-- Run this entire file once in Supabase SQL Editor
-- ============================================================


-- ── 20260101000000_initial_schema.sql ──────────────────────────────────
-- supabase/migrations/20260101000000_initial_schema.sql
-- Foundation schema: all base tables that subsequent migrations expect to exist.
-- Applied first due to timestamp prefix.

-- ── Utility: updated_at trigger function ─────────────────────────────────────
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END;
$$;

-- ── owners ────────────────────────────────────────────────────────────────────
-- Maps 1:1 with auth.users. Created by handle_new_user trigger on signup.
CREATE TABLE IF NOT EXISTS public.owners (
  id                    uuid PRIMARY KEY,
  email                 text NOT NULL,
  password_hash         text NOT NULL DEFAULT 'auth_managed',
  full_name             text NOT NULL DEFAULT '',
  whatsapp_business_number text NOT NULL DEFAULT '',
  whatsapp_api_token    text,
  is_active             boolean DEFAULT true,
  onboarding_completed  boolean DEFAULT false,
  plan_type             text DEFAULT 'free',
  enterprise_id         uuid,
  brand_name            text,
  brand_logo_url        text,
  brand_primary_color   text,
  max_clients           integer,
  created_at            timestamptz DEFAULT now(),
  updated_at            timestamptz DEFAULT now()
);

ALTER TABLE public.owners ENABLE ROW LEVEL SECURITY;

CREATE TRIGGER owners_updated_at BEFORE UPDATE ON public.owners
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── chatbots ──────────────────────────────────────────────────────────────────
-- One chatbot per owner (1:1 enforced by unique constraint on owner_id).
CREATE TABLE IF NOT EXISTS public.chatbots (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id          uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  chatbot_name      text NOT NULL DEFAULT 'My Bot',
  greeting_message  text NOT NULL DEFAULT 'Welcome! How can I help you today?',
  farewell_message  text NOT NULL DEFAULT 'Thank you! Goodbye.',
  is_active         boolean DEFAULT false,
  created_at        timestamptz DEFAULT now(),
  updated_at        timestamptz DEFAULT now(),
  UNIQUE(owner_id)
);

ALTER TABLE public.chatbots ENABLE ROW LEVEL SECURITY;

CREATE TRIGGER chatbots_updated_at BEFORE UPDATE ON public.chatbots
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── qa_pairs ──────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.qa_pairs (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chatbot_id          uuid NOT NULL REFERENCES public.chatbots(id) ON DELETE CASCADE,
  question_text       text NOT NULL,
  answer_text         text NOT NULL DEFAULT '',
  is_main_question    boolean DEFAULT false,
  parent_question_id  uuid REFERENCES public.qa_pairs(id) ON DELETE SET NULL,
  display_order       integer NOT NULL DEFAULT 1,
  is_active           boolean DEFAULT true,
  media_url           text,
  media_type          text,
  created_at          timestamptz DEFAULT now(),
  updated_at          timestamptz DEFAULT now()
);

ALTER TABLE public.qa_pairs ENABLE ROW LEVEL SECURITY;

CREATE INDEX IF NOT EXISTS idx_qa_pairs_chatbot ON public.qa_pairs(chatbot_id);
CREATE INDEX IF NOT EXISTS idx_qa_pairs_parent ON public.qa_pairs(parent_question_id);

CREATE TRIGGER qa_pairs_updated_at BEFORE UPDATE ON public.qa_pairs
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── customer_sessions ─────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.customer_sessions (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chatbot_id            uuid NOT NULL REFERENCES public.chatbots(id) ON DELETE CASCADE,
  customer_phone_number text NOT NULL,
  current_question_id   uuid REFERENCES public.qa_pairs(id) ON DELETE SET NULL,
  session_state         text DEFAULT 'active',
  last_activity_at      timestamptz DEFAULT now(),
  created_at            timestamptz DEFAULT now()
);

ALTER TABLE public.customer_sessions ENABLE ROW LEVEL SECURITY;

CREATE INDEX IF NOT EXISTS idx_customer_sessions_chatbot ON public.customer_sessions(chatbot_id);
CREATE INDEX IF NOT EXISTS idx_customer_sessions_phone ON public.customer_sessions(chatbot_id, customer_phone_number);

-- ── subscriptions ─────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.subscriptions (
  id                        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id                  uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  chatbot_id                uuid NOT NULL REFERENCES public.chatbots(id) ON DELETE CASCADE,
  amount                    integer NOT NULL DEFAULT 0,
  status                    text NOT NULL DEFAULT 'inactive',
  razorpay_payment_id       text,
  razorpay_subscription_id  text,
  current_period_start      timestamptz,
  current_period_end        timestamptz,
  created_at                timestamptz DEFAULT now(),
  updated_at                timestamptz DEFAULT now(),
  UNIQUE(chatbot_id)
);

ALTER TABLE public.subscriptions ENABLE ROW LEVEL SECURITY;

CREATE TRIGGER subscriptions_updated_at BEFORE UPDATE ON public.subscriptions
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- ── Auth trigger: create owner + chatbot on signup ───────────────────────────
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  INSERT INTO public.owners (id, email, full_name, whatsapp_business_number, is_active, onboarding_completed)
  VALUES (
    NEW.id, NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'New Owner'),
    COALESCE(NEW.raw_user_meta_data->>'whatsapp_business_number', ''),
    true, false
  );
  INSERT INTO public.chatbots (owner_id, chatbot_name, greeting_message, farewell_message, is_active)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'My') || '''s Bot',
    E'Welcome! How can I help you today? 😊\n\nPlease select an option below to get started.',
    E'Thank you for contacting us! 🙏\nHave a wonderful day! ✨',
    false
  );
  RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();



-- ── 20260308210129_ba290a1e-073a-4925-bdc8-0d7157e5b775.sql ──────────────────────────────────
ALTER TABLE public.owners DROP CONSTRAINT IF EXISTS owners_whatsapp_business_number_key;



-- ── 20260308210552_21b290c3-c7c4-47ee-923b-ddc33aa98a69.sql ──────────────────────────────────

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  INSERT INTO public.owners (
    id, email, password_hash, full_name,
    whatsapp_business_number, is_active, onboarding_completed
  )
  VALUES (
    NEW.id, NEW.email, 'auth_managed',
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'New Owner'),
    COALESCE(NEW.raw_user_meta_data->>'whatsapp_business_number', ''),
    true, false
  );

  INSERT INTO public.chatbots (
    owner_id, chatbot_name, greeting_message, farewell_message, is_active
  )
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'My') || '''s Bot',
    E'Welcome! How can I help you today? 😊\n\nPlease select an option below to get started.',
    E'Thank you for contacting us! 🙏\nHave a wonderful day! ✨',
    false
  );

  RETURN NEW;
END;
$$;



-- ── 20260308210606_d5348ad3-ee1f-43bd-9e62-53a0335bb882.sql ──────────────────────────────────

ALTER FUNCTION public.handle_new_user() SET search_path = public;
ALTER FUNCTION public.update_updated_at_column() SET search_path = public;



-- ── 20260309033758_2d2ed3b1-fb9e-4d5f-b46a-1a03e6d8ba31.sql ──────────────────────────────────

-- 1. Drop all existing RESTRICTIVE policies and recreate as PERMISSIVE

-- owners table
DROP POLICY IF EXISTS "Owners can update own data" ON public.owners;
DROP POLICY IF EXISTS "Owners can view own data" ON public.owners;

CREATE POLICY "Owners can view own data" ON public.owners
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (id = auth.uid());

CREATE POLICY "Owners can update own data" ON public.owners
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (id = auth.uid());

-- chatbots table
DROP POLICY IF EXISTS "Owners can create own chatbot" ON public.chatbots;
DROP POLICY IF EXISTS "Owners can delete own chatbot" ON public.chatbots;
DROP POLICY IF EXISTS "Owners can update own chatbot" ON public.chatbots;
DROP POLICY IF EXISTS "Owners can view own chatbot" ON public.chatbots;

CREATE POLICY "Owners can view own chatbot" ON public.chatbots
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (owner_id = auth.uid());

CREATE POLICY "Owners can create own chatbot" ON public.chatbots
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (owner_id = auth.uid());

CREATE POLICY "Owners can update own chatbot" ON public.chatbots
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (owner_id = auth.uid());

CREATE POLICY "Owners can delete own chatbot" ON public.chatbots
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (owner_id = auth.uid());

-- qa_pairs table
DROP POLICY IF EXISTS "Owners can create own qa_pairs" ON public.qa_pairs;
DROP POLICY IF EXISTS "Owners can delete own qa_pairs" ON public.qa_pairs;
DROP POLICY IF EXISTS "Owners can update own qa_pairs" ON public.qa_pairs;
DROP POLICY IF EXISTS "Owners can view own qa_pairs" ON public.qa_pairs;

CREATE POLICY "Owners can view own qa_pairs" ON public.qa_pairs
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

CREATE POLICY "Owners can create own qa_pairs" ON public.qa_pairs
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

CREATE POLICY "Owners can update own qa_pairs" ON public.qa_pairs
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

CREATE POLICY "Owners can delete own qa_pairs" ON public.qa_pairs
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

-- customer_sessions table
DROP POLICY IF EXISTS "Owners can view own chatbot sessions" ON public.customer_sessions;

CREATE POLICY "Owners can view own chatbot sessions" ON public.customer_sessions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

-- subscriptions table: remove INSERT/UPDATE from authenticated, keep only SELECT
DROP POLICY IF EXISTS "owners_insert_own_subscriptions" ON public.subscriptions;
DROP POLICY IF EXISTS "owners_select_own_subscriptions" ON public.subscriptions;
DROP POLICY IF EXISTS "owners_update_own_subscriptions" ON public.subscriptions;

CREATE POLICY "owners_select_own_subscriptions" ON public.subscriptions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (owner_id = auth.uid());

-- Revoke password_hash from being readable by authenticated/anon
REVOKE SELECT (password_hash) ON public.owners FROM authenticated, anon;



-- ── 20260309040622_b6274656-108e-4792-8f0a-486fd38b5965.sql ──────────────────────────────────
-- =====================================================
-- SECURITY HARDENING MIGRATION (Fixed)
-- Phase 1: Fix RLS policies + Create security tables
-- =====================================================

-- 1. DROP ALL EXISTING POLICIES (they are RESTRICTIVE)
-- owners
DROP POLICY IF EXISTS "Owners can view own data" ON public.owners;
DROP POLICY IF EXISTS "Owners can update own data" ON public.owners;

-- chatbots
DROP POLICY IF EXISTS "Owners can view own chatbot" ON public.chatbots;
DROP POLICY IF EXISTS "Owners can create own chatbot" ON public.chatbots;
DROP POLICY IF EXISTS "Owners can update own chatbot" ON public.chatbots;
DROP POLICY IF EXISTS "Owners can delete own chatbot" ON public.chatbots;

-- qa_pairs
DROP POLICY IF EXISTS "Owners can view own qa_pairs" ON public.qa_pairs;
DROP POLICY IF EXISTS "Owners can create own qa_pairs" ON public.qa_pairs;
DROP POLICY IF EXISTS "Owners can update own qa_pairs" ON public.qa_pairs;
DROP POLICY IF EXISTS "Owners can delete own qa_pairs" ON public.qa_pairs;

-- customer_sessions
DROP POLICY IF EXISTS "Owners can view own chatbot sessions" ON public.customer_sessions;

-- subscriptions
DROP POLICY IF EXISTS "owners_select_own_subscriptions" ON public.subscriptions;

-- 2. RECREATE ALL POLICIES AS PERMISSIVE

-- owners table
CREATE POLICY "owners_select_own" ON public.owners
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (id = auth.uid());

CREATE POLICY "owners_update_own" ON public.owners
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (id = auth.uid());

-- chatbots table
CREATE POLICY "chatbots_select_own" ON public.chatbots
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (owner_id = auth.uid());

CREATE POLICY "chatbots_insert_own" ON public.chatbots
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (owner_id = auth.uid());

CREATE POLICY "chatbots_update_own" ON public.chatbots
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (owner_id = auth.uid());

CREATE POLICY "chatbots_delete_own" ON public.chatbots
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (owner_id = auth.uid());

-- qa_pairs table
CREATE POLICY "qa_pairs_select_own" ON public.qa_pairs
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

CREATE POLICY "qa_pairs_insert_own" ON public.qa_pairs
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

CREATE POLICY "qa_pairs_update_own" ON public.qa_pairs
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

CREATE POLICY "qa_pairs_delete_own" ON public.qa_pairs
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

-- customer_sessions table
CREATE POLICY "sessions_select_own" ON public.customer_sessions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (chatbot_id IN (SELECT id FROM public.chatbots WHERE owner_id = auth.uid()));

-- subscriptions table (SELECT only for authenticated users)
CREATE POLICY "subscriptions_select_own" ON public.subscriptions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (owner_id = auth.uid());

-- 3. CREATE AUDIT_LOGS TABLE (append-only)
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  action text NOT NULL,
  resource_type text NOT NULL,
  resource_id uuid,
  metadata jsonb DEFAULT '{}',
  ip_address text,
  request_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "audit_logs_select_own" ON public.audit_logs
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (owner_id = auth.uid());

CREATE POLICY "audit_logs_insert_own" ON public.audit_logs
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (owner_id = auth.uid());

CREATE POLICY "audit_logs_no_update" ON public.audit_logs
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (false);

CREATE POLICY "audit_logs_no_delete" ON public.audit_logs
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (false);

-- 4. CREATE SECURITY_EVENTS TABLE (service-role only for writes)
CREATE TABLE IF NOT EXISTS public.security_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type text NOT NULL,
  owner_id uuid,
  ip_address text,
  user_agent text,
  request_id uuid,
  metadata jsonb DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.security_events ENABLE ROW LEVEL SECURITY;

CREATE POLICY "security_events_select_own" ON public.security_events
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (owner_id = auth.uid());

-- 5. CREATE RATE_LIMITS TABLE (service-role only)
CREATE TABLE IF NOT EXISTS public.rate_limits (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  endpoint text NOT NULL,
  request_count integer NOT NULL DEFAULT 1,
  window_start timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(owner_id, endpoint, window_start)
);

ALTER TABLE public.rate_limits ENABLE ROW LEVEL SECURITY;

-- 6. Add indexes for performance
CREATE INDEX IF NOT EXISTS idx_rate_limits_lookup ON public.rate_limits(owner_id, endpoint, window_start);
CREATE INDEX IF NOT EXISTS idx_audit_logs_owner_time ON public.audit_logs(owner_id, created_at);
CREATE INDEX IF NOT EXISTS idx_security_events_owner_time ON public.security_events(owner_id, created_at);



-- ── 20260309041130_7d842a74-25e5-4617-9f08-c39e403b67de.sql ──────────────────────────────────
-- Fix linter warning: RLS enabled with no policies on rate_limits
-- Keep table service-role only by denying authenticated access explicitly

CREATE POLICY "rate_limits_no_select" ON public.rate_limits
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (false);

CREATE POLICY "rate_limits_no_insert" ON public.rate_limits
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (false);

CREATE POLICY "rate_limits_no_update" ON public.rate_limits
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (false);

CREATE POLICY "rate_limits_no_delete" ON public.rate_limits
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (false);



-- ── 20260319000000_admin_dashboard.sql ──────────────────────────────────
-- =====================================================
-- ADMIN DASHBOARD MIGRATION
-- Adds is_admin flag + admin-level RLS policies
-- =====================================================

-- 1. Add is_admin column to owners
ALTER TABLE public.owners ADD COLUMN IF NOT EXISTS is_admin boolean NOT NULL DEFAULT false;

-- Helper function: check if current user is admin (avoids subquery repetition)
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    (SELECT is_admin FROM public.owners WHERE id = auth.uid()),
    false
  );
$$;

-- 2. Admin SELECT policies on every table

-- owners: admin can see all
CREATE POLICY "admin_select_all_owners" ON public.owners
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- owners: admin can update any (for ban/unban)
CREATE POLICY "admin_update_all_owners" ON public.owners
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (public.is_admin());

-- chatbots: admin can see all
CREATE POLICY "admin_select_all_chatbots" ON public.chatbots
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- chatbots: admin can update any (force-deactivate)
CREATE POLICY "admin_update_all_chatbots" ON public.chatbots
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (public.is_admin());

-- subscriptions: admin can see all
CREATE POLICY "admin_select_all_subscriptions" ON public.subscriptions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- customer_sessions: admin can see all
CREATE POLICY "admin_select_all_sessions" ON public.customer_sessions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- audit_logs: admin can see all
CREATE POLICY "admin_select_all_audit_logs" ON public.audit_logs
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- security_events: admin can see all
CREATE POLICY "admin_select_all_security_events" ON public.security_events
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- qa_pairs: admin can see all
CREATE POLICY "admin_select_all_qa_pairs" ON public.qa_pairs
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

-- 3. Indexes for admin queries
CREATE INDEX IF NOT EXISTS idx_owners_is_admin ON public.owners(is_admin) WHERE is_admin = true;
CREATE INDEX IF NOT EXISTS idx_owners_created_at ON public.owners(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_subscriptions_status ON public.subscriptions(status);
CREATE INDEX IF NOT EXISTS idx_subscriptions_created_at ON public.subscriptions(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_customer_sessions_last_activity ON public.customer_sessions(last_activity_at DESC);



-- ── 20260411000001_flow_engine_schema.sql ──────────────────────────────────
-- supabase/migrations/20260411000001_flow_engine_schema.sql
-- Phase 1: Graph engine schema foundation
-- These tables are populated by migrate-to-flows.ts but NOT used by the live engine yet.
-- The running webhook continues against chatbots/qa_pairs until Phase 2.

-- ── flows ────────────────────────────────────────────────────────────────────
CREATE TABLE public.flows (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id      uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  name          text NOT NULL,
  description   text,
  status        text NOT NULL DEFAULT 'draft'
                  CHECK (status IN ('draft', 'published', 'archived')),
  version       integer NOT NULL DEFAULT 1,
  entry_node_id uuid,  -- FK added after flow_nodes is created (circular ref)
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_flows_owner ON public.flows(owner_id);
CREATE INDEX idx_flows_owner_status ON public.flows(owner_id) WHERE status = 'published';

-- ── flow_nodes ────────────────────────────────────────────────────────────────
CREATE TABLE public.flow_nodes (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  flow_id             uuid NOT NULL REFERENCES public.flows(id) ON DELETE CASCADE,
  owner_id            uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  node_type           text NOT NULL
                        CHECK (node_type IN (
                          'start', 'message', 'input', 'condition',
                          'api', 'delay', 'jump', 'subflow', 'handoff', 'end'
                        )),
  label               text,
  config              jsonb NOT NULL DEFAULT '{}',
  position_x          float NOT NULL DEFAULT 0,
  position_y          float NOT NULL DEFAULT 0,
  legacy_qa_pair_id   uuid,  -- migration tracing only, dropped after Phase 2
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_flow_nodes_flow ON public.flow_nodes(flow_id);
CREATE INDEX idx_flow_nodes_owner_flow ON public.flow_nodes(owner_id, flow_id);
CREATE INDEX idx_flow_nodes_type ON public.flow_nodes(flow_id, node_type);

-- Now add the circular FK from flows → flow_nodes (deferred so inserts work in one tx)
ALTER TABLE public.flows
  ADD CONSTRAINT flows_entry_node_id_fkey
  FOREIGN KEY (entry_node_id) REFERENCES public.flow_nodes(id)
  DEFERRABLE INITIALLY DEFERRED;

-- ── flow_edges ────────────────────────────────────────────────────────────────
CREATE TABLE public.flow_edges (
  id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  flow_id               uuid NOT NULL REFERENCES public.flows(id) ON DELETE CASCADE,
  owner_id              uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  source_node_id        uuid NOT NULL REFERENCES public.flow_nodes(id) ON DELETE CASCADE,
  target_node_id        uuid NOT NULL REFERENCES public.flow_nodes(id) ON DELETE CASCADE,
  condition_type        text NOT NULL DEFAULT 'always'
                          CHECK (condition_type IN (
                            'always', 'equals', 'contains', 'starts_with',
                            'regex', 'variable_equals', 'variable_contains'
                          )),
  condition_value       text,
  condition_variable    text,
  condition_expression  text,
  is_fallback           boolean NOT NULL DEFAULT false,
  priority              integer NOT NULL DEFAULT 0,
  label                 text,
  created_at            timestamptz NOT NULL DEFAULT now()
);

-- Enforce determinism: no two non-fallback edges from same source at same priority
CREATE UNIQUE INDEX idx_flow_edges_priority
  ON public.flow_edges(source_node_id, priority)
  WHERE is_fallback = false;

-- Enforce single fallback per source node
CREATE UNIQUE INDEX idx_flow_edges_fallback
  ON public.flow_edges(source_node_id)
  WHERE is_fallback = true;

CREATE INDEX idx_flow_edges_source ON public.flow_edges(source_node_id);
CREATE INDEX idx_flow_edges_owner_flow ON public.flow_edges(owner_id, flow_id);
CREATE INDEX idx_flow_edges_flow ON public.flow_edges(flow_id);

-- ── flow_triggers ─────────────────────────────────────────────────────────────
CREATE TABLE public.flow_triggers (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id        uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  flow_id         uuid NOT NULL REFERENCES public.flows(id) ON DELETE CASCADE,
  target_node_id  uuid REFERENCES public.flow_nodes(id) ON DELETE SET NULL,  -- null = use flow.entry_node_id
  trigger_type    text NOT NULL
                    CHECK (trigger_type IN ('keyword', 'api', 'default', 'restart')),
  trigger_value   text,
  priority        integer NOT NULL DEFAULT 0,
  is_active       boolean NOT NULL DEFAULT true,
  metadata        jsonb DEFAULT '{}',
  created_at      timestamptz NOT NULL DEFAULT now()
);

-- Enforce single default trigger per owner
CREATE UNIQUE INDEX idx_flow_triggers_default
  ON public.flow_triggers(owner_id)
  WHERE trigger_type = 'default' AND is_active = true;

CREATE INDEX idx_flow_triggers_owner ON public.flow_triggers(owner_id, is_active);
CREATE INDEX idx_flow_triggers_lookup ON public.flow_triggers(owner_id, trigger_type, is_active);

-- ── flow_sessions ─────────────────────────────────────────────────────────────
CREATE TABLE public.flow_sessions (
  id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id                uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  flow_id                 uuid NOT NULL REFERENCES public.flows(id) ON DELETE RESTRICT,
  current_node_id         uuid NOT NULL REFERENCES public.flow_nodes(id) ON DELETE RESTRICT,
  phone                   text NOT NULL,
  status                  text NOT NULL DEFAULT 'active'
                            CHECK (status IN ('active', 'completed', 'handoff', 'expired', 'error')),
  context                 jsonb NOT NULL DEFAULT '{}',
  call_stack              jsonb NOT NULL DEFAULT '[]',
  step_count              integer NOT NULL DEFAULT 0,
  max_steps               integer NOT NULL DEFAULT 100,
  last_node_executed_at   timestamptz,
  last_message_at         timestamptz DEFAULT now(),
  created_at              timestamptz NOT NULL DEFAULT now(),
  updated_at              timestamptz NOT NULL DEFAULT now(),
  UNIQUE(owner_id, phone)
);

CREATE INDEX idx_flow_sessions_status ON public.flow_sessions(owner_id, status);

-- ── RLS ───────────────────────────────────────────────────────────────────────
-- Pattern: USING controls reads, WITH CHECK controls writes. Both required.
-- Service role (edge functions) bypasses RLS — engine still enforces owner_id per query.

ALTER TABLE public.flows ENABLE ROW LEVEL SECURITY;
CREATE POLICY "flows_tenant_isolation" ON public.flows
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

ALTER TABLE public.flow_nodes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "flow_nodes_tenant_isolation" ON public.flow_nodes
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

ALTER TABLE public.flow_edges ENABLE ROW LEVEL SECURITY;
CREATE POLICY "flow_edges_tenant_isolation" ON public.flow_edges
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

ALTER TABLE public.flow_triggers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "flow_triggers_tenant_isolation" ON public.flow_triggers
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

ALTER TABLE public.flow_sessions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "flow_sessions_tenant_isolation" ON public.flow_sessions
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

-- Admin read-only access (mirrors pattern from 20260319000000_admin_dashboard.sql)
CREATE POLICY "admin_select_all_flows" ON public.flows
  AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "admin_select_all_flow_nodes" ON public.flow_nodes
  AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "admin_select_all_flow_edges" ON public.flow_edges
  AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "admin_select_all_flow_triggers" ON public.flow_triggers
  AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());
CREATE POLICY "admin_select_all_flow_sessions" ON public.flow_sessions
  AS PERMISSIVE FOR SELECT TO authenticated USING (public.is_admin());

-- updated_at triggers
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END;
$$;

CREATE TRIGGER flows_updated_at BEFORE UPDATE ON public.flows
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER flow_nodes_updated_at BEFORE UPDATE ON public.flow_nodes
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER flow_sessions_updated_at BEFORE UPDATE ON public.flow_sessions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();



-- ── 20260411000003_owners_reception_phone.sql ──────────────────────────────────
-- supabase/migrations/20260411000003_owners_reception_phone.sql
-- Add tenant-scoped reception WhatsApp number.
-- Used by handoff node alerts and displayed in Settings.

ALTER TABLE public.owners ADD COLUMN IF NOT EXISTS reception_phone text;

COMMENT ON COLUMN public.owners.reception_phone IS
  'WhatsApp number for handoff alerts and appointment notifications. One per tenant. Format: 919876543210 (no + or spaces).';



-- ── 20260411000004_drop_deprecated_tables.sql ──────────────────────────────────
-- supabase/migrations/20260411000004_drop_deprecated_tables.sql
-- Phase 2: Drop tables replaced by the flow engine.
-- customer_sessions first (FK to chatbots), then qa_pairs, then chatbots.

DROP TABLE IF EXISTS public.customer_sessions CASCADE;
DROP TABLE IF EXISTS public.qa_pairs CASCADE;
DROP TABLE IF EXISTS public.chatbots CASCADE;



-- ── 20260411000005_lock_session_rpc.sql ──────────────────────────────────
-- supabase/migrations/20260411000005_lock_session_rpc.sql
-- RPC for SELECT FOR UPDATE on flow_sessions (edge functions can't run raw SQL).

CREATE OR REPLACE FUNCTION public.lock_flow_session(
  p_owner_id uuid,
  p_phone    text
)
RETURNS SETOF public.flow_sessions
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  RETURN QUERY
    SELECT *
    FROM public.flow_sessions
    WHERE owner_id = p_owner_id
      AND phone = p_phone
      AND status IN ('active', 'handoff')
    FOR UPDATE SKIP LOCKED;
END;
$$;



-- ── 20260411000006_processed_message_ids.sql ──────────────────────────────────
-- supabase/migrations/20260411000006_processed_message_ids.sql
-- Idempotency table: tracks processed WhatsApp message IDs.

CREATE TABLE IF NOT EXISTS public.processed_message_ids (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  message_id   text NOT NULL,
  owner_id     uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  processed_at timestamptz DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_processed_message_ids_unique
  ON public.processed_message_ids(message_id, owner_id);

CREATE INDEX IF NOT EXISTS idx_processed_message_ids_time
  ON public.processed_message_ids(processed_at);

ALTER TABLE public.processed_message_ids ENABLE ROW LEVEL SECURITY;



-- ── 20260412000000_flow_template_catalog.sql ──────────────────────────────────
-- Phase 3: server-owned, versioned flow template catalog + atomic instantiation.

ALTER TABLE public.flows
  ADD COLUMN IF NOT EXISTS created_from_template_id text,
  ADD COLUMN IF NOT EXISTS created_from_template_version integer,
  ADD COLUMN IF NOT EXISTS template_applied_at timestamptz,
  ADD COLUMN IF NOT EXISTS template_request_id uuid;

ALTER TABLE public.flow_triggers
  ADD COLUMN IF NOT EXISTS normalized_trigger_value text GENERATED ALWAYS AS (
    NULLIF(lower(trim(regexp_replace(coalesce(trigger_value, ''), '\s+', ' ', 'g'))), '')
  ) STORED;

CREATE UNIQUE INDEX IF NOT EXISTS idx_flow_triggers_owner_type_normalized_active
  ON public.flow_triggers(owner_id, trigger_type, normalized_trigger_value)
  WHERE is_active = true
    AND trigger_type IN ('keyword', 'restart', 'api')
    AND normalized_trigger_value IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.flow_template_catalog (
  id          text NOT NULL,
  version     integer NOT NULL,
  name        text NOT NULL,
  description text,
  industries  text[] NOT NULL DEFAULT '{}',
  tags        text[] NOT NULL DEFAULT '{}',
  status      text NOT NULL DEFAULT 'active'
                CHECK (status IN ('active', 'draft', 'deprecated')),
  template    jsonb NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (id, version)
);

ALTER TABLE public.flow_template_catalog ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "flow_template_catalog_read_active" ON public.flow_template_catalog;
CREATE POLICY "flow_template_catalog_read_active" ON public.flow_template_catalog
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (status = 'active');

CREATE TABLE IF NOT EXISTS public.flow_template_applications (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id         uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  request_id       uuid NOT NULL,
  template_id      text NOT NULL,
  template_version integer NOT NULL,
  flow_id          uuid REFERENCES public.flows(id) ON DELETE SET NULL,
  status           text NOT NULL DEFAULT 'started'
                    CHECK (status IN ('started', 'succeeded', 'failed')),
  response         jsonb,
  created_at       timestamptz NOT NULL DEFAULT now(),
  completed_at     timestamptz,
  UNIQUE(owner_id, request_id)
);

CREATE INDEX IF NOT EXISTS idx_flow_template_applications_owner
  ON public.flow_template_applications(owner_id, created_at DESC);

ALTER TABLE public.flow_template_applications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "flow_template_applications_owner_read" ON public.flow_template_applications;
CREATE POLICY "flow_template_applications_owner_read" ON public.flow_template_applications
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (owner_id = (SELECT auth.uid()));

CREATE OR REPLACE FUNCTION public.prevent_flow_template_provenance_update()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF OLD.created_from_template_id IS DISTINCT FROM NEW.created_from_template_id
    OR OLD.created_from_template_version IS DISTINCT FROM NEW.created_from_template_version
    OR OLD.template_applied_at IS DISTINCT FROM NEW.template_applied_at
    OR OLD.template_request_id IS DISTINCT FROM NEW.template_request_id
  THEN
    RAISE EXCEPTION 'flow template provenance is immutable';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS flows_template_provenance_immutable ON public.flows;
CREATE TRIGGER flows_template_provenance_immutable
  BEFORE UPDATE ON public.flows
  FOR EACH ROW
  WHEN (OLD.created_from_template_id IS NOT NULL)
  EXECUTE FUNCTION public.prevent_flow_template_provenance_update();

CREATE OR REPLACE FUNCTION public.flow_template_normalize_trigger(value text)
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT NULLIF(lower(trim(regexp_replace(coalesce(value, ''), '\s+', ' ', 'g'))), '');
$$;

CREATE OR REPLACE FUNCTION public.build_stock_flow_template(
  p_id text,
  p_name text,
  p_emoji text,
  p_industries text[],
  p_tags text[],
  p_description text,
  p_trigger text,
  p_menu text,
  p_primary_label text,
  p_primary_text text,
  p_secondary_label text,
  p_secondary_text text,
  p_support text,
  p_farewell text,
  p_featured boolean DEFAULT false,
  p_sensitive boolean DEFAULT false,
  p_marketing boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT jsonb_build_object(
    'id', p_id,
    'version', 1,
    'name', p_name,
    'description', p_description,
    'industries', to_jsonb(p_industries),
    'tags', to_jsonb(p_tags),
    'emoji', p_emoji,
    'status', 'active',
    'featured', p_featured,
    'contentPolicy', jsonb_build_object(
      'requiresHumanReviewForSensitiveTopics', p_sensitive,
      'outboundApprovalRequiredCategories', jsonb_build_array('marketing'),
      'prohibitedClaims', CASE WHEN p_sensitive THEN jsonb_build_array('medical diagnosis', 'financial advice', 'guaranteed availability') ELSE '[]'::jsonb END
    ),
    'triggers', jsonb_build_array(
      jsonb_build_object('id', 'trigger_keyword', 'type', 'keyword', 'value', p_trigger, 'matchMode', 'normalized_exact', 'priority', 10),
      jsonb_build_object('id', 'trigger_restart', 'type', 'restart', 'value', 'menu', 'matchMode', 'normalized_exact', 'priority', 0)
    ),
    'nodes', jsonb_build_array(
      jsonb_build_object('id', 'start', 'type', 'start', 'label', 'Start', 'position', jsonb_build_object('x', 0, 'y', 160), 'data', jsonb_build_object('greeting_message', 'Started from ' || p_name)),
      jsonb_build_object(
        'id', 'menu',
        'type', 'message',
        'label', 'Main Menu',
        'position', jsonb_build_object('x', 260, 'y', 160),
        'data', jsonb_build_object(
          'text', p_menu,
          'buttons', jsonb_build_array(
            jsonb_build_object('id', 'btn_primary', 'title', p_primary_label),
            jsonb_build_object('id', 'btn_secondary', 'title', p_secondary_label),
            jsonb_build_object('id', 'btn_support', 'title', 'Talk to Team')
          )
        ),
        'messageMeta', jsonb_build_object('category', 'support', 'outboundApprovalRequired', false, 'editable', true)
      ),
      jsonb_build_object('id', 'primary', 'type', 'message', 'label', p_primary_label, 'position', jsonb_build_object('x', 560, 'y', 40), 'data', jsonb_build_object('text', p_primary_text), 'messageMeta', jsonb_build_object('category', CASE WHEN p_marketing THEN 'marketing' ELSE 'utility' END, 'outboundApprovalRequired', p_marketing, 'editable', true)),
      jsonb_build_object('id', 'secondary', 'type', 'message', 'label', p_secondary_label, 'position', jsonb_build_object('x', 560, 'y', 220), 'data', jsonb_build_object('text', p_secondary_text), 'messageMeta', jsonb_build_object('category', 'utility', 'outboundApprovalRequired', false, 'editable', true)),
      jsonb_build_object('id', 'handoff', 'type', 'handoff', 'label', 'Talk to Team', 'position', jsonb_build_object('x', 860, 'y', 140), 'data', jsonb_build_object('department', 'support', 'message', p_support, 'allow_resume', false, 'resume_node_id', null, 'queue_strategy', 'round_robin', 'handoff_timeout_hours', 24), 'messageMeta', jsonb_build_object('category', 'support', 'outboundApprovalRequired', false, 'editable', true)),
      jsonb_build_object('id', 'end', 'type', 'end', 'label', 'End', 'position', jsonb_build_object('x', 1120, 'y', 140), 'data', jsonb_build_object('farewell_message', p_farewell), 'messageMeta', jsonb_build_object('category', 'support', 'outboundApprovalRequired', false, 'editable', true))
    ),
    'edges', jsonb_build_array(
      jsonb_build_object('id', 'edge_start_menu', 'source', 'start', 'target', 'menu', 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', null, 'isFallback', false, 'priority', 0)),
      jsonb_build_object('id', 'edge_menu_primary', 'source', 'menu', 'target', 'primary', 'condition', jsonb_build_object('type', 'contains', 'value', lower(p_primary_label), 'variable', null, 'label', p_primary_label, 'isFallback', false, 'priority', 0)),
      jsonb_build_object('id', 'edge_menu_secondary', 'source', 'menu', 'target', 'secondary', 'condition', jsonb_build_object('type', 'contains', 'value', lower(p_secondary_label), 'variable', null, 'label', p_secondary_label, 'isFallback', false, 'priority', 1)),
      jsonb_build_object('id', 'edge_menu_handoff', 'source', 'menu', 'target', 'handoff', 'condition', jsonb_build_object('type', 'contains', 'value', 'talk to team', 'variable', null, 'label', 'Talk to Team', 'isFallback', false, 'priority', 2)),
      jsonb_build_object('id', 'edge_menu_fallback', 'source', 'menu', 'target', 'handoff', 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', 'Fallback', 'isFallback', true, 'priority', 99)),
      jsonb_build_object('id', 'edge_primary_end', 'source', 'primary', 'target', 'end', 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', null, 'isFallback', false, 'priority', 0)),
      jsonb_build_object('id', 'edge_secondary_end', 'source', 'secondary', 'target', 'end', 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', null, 'isFallback', false, 'priority', 0))
    )
  );
$$;

WITH seeds AS (
  SELECT * FROM (VALUES
    ('clinic_doctor_appointment','Clinic / Doctor Appointment','🏥',ARRAY['Healthcare'],ARRAY['appointments','clinic','handoff'],'Capture appointment interest and route urgent cases safely.','book appointment','Welcome to the clinic. Choose an option below. For emergencies, call local emergency services immediately.','Appointment Request','Share patient name, preferred date, preferred time, and health concern. Reception will confirm availability before the appointment is final.','Timings and Location','Clinic hours: Mon-Sat 9 AM-1 PM and 5 PM-8 PM. Add your address and map link here.','Connecting you to reception. For urgent medical emergencies, call emergency services immediately.','Thank you. Our team will respond shortly.',true,true,false),
    ('restaurant_cafe','Restaurant / Cafe','🍽️',ARRAY['Food and Beverage'],ARRAY['menu','reservation','takeaway'],'Show menu highlights and collect reservation enquiries.','menu','Welcome. Choose an option below.','Menu Highlights','Add your top dishes here. Prices and availability should be confirmed by staff.','Reservations','Share date, time, guest count, and special request. Staff will confirm table availability.','Connecting you to our restaurant team.','Thanks for contacting us. We hope to serve you soon.',true,false,false),
    ('ecommerce_store','Ecommerce Store','🛍️',ARRAY['Retail','Ecommerce'],ARRAY['orders','returns','support'],'Browse products, track orders, and route returns.','shop','Welcome to our store. Choose an option below.','Browse Products','Add your catalog link here. Promotional outbound copy may require WhatsApp approval.','Track or Return','Share order ID and registered phone/email. Support will check status or return eligibility.','Connecting you to customer support.','Thanks for shopping with us.',true,false,true),
    ('salon_spa','Salon / Spa','💇',ARRAY['Beauty and Wellness'],ARRAY['appointment','services','pricing'],'List services and collect appointment requests.','salon appointment','Welcome. Choose an option below.','Services','Add hair, skin, spa, and nail services here. Prices are indicative.','Book Visit','Share your name, service, preferred date, and preferred time. Staff will confirm the slot.','Connecting you to our salon team.','Thank you. We look forward to seeing you.',false,false,false),
    ('real_estate_leads','Real Estate','🏠',ARRAY['Real Estate'],ARRAY['lead capture','site visit','agent'],'Qualify buyers and route site visit requests.','property','Welcome. Choose an option below.','Buy or Rent','Share city, property type, budget, and timeline. Listings and prices are subject to verification.','Site Visit','Share preferred date/time and property interest. An agent will confirm availability.','Connecting you to a property advisor.','Thank you. An advisor will follow up shortly.',false,false,false),
    ('education_coaching','Education / Coaching','🎓',ARRAY['Education'],ARRAY['courses','demo class','counsellor'],'Capture course enquiries and demo class requests.','course','Welcome. Choose an option below.','Courses and Fees','Add course list, duration, fees, and batch options. Availability is confirmed by admissions.','Demo Class','Share student name, course interest, preferred date, and phone number.','Connecting you to an admissions counsellor.','Thank you. Our counsellor will contact you soon.',false,false,false),
    ('gym_fitness_studio','Gym / Fitness Studio','🏋️',ARRAY['Fitness'],ARRAY['trial','membership','trainer'],'Promote trial sessions and membership plans.','fitness','Welcome. Choose an option below.','Membership Plans','Add plan details here. Promotional outbound messages may require WhatsApp approval.','Trial Session','Share your name, goal, and preferred time. Our team will confirm the slot.','Connecting you to the fitness desk.','Thanks. See you soon.',false,false,true),
    ('hotel_homestay','Hotel / Homestay','🏨',ARRAY['Hospitality'],ARRAY['rooms','booking','amenities'],'Capture room enquiries without implying confirmed booking.','room booking','Welcome. Choose an option below.','Rooms and Amenities','Add room types, amenities, check-in/out times, and policies. Rates and availability must be confirmed.','Check Availability','Share check-in date, check-out date, guest count, and room preference. Reservations will confirm.','Connecting you to reservations.','Thank you. Reservations will respond shortly.',false,false,false),
    ('travel_agency','Travel Agency','✈️',ARRAY['Travel'],ARRAY['packages','budget','callback'],'Collect destination, dates, and budget before advisor callback.','travel package','Welcome. Choose an option below.','Package Enquiry','Share destination, dates, travelers, and budget. Package prices and availability are confirmed by an advisor.','Visa or Flights','Share destination country, travel date, and passenger count. An advisor will guide you.','Connecting you to a travel advisor.','Thank you. We will get back with suitable options.',false,false,false),
    ('insurance_finance','Insurance / Finance','🛡️',ARRAY['Finance','Insurance'],ARRAY['policy','claim','advisor'],'Route policy and claim queries without giving advice.','policy help','Welcome. Choose an option below. This chat does not provide financial advice.','Policy or Renewal','Share policy type, renewal date, and contact number. An advisor will explain options; this is not financial advice.','Claim Support','Share policy number, claim type, and preferred callback time. Eligibility is subject to insurer review.','Connecting you to a licensed advisor or support team.','Thank you. Our team will contact you shortly.',false,true,false),
    ('automotive_service','Automotive Service','🚗',ARRAY['Automotive'],ARRAY['service booking','repair','pickup'],'Collect vehicle service details and repair requests.','car service','Welcome. Choose an option below.','Book Service','Share vehicle model, registration number, preferred date, and service type. Staff will confirm the slot.','Repair Estimate','Share issue details and photos if available. Estimates are indicative until inspection.','Connecting you to a service advisor.','Thank you. We will follow up soon.',false,false,false),
    ('general_business','General Business','🏢',ARRAY['General'],ARRAY['services','pricing','support'],'Flexible starter flow for service businesses.','hi','Welcome. Choose an option below.','Services','Add your core services here and update this copy for your business.','Pricing or Enquiry','Share what you need, timeline, and contact details. Our team will respond with next steps.','Connecting you to our team.','Thank you for contacting us.',false,false,false)
  ) AS s(id,name,emoji,industries,tags,description,trigger_value,menu,primary_label,primary_text,secondary_label,secondary_text,support,farewell,featured,sensitive,marketing)
)
INSERT INTO public.flow_template_catalog (id, version, name, description, industries, tags, status, template)
SELECT
  id,
  1,
  name,
  description,
  industries,
  tags,
  'active',
  public.build_stock_flow_template(id, name, emoji, industries, tags, description, trigger_value, menu, primary_label, primary_text, secondary_label, secondary_text, support, farewell, featured, sensitive, marketing)
FROM seeds
ON CONFLICT (id, version) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  industries = EXCLUDED.industries,
  tags = EXCLUDED.tags,
  status = EXCLUDED.status,
  template = EXCLUDED.template,
  updated_at = now();

CREATE OR REPLACE FUNCTION public.instantiate_flow_template(
  p_template_id text,
  p_template_version integer,
  p_request_id uuid,
  p_flow_name text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_owner_id uuid := auth.uid();
  v_template jsonb;
  v_existing public.flow_template_applications%ROWTYPE;
  v_flow public.flows%ROWTYPE;
  v_node jsonb;
  v_edge jsonb;
  v_trigger jsonb;
  v_node_id uuid;
  v_start_node_id uuid;
  v_response jsonb;
  v_normalized text;
BEGIN
  IF v_owner_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'PERMISSION_DENIED', 'message', 'Authentication required.');
  END IF;

  SELECT * INTO v_existing
  FROM public.flow_template_applications
  WHERE owner_id = v_owner_id AND request_id = p_request_id;

  IF FOUND THEN
    IF v_existing.status = 'succeeded' AND v_existing.response IS NOT NULL THEN
      RETURN v_existing.response || jsonb_build_object('replayed', true);
    END IF;
    RETURN jsonb_build_object('ok', false, 'code', 'IDEMPOTENCY_CONFLICT', 'message', 'Template application is already in progress.');
  END IF;

  SELECT template INTO v_template
  FROM public.flow_template_catalog
  WHERE id = p_template_id AND version = p_template_version AND status = 'active';

  IF v_template IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'code', 'TEMPLATE_NOT_FOUND', 'message', 'Template not found.');
  END IF;

  IF jsonb_array_length(v_template->'nodes') < 2
    OR (SELECT count(*) FROM jsonb_array_elements(v_template->'nodes') n WHERE n->>'type' = 'start') <> 1
  THEN
    RETURN jsonb_build_object('ok', false, 'code', 'TEMPLATE_INVALID', 'message', 'Template must contain exactly one start node.');
  END IF;

  FOR v_trigger IN SELECT * FROM jsonb_array_elements(v_template->'triggers') LOOP
    v_normalized := public.flow_template_normalize_trigger(v_trigger->>'value');
    IF v_trigger->>'type' <> 'default' AND v_normalized IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'code', 'TEMPLATE_INVALID', 'message', 'Template trigger cannot be empty.');
    END IF;
    IF v_normalized IN ('stop', 'unsubscribe') THEN
      RETURN jsonb_build_object('ok', false, 'code', 'TEMPLATE_INVALID', 'message', 'Template uses a reserved trigger keyword.');
    END IF;
  END LOOP;

  BEGIN
    INSERT INTO public.flow_template_applications (owner_id, request_id, template_id, template_version, status)
    VALUES (v_owner_id, p_request_id, p_template_id, p_template_version, 'started');

    DROP TABLE IF EXISTS pg_temp.template_node_map;
    CREATE TEMP TABLE template_node_map (
      template_node_id text PRIMARY KEY,
      persisted_node_id uuid NOT NULL
    ) ON COMMIT DROP;

    INSERT INTO public.flows (
      owner_id,
      name,
      description,
      status,
      version,
      created_from_template_id,
      created_from_template_version,
      template_applied_at,
      template_request_id
    )
    VALUES (
      v_owner_id,
      COALESCE(NULLIF(trim(p_flow_name), ''), v_template->>'name'),
      v_template->>'description',
      'draft',
      1,
      p_template_id,
      p_template_version,
      now(),
      p_request_id
    )
    RETURNING * INTO v_flow;

    FOR v_node IN SELECT * FROM jsonb_array_elements(v_template->'nodes') LOOP
      v_node_id := gen_random_uuid();
      INSERT INTO template_node_map VALUES (v_node->>'id', v_node_id);

      INSERT INTO public.flow_nodes (
        id,
        flow_id,
        owner_id,
        node_type,
        label,
        config,
        position_x,
        position_y
      )
      VALUES (
        v_node_id,
        v_flow.id,
        v_owner_id,
        v_node->>'type',
        v_node->>'label',
        COALESCE(v_node->'data', '{}'::jsonb),
        COALESCE(((v_node->'position'->>'x')::float), 0),
        COALESCE(((v_node->'position'->>'y')::float), 0)
      );

      IF v_node->>'type' = 'start' THEN
        v_start_node_id := v_node_id;
      END IF;
    END LOOP;

    UPDATE public.flows SET entry_node_id = v_start_node_id WHERE id = v_flow.id RETURNING * INTO v_flow;

    FOR v_edge IN SELECT * FROM jsonb_array_elements(v_template->'edges') LOOP
      IF NOT EXISTS (SELECT 1 FROM template_node_map WHERE template_node_id = v_edge->>'source')
        OR NOT EXISTS (SELECT 1 FROM template_node_map WHERE template_node_id = v_edge->>'target')
      THEN
        RAISE EXCEPTION 'template edge references missing node';
      END IF;

      INSERT INTO public.flow_edges (
        flow_id,
        owner_id,
        source_node_id,
        target_node_id,
        condition_type,
        condition_value,
        condition_variable,
        condition_expression,
        is_fallback,
        priority,
        label
      )
      SELECT
        v_flow.id,
        v_owner_id,
        source_map.persisted_node_id,
        target_map.persisted_node_id,
        v_edge->'condition'->>'type',
        v_edge->'condition'->>'value',
        v_edge->'condition'->>'variable',
        NULL,
        COALESCE((v_edge->'condition'->>'isFallback')::boolean, false),
        COALESCE((v_edge->'condition'->>'priority')::integer, 0),
        v_edge->'condition'->>'label'
      FROM template_node_map source_map
      CROSS JOIN template_node_map target_map
      WHERE source_map.template_node_id = v_edge->>'source'
        AND target_map.template_node_id = v_edge->>'target';
    END LOOP;

    FOR v_trigger IN SELECT * FROM jsonb_array_elements(v_template->'triggers') LOOP
      INSERT INTO public.flow_triggers (
        owner_id,
        flow_id,
        target_node_id,
        trigger_type,
        trigger_value,
        priority,
        is_active,
        metadata
      )
      VALUES (
        v_owner_id,
        v_flow.id,
        NULL,
        v_trigger->>'type',
        v_trigger->>'value',
        COALESCE((v_trigger->>'priority')::integer, 0),
        false,
        jsonb_build_object(
          'created_from_template_id', p_template_id,
          'created_from_template_version', p_template_version,
          'matchMode', v_trigger->>'matchMode'
        )
      );
    END LOOP;

    SELECT jsonb_build_object(
      'ok', true,
      'flow', to_jsonb(v_flow),
      'nodes', COALESCE((SELECT jsonb_agg(to_jsonb(n) ORDER BY n.created_at) FROM public.flow_nodes n WHERE n.flow_id = v_flow.id), '[]'::jsonb),
      'edges', COALESCE((SELECT jsonb_agg(to_jsonb(e) ORDER BY e.priority, e.created_at) FROM public.flow_edges e WHERE e.flow_id = v_flow.id), '[]'::jsonb),
      'triggers', COALESCE((SELECT jsonb_agg(to_jsonb(t) ORDER BY t.priority, t.created_at) FROM public.flow_triggers t WHERE t.flow_id = v_flow.id), '[]'::jsonb)
    ) INTO v_response;

    INSERT INTO public.audit_logs (owner_id, action, resource_type, resource_id, metadata)
    VALUES (
      v_owner_id,
      'flow_template_apply_succeeded',
      'flow',
      v_flow.id,
      jsonb_build_object('template_id', p_template_id, 'template_version', p_template_version, 'request_id', p_request_id)
    );

    UPDATE public.flow_template_applications
    SET status = 'succeeded', flow_id = v_flow.id, response = v_response, completed_at = now()
    WHERE owner_id = v_owner_id AND request_id = p_request_id;

    RETURN v_response;
  EXCEPTION
    WHEN unique_violation THEN
      RETURN jsonb_build_object('ok', false, 'code', 'TRIGGER_CONFLICT', 'message', 'A trigger conflict prevented template creation.');
    WHEN OTHERS THEN
      RETURN jsonb_build_object('ok', false, 'code', 'DB_WRITE_FAILED', 'message', SQLERRM);
  END;
END;
$$;



-- ── 20260412001000_chatbot_media_storage.sql ──────────────────────────────────
-- Phase 3: shared public media bucket with tenant-scoped writes.
-- Security model: writes are tenant-scoped; reads are public-by-URL.
--
-- Deployment note:
-- Supabase-hosted SQL editor may fail on the storage.objects policy statements
-- with: ERROR 42501: must be owner of relation objects.
-- Do not change ownership of Supabase-managed storage tables to work around it.
-- If this role error occurs, keep this file as the CLI/admin migration source of
-- truth and apply the bucket + object policies through Supabase Dashboard
-- Storage policy UI using docs/superpowers/plans/2026-04-12-supabase-storage-manual-deployment.md.

INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES (
  'chatbot-media',
  'chatbot-media',
  true,
  52428800,
  ARRAY[
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'video/mp4',
    'video/3gpp',
    'application/pdf'
  ]
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "chatbot_media_owner_insert" ON storage.objects;
DROP POLICY IF EXISTS "chatbot_media_owner_update" ON storage.objects;
DROP POLICY IF EXISTS "chatbot_media_owner_delete" ON storage.objects;
DROP POLICY IF EXISTS "chatbot_media_admin_brand_logo_insert" ON storage.objects;
DROP POLICY IF EXISTS "chatbot_media_admin_brand_logo_update" ON storage.objects;
DROP POLICY IF EXISTS "chatbot_media_admin_brand_logo_delete" ON storage.objects;

-- Owner flow media path:
-- {owner_id}/flows/{flow_id}/nodes/{node_id}/{random_id}.{ext}
-- The first path segment must exactly match auth.uid(); no loose prefix checks.
CREATE POLICY "chatbot_media_owner_insert" ON storage.objects
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
    AND (storage.foldername(name))[2] = 'flows'
    AND (storage.foldername(name))[3] IS NOT NULL
    AND (storage.foldername(name))[4] = 'nodes'
    AND (storage.foldername(name))[5] IS NOT NULL
    AND storage.filename(name) ~ '^[A-Za-z0-9-]{8,}\.(jpg|jpeg|png|webp|gif|mp4|3gp|3gpp|pdf)$'
  );

CREATE POLICY "chatbot_media_owner_update" ON storage.objects
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
    AND (storage.foldername(name))[2] = 'flows'
    AND (storage.foldername(name))[3] IS NOT NULL
    AND (storage.foldername(name))[4] = 'nodes'
    AND (storage.foldername(name))[5] IS NOT NULL
  )
  WITH CHECK (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
    AND (storage.foldername(name))[2] = 'flows'
    AND (storage.foldername(name))[3] IS NOT NULL
    AND (storage.foldername(name))[4] = 'nodes'
    AND (storage.foldername(name))[5] IS NOT NULL
    AND storage.filename(name) ~ '^[A-Za-z0-9-]{8,}\.(jpg|jpeg|png|webp|gif|mp4|3gp|3gpp|pdf)$'
  );

CREATE POLICY "chatbot_media_owner_delete" ON storage.objects
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
    AND (storage.foldername(name))[2] = 'flows'
    AND (storage.foldername(name))[3] IS NOT NULL
    AND (storage.foldername(name))[4] = 'nodes'
    AND (storage.foldername(name))[5] IS NOT NULL
  );

-- Admin brand logos stay under a separate prefix and separate policies.
CREATE POLICY "chatbot_media_admin_brand_logo_insert" ON storage.objects
  AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = 'brand-logos'
    AND public.is_admin()
  );

CREATE POLICY "chatbot_media_admin_brand_logo_update" ON storage.objects
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = 'brand-logos'
    AND public.is_admin()
  )
  WITH CHECK (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = 'brand-logos'
    AND public.is_admin()
  );

CREATE POLICY "chatbot_media_admin_brand_logo_delete" ON storage.objects
  AS PERMISSIVE FOR DELETE TO authenticated
  USING (
    bucket_id = 'chatbot-media'
    AND (storage.foldername(name))[1] = 'brand-logos'
    AND public.is_admin()
  );



-- ── 20260413000000_owner_phone_number_id.sql ──────────────────────────────────
ALTER TABLE public.owners
  ADD COLUMN IF NOT EXISTS whatsapp_phone_number_id text;



-- ── 20260413000001_inbox_conversation_logs.sql ──────────────────────────────────
-- Conversation log for inbox — owner-scoped, replaces dropped chatbot-scoped tables
CREATE TABLE IF NOT EXISTS public.conversation_logs (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id   uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  phone      text NOT NULL,
  direction  text NOT NULL CHECK (direction IN ('inbound', 'outbound')),
  content    text NOT NULL,
  msg_type   text NOT NULL DEFAULT 'bot', -- 'bot' | 'agent' | 'system'
  session_id uuid REFERENCES public.flow_sessions(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_convo_logs_owner_phone ON public.conversation_logs(owner_id, phone, created_at DESC);
ALTER TABLE public.conversation_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "owner_convo_logs" ON public.conversation_logs
  FOR ALL TO authenticated USING (owner_id = auth.uid());



-- ── 20260414000000_flow_template_input_capture.sql ──────────────────────────────────
-- Phase 3 template behavior fix:
-- Options that ask users to "share" details must be input nodes that pause
-- for a reply and then route to handoff, not message nodes that immediately end.

CREATE OR REPLACE FUNCTION public.build_stock_flow_template_v2(
  p_id text,
  p_name text,
  p_emoji text,
  p_industries text[],
  p_tags text[],
  p_description text,
  p_trigger text,
  p_menu text,
  p_primary_label text,
  p_primary_text text,
  p_primary_collect boolean,
  p_secondary_label text,
  p_secondary_text text,
  p_secondary_collect boolean,
  p_support text,
  p_farewell text,
  p_featured boolean DEFAULT false,
  p_sensitive boolean DEFAULT false,
  p_marketing boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT jsonb_build_object(
    'id', p_id,
    'version', 1,
    'name', p_name,
    'description', p_description,
    'industries', to_jsonb(p_industries),
    'tags', to_jsonb(p_tags),
    'emoji', p_emoji,
    'status', 'active',
    'featured', p_featured,
    'contentPolicy', jsonb_build_object(
      'requiresHumanReviewForSensitiveTopics', p_sensitive,
      'outboundApprovalRequiredCategories', jsonb_build_array('marketing'),
      'prohibitedClaims', CASE WHEN p_sensitive THEN jsonb_build_array('medical diagnosis', 'financial advice', 'guaranteed availability') ELSE '[]'::jsonb END
    ),
    'triggers', jsonb_build_array(
      jsonb_build_object('id', 'trigger_keyword', 'type', 'keyword', 'value', p_trigger, 'matchMode', 'normalized_exact', 'priority', 10),
      jsonb_build_object('id', 'trigger_restart', 'type', 'restart', 'value', 'menu', 'matchMode', 'normalized_exact', 'priority', 0)
    ),
    'nodes', jsonb_build_array(
      jsonb_build_object('id', 'start', 'type', 'start', 'label', 'Start', 'position', jsonb_build_object('x', 0, 'y', 160), 'data', jsonb_build_object('greeting_message', 'Started from ' || p_name)),
      jsonb_build_object(
        'id', 'menu',
        'type', 'message',
        'label', 'Main Menu',
        'position', jsonb_build_object('x', 260, 'y', 160),
        'data', jsonb_build_object(
          'text', p_menu,
          'buttons', jsonb_build_array(
            jsonb_build_object('id', 'btn_primary', 'title', p_primary_label),
            jsonb_build_object('id', 'btn_secondary', 'title', p_secondary_label),
            jsonb_build_object('id', 'btn_support', 'title', 'Talk to Team')
          )
        ),
        'messageMeta', jsonb_build_object('category', 'support', 'outboundApprovalRequired', false, 'editable', true)
      ),
      CASE WHEN p_primary_collect THEN
        jsonb_build_object(
          'id', 'primary',
          'type', 'input',
          'label', p_primary_label,
          'position', jsonb_build_object('x', 560, 'y', 40),
          'data', jsonb_build_object('prompt', p_primary_text, 'store_as', 'primary_response', 'timeout_secs', 300),
          'messageMeta', jsonb_build_object('category', CASE WHEN p_marketing THEN 'marketing' ELSE 'utility' END, 'outboundApprovalRequired', p_marketing, 'editable', true, 'variablesCreated', jsonb_build_array('primary_response'))
        )
      ELSE
        jsonb_build_object(
          'id', 'primary',
          'type', 'message',
          'label', p_primary_label,
          'position', jsonb_build_object('x', 560, 'y', 40),
          'data', jsonb_build_object('text', p_primary_text),
          'messageMeta', jsonb_build_object('category', CASE WHEN p_marketing THEN 'marketing' ELSE 'utility' END, 'outboundApprovalRequired', p_marketing, 'editable', true)
        )
      END,
      CASE WHEN p_secondary_collect THEN
        jsonb_build_object(
          'id', 'secondary',
          'type', 'input',
          'label', p_secondary_label,
          'position', jsonb_build_object('x', 560, 'y', 220),
          'data', jsonb_build_object('prompt', p_secondary_text, 'store_as', 'secondary_response', 'timeout_secs', 300),
          'messageMeta', jsonb_build_object('category', 'utility', 'outboundApprovalRequired', false, 'editable', true, 'variablesCreated', jsonb_build_array('secondary_response'))
        )
      ELSE
        jsonb_build_object(
          'id', 'secondary',
          'type', 'message',
          'label', p_secondary_label,
          'position', jsonb_build_object('x', 560, 'y', 220),
          'data', jsonb_build_object('text', p_secondary_text),
          'messageMeta', jsonb_build_object('category', 'utility', 'outboundApprovalRequired', false, 'editable', true)
        )
      END,
      jsonb_build_object('id', 'handoff', 'type', 'handoff', 'label', 'Talk to Team', 'position', jsonb_build_object('x', 860, 'y', 140), 'data', jsonb_build_object('department', 'support', 'message', p_support, 'allow_resume', false, 'resume_node_id', null, 'queue_strategy', 'round_robin', 'handoff_timeout_hours', 24), 'messageMeta', jsonb_build_object('category', 'support', 'outboundApprovalRequired', false, 'editable', true))
    ) || CASE WHEN NOT p_primary_collect OR NOT p_secondary_collect THEN
      jsonb_build_array(jsonb_build_object('id', 'end', 'type', 'end', 'label', 'End', 'position', jsonb_build_object('x', 1120, 'y', 140), 'data', jsonb_build_object('farewell_message', p_farewell), 'messageMeta', jsonb_build_object('category', 'support', 'outboundApprovalRequired', false, 'editable', true)))
    ELSE '[]'::jsonb END,
    'edges', jsonb_build_array(
      jsonb_build_object('id', 'edge_start_menu', 'source', 'start', 'target', 'menu', 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', null, 'isFallback', false, 'priority', 0)),
      jsonb_build_object('id', 'edge_menu_primary', 'source', 'menu', 'target', 'primary', 'condition', jsonb_build_object('type', 'regex', 'value', '^(1|' || lower(p_primary_label) || ')$', 'variable', null, 'label', p_primary_label, 'isFallback', false, 'priority', 0)),
      jsonb_build_object('id', 'edge_menu_secondary', 'source', 'menu', 'target', 'secondary', 'condition', jsonb_build_object('type', 'regex', 'value', '^(2|' || lower(p_secondary_label) || ')$', 'variable', null, 'label', p_secondary_label, 'isFallback', false, 'priority', 1)),
      jsonb_build_object('id', 'edge_menu_handoff', 'source', 'menu', 'target', 'handoff', 'condition', jsonb_build_object('type', 'regex', 'value', '^(support|talk to team)$', 'variable', null, 'label', 'Talk to Team', 'isFallback', false, 'priority', 2)),
      jsonb_build_object('id', 'edge_menu_fallback', 'source', 'menu', 'target', 'handoff', 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', 'Fallback', 'isFallback', true, 'priority', 99)),
      jsonb_build_object('id', 'edge_primary_after', 'source', 'primary', 'target', CASE WHEN p_primary_collect THEN 'handoff' ELSE 'end' END, 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', null, 'isFallback', false, 'priority', 0)),
      jsonb_build_object('id', 'edge_secondary_after', 'source', 'secondary', 'target', CASE WHEN p_secondary_collect THEN 'handoff' ELSE 'end' END, 'condition', jsonb_build_object('type', 'always', 'value', null, 'variable', null, 'label', null, 'isFallback', false, 'priority', 0))
    )
  );
$$;

WITH seeds AS (
  SELECT * FROM (VALUES
    ('clinic_doctor_appointment','Clinic / Doctor Appointment','🏥',ARRAY['Healthcare'],ARRAY['appointments','clinic','handoff'],'Capture appointment interest and route urgent cases safely.','book appointment','Welcome to the clinic. Choose an option below. For emergencies, call local emergency services immediately.','Appointment Request','Share patient name, preferred date, preferred time, and health concern. Reception will confirm availability before the appointment is final.',true,'Timings and Location','Clinic hours: Mon-Sat 9 AM-1 PM and 5 PM-8 PM. Add your address and map link here.',false,'Connecting you to reception. For urgent medical emergencies, call emergency services immediately.','Thank you. Our team will respond shortly.',true,true,false),
    ('restaurant_cafe','Restaurant / Cafe','🍽️',ARRAY['Food and Beverage'],ARRAY['menu','reservation','takeaway'],'Show menu highlights and collect reservation enquiries.','menu','Welcome. Choose an option below.','Menu Highlights','Add your top dishes here. Prices and availability should be confirmed by staff.',false,'Reservations','Share date, time, guest count, and special request. Staff will confirm table availability.',true,'Connecting you to our restaurant team.','Thanks for contacting us. We hope to serve you soon.',true,false,false),
    ('ecommerce_store','Ecommerce Store','🛍️',ARRAY['Retail','Ecommerce'],ARRAY['orders','returns','support'],'Browse products, track orders, and route returns.','shop','Welcome to our store. Choose an option below.','Browse Products','Share what you are looking for, or add your catalog link here. Promotional outbound copy may require WhatsApp approval.',true,'Track or Return','Share order ID and registered phone/email. Support will check status or return eligibility.',true,'Connecting you to customer support.','Thanks for shopping with us.',true,false,true),
    ('salon_spa','Salon / Spa','💇',ARRAY['Beauty and Wellness'],ARRAY['appointment','services','pricing'],'List services and collect appointment requests.','salon appointment','Welcome. Choose an option below.','Services','Add hair, skin, spa, and nail services here. Prices are indicative.',false,'Book Visit','Share your name, service, preferred date, and preferred time. Staff will confirm the slot.',true,'Connecting you to our salon team.','Thank you. We look forward to seeing you.',false,false,false),
    ('real_estate_leads','Real Estate','🏠',ARRAY['Real Estate'],ARRAY['lead capture','site visit','agent'],'Qualify buyers and route site visit requests.','property','Welcome. Choose an option below.','Buy or Rent','Share city, property type, budget, and timeline. Listings and prices are subject to verification.',true,'Site Visit','Share preferred date/time and property interest. An agent will confirm availability.',true,'Connecting you to a property advisor.','Thank you. An advisor will follow up shortly.',false,false,false),
    ('education_coaching','Education / Coaching','🎓',ARRAY['Education'],ARRAY['courses','demo class','counsellor'],'Capture course enquiries and demo class requests.','course','Welcome. Choose an option below.','Courses and Fees','Add course list, duration, fees, and batch options. Availability is confirmed by admissions.',false,'Demo Class','Share student name, course interest, preferred date, and phone number.',true,'Connecting you to an admissions counsellor.','Thank you. Our counsellor will contact you soon.',false,false,false),
    ('gym_fitness_studio','Gym / Fitness Studio','🏋️',ARRAY['Fitness'],ARRAY['trial','membership','trainer'],'Promote trial sessions and membership plans.','fitness','Welcome. Choose an option below.','Membership Plans','Add plan details here. Promotional outbound messages may require WhatsApp approval.',false,'Trial Session','Share your name, goal, and preferred time. Our team will confirm the trial slot.',true,'Connecting you to the fitness desk.','Thanks. See you soon.',false,false,true),
    ('hotel_homestay','Hotel / Homestay','🏨',ARRAY['Hospitality'],ARRAY['rooms','booking','amenities'],'Capture room enquiries without implying confirmed booking.','room booking','Welcome. Choose an option below.','Rooms and Amenities','Add room types, amenities, check-in/out times, and policies. Rates and availability must be confirmed.',false,'Check Availability','Share check-in date, check-out date, guest count, and room preference. Reservations will confirm.',true,'Connecting you to reservations.','Thank you. Reservations will respond shortly.',false,false,false),
    ('travel_agency','Travel Agency','✈️',ARRAY['Travel'],ARRAY['packages','budget','callback'],'Collect destination, dates, and budget before advisor callback.','travel package','Welcome. Choose an option below.','Package Enquiry','Share destination, dates, travelers, and budget. Package prices and availability are confirmed by an advisor.',true,'Visa or Flights','Share destination country, travel date, and passenger count. An advisor will guide you.',true,'Connecting you to a travel advisor.','Thank you. We will get back with suitable options.',false,false,false),
    ('insurance_finance','Insurance / Finance','🛡️',ARRAY['Finance','Insurance'],ARRAY['policy','claim','advisor'],'Route policy and claim queries without giving advice.','policy help','Welcome. Choose an option below. This chat does not provide financial advice.','Policy or Renewal','Share policy type, renewal date, and contact number. An advisor will explain options; this is not financial advice.',true,'Claim Support','Share policy number, claim type, and preferred callback time. Eligibility is subject to insurer review.',true,'Connecting you to a licensed advisor or support team.','Thank you. Our team will contact you shortly.',false,true,false),
    ('automotive_service','Automotive Service','🚗',ARRAY['Automotive'],ARRAY['service booking','repair','pickup'],'Collect vehicle service details and repair requests.','car service','Welcome. Choose an option below.','Book Service','Share vehicle model, registration number, preferred date, and service type. Staff will confirm the slot.',true,'Repair Estimate','Share issue details and photos if available. Estimates are indicative until inspection.',true,'Connecting you to a service advisor.','Thank you. We will follow up soon.',false,false,false),
    ('general_business','General Business','🏢',ARRAY['General'],ARRAY['services','pricing','support'],'Flexible starter flow for service businesses.','hi','Welcome. Choose an option below.','Services','Add your core services here and update this copy for your business.',false,'Pricing or Enquiry','Share what you need, timeline, and contact details. Our team will respond with next steps.',true,'Connecting you to our team.','Thank you for contacting us.',false,false,false)
  ) AS s(id,name,emoji,industries,tags,description,trigger_value,menu,primary_label,primary_text,primary_collect,secondary_label,secondary_text,secondary_collect,support,farewell,featured,sensitive,marketing)
)
INSERT INTO public.flow_template_catalog (id, version, name, description, industries, tags, status, template)
SELECT
  id,
  1,
  name,
  description,
  industries,
  tags,
  'active',
  public.build_stock_flow_template_v2(id, name, emoji, industries, tags, description, trigger_value, menu, primary_label, primary_text, primary_collect, secondary_label, secondary_text, secondary_collect, support, farewell, featured, sensitive, marketing)
FROM seeds
ON CONFLICT (id, version) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  industries = EXCLUDED.industries,
  tags = EXCLUDED.tags,
  status = EXCLUDED.status,
  template = EXCLUDED.template,
  updated_at = now();



-- ── 20260415000000_contacts_table.sql ──────────────────────────────────
-- Owner-scoped customer contacts for the flow-engine runtime.
-- Contacts are keyed by owner + WhatsApp phone number and updated from the
-- inbound webhook path whenever a customer sends a message.

CREATE TABLE IF NOT EXISTS public.contacts (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id        uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  phone           text NOT NULL,
  first_seen_at   timestamptz NOT NULL DEFAULT now(),
  last_active_at  timestamptz NOT NULL DEFAULT now(),
  total_messages  integer NOT NULL DEFAULT 0 CHECK (total_messages >= 0),
  notes           text,
  tags            text[] NOT NULL DEFAULT '{}',
  metadata        jsonb NOT NULL DEFAULT '{}',
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT contacts_owner_phone_unique UNIQUE (owner_id, phone)
);

CREATE INDEX IF NOT EXISTS idx_contacts_owner_last_active
  ON public.contacts(owner_id, last_active_at DESC);

CREATE INDEX IF NOT EXISTS idx_contacts_owner_tags
  ON public.contacts USING gin(tags);

DROP TRIGGER IF EXISTS contacts_updated_at ON public.contacts;
CREATE TRIGGER contacts_updated_at
  BEFORE UPDATE ON public.contacts
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.contacts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "contacts_owner_all" ON public.contacts;
CREATE POLICY "contacts_owner_all" ON public.contacts
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "admin_select_all_contacts" ON public.contacts;
CREATE POLICY "admin_select_all_contacts" ON public.contacts
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

CREATE OR REPLACE FUNCTION public.record_contact_message(
  p_owner_id uuid,
  p_phone text
)
RETURNS public.contacts
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_phone text := NULLIF(trim(p_phone), '');
  v_contact public.contacts;
BEGIN
  IF p_owner_id IS NULL THEN
    RAISE EXCEPTION 'owner id is required';
  END IF;

  IF v_phone IS NULL THEN
    RAISE EXCEPTION 'phone is required';
  END IF;

  INSERT INTO public.contacts (
    owner_id,
    phone,
    first_seen_at,
    last_active_at,
    total_messages
  )
  VALUES (
    p_owner_id,
    v_phone,
    now(),
    now(),
    1
  )
  ON CONFLICT (owner_id, phone)
  DO UPDATE SET
    last_active_at = now(),
    total_messages = public.contacts.total_messages + 1,
    updated_at = now()
  RETURNING * INTO v_contact;

  RETURN v_contact;
END;
$$;

GRANT EXECUTE ON FUNCTION public.record_contact_message(uuid, text) TO service_role;



-- ── 20260419000000_remove_legacy_chatbot_signup.sql ──────────────────────────────────
-- Keep auth signup aligned with the V1 flow-builder data model.
-- The legacy chatbots table was removed; new users only need an owner row.

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.owners (
    id,
    email,
    password_hash,
    full_name,
    whatsapp_business_number,
    is_active,
    onboarding_completed
  )
  VALUES (
    NEW.id,
    NEW.email,
    'auth_managed',
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'New Owner'),
    COALESCE(NEW.raw_user_meta_data->>'whatsapp_business_number', ''),
    true,
    false
  )
  ON CONFLICT (id) DO UPDATE SET
    email = EXCLUDED.email,
    full_name = COALESCE(EXCLUDED.full_name, public.owners.full_name),
    is_active = true;

  RETURN NEW;
END;
$$;



-- ── 20260419010000_whatsapp_multi_tenant_outbox.sql ──────────────────────────────────
-- supabase/migrations/20260419010000_whatsapp_multi_tenant_outbox.sql
-- Multi-tenant WhatsApp account registry + outbox queue + dead-letter + usage guards.

-- ── WhatsApp account registry (1 active account per owner in V1) ────────────

CREATE TABLE IF NOT EXISTS public.whatsapp_accounts (
  id                        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id                  uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  status                    text NOT NULL DEFAULT 'disconnected'
                              CHECK (status IN (
                                'active', 'expiring', 'expired',
                                'revoked', 'reauth_required', 'disconnected'
                              )),
  waba_id                   text,
  meta_business_id          text,
  phone_number_id           text,
  business_number           text,
  display_name              text,
  quality_rating            text,
  messaging_limit_tier      text,
  webhook_subscribed_at     timestamptz,
  quality_last_synced_at    timestamptz,

  token_ciphertext          text,
  token_key_version         text NOT NULL DEFAULT 'enc:v1',
  token_expires_at          timestamptz,
  token_last_verified_at    timestamptz,
  last_send_success_at      timestamptz,
  last_send_error_at        timestamptz,
  disconnect_reason         text,

  sending_enabled           boolean NOT NULL DEFAULT true,
  throttled                 boolean NOT NULL DEFAULT false,
  daily_send_cap            integer,
  burst_per_minute_cap      integer,
  plan_message_limit        integer,

  connected_at              timestamptz,
  created_at                timestamptz NOT NULL DEFAULT now(),
  updated_at                timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT whatsapp_accounts_owner_unique UNIQUE (owner_id),
  CONSTRAINT whatsapp_accounts_phone_number_id_unique UNIQUE (phone_number_id)
);

CREATE INDEX IF NOT EXISTS idx_whatsapp_accounts_owner_status
  ON public.whatsapp_accounts(owner_id, status);

CREATE INDEX IF NOT EXISTS idx_whatsapp_accounts_status
  ON public.whatsapp_accounts(status);

-- ── Ordering counters (monotonic sequence per ordering key) ──────────────────

CREATE TABLE IF NOT EXISTS public.whatsapp_ordering_counters (
  ordering_key   text PRIMARY KEY,
  last_sequence  bigint NOT NULL DEFAULT 0,
  updated_at     timestamptz NOT NULL DEFAULT now()
);

-- ── Outbox queue ──────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.whatsapp_outbox (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id          uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  account_id        uuid REFERENCES public.whatsapp_accounts(id) ON DELETE SET NULL,
  phone_number_id   text NOT NULL,
  to_phone          text NOT NULL,
  ordering_key      text NOT NULL,
  sequence_no       bigint NOT NULL,
  payload           jsonb NOT NULL,
  idempotency_key   text NOT NULL,
  status            text NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending', 'processing', 'sent', 'failed', 'dead_letter', 'cancelled')),
  attempt_count     integer NOT NULL DEFAULT 0,
  next_attempt_at   timestamptz NOT NULL DEFAULT now(),
  last_error        text,
  locked_at         timestamptz,
  locked_by         text,
  lease_expires_at  timestamptz,
  sent_at           timestamptz,
  created_at        timestamptz NOT NULL DEFAULT now(),
  updated_at        timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT whatsapp_outbox_idempotency_unique UNIQUE (idempotency_key),
  CONSTRAINT whatsapp_outbox_ordering_unique UNIQUE (ordering_key, sequence_no)
);

CREATE INDEX IF NOT EXISTS idx_whatsapp_outbox_due
  ON public.whatsapp_outbox(status, next_attempt_at);

CREATE INDEX IF NOT EXISTS idx_whatsapp_outbox_owner_status
  ON public.whatsapp_outbox(owner_id, status, created_at);

CREATE INDEX IF NOT EXISTS idx_whatsapp_outbox_ordering
  ON public.whatsapp_outbox(ordering_key, sequence_no);

-- ── Dead-letter queue ─────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.whatsapp_dead_letter (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  outbox_job_id     uuid NOT NULL REFERENCES public.whatsapp_outbox(id) ON DELETE CASCADE,
  owner_id          uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  account_id        uuid REFERENCES public.whatsapp_accounts(id) ON DELETE SET NULL,
  phone_number_id   text NOT NULL,
  to_phone          text NOT NULL,
  ordering_key      text NOT NULL,
  sequence_no       bigint NOT NULL,
  payload           jsonb NOT NULL,
  idempotency_key   text NOT NULL,
  attempt_count     integer NOT NULL DEFAULT 0,
  failure_reason    text,
  disposition       text NOT NULL DEFAULT 'max_attempts',
  status            text NOT NULL DEFAULT 'dead'
                    CHECK (status IN ('dead', 'requeued', 'discarded')),
  created_at        timestamptz NOT NULL DEFAULT now(),
  requeued_at       timestamptz,
  discarded_at      timestamptz,

  CONSTRAINT whatsapp_dead_letter_outbox_unique UNIQUE (outbox_job_id)
);

CREATE INDEX IF NOT EXISTS idx_whatsapp_dead_letter_owner_status
  ON public.whatsapp_dead_letter(owner_id, status, created_at);

-- ── Account events + usage meters ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.whatsapp_account_events (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id      uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  account_id    uuid REFERENCES public.whatsapp_accounts(id) ON DELETE SET NULL,
  event_type    text NOT NULL,
  message       text,
  metadata      jsonb DEFAULT '{}'::jsonb,
  created_at    timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_whatsapp_account_events_owner_time
  ON public.whatsapp_account_events(owner_id, created_at DESC);

CREATE TABLE IF NOT EXISTS public.tenant_whatsapp_usage_daily (
  owner_id        uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  usage_date      date NOT NULL,
  sent_count      integer NOT NULL DEFAULT 0,
  failed_count    integer NOT NULL DEFAULT 0,
  retried_count   integer NOT NULL DEFAULT 0,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (owner_id, usage_date)
);

-- ── updated_at triggers ───────────────────────────────────────────────────────

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'whatsapp_accounts_updated_at'
  ) THEN
    CREATE TRIGGER whatsapp_accounts_updated_at
      BEFORE UPDATE ON public.whatsapp_accounts
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'whatsapp_ordering_counters_updated_at'
  ) THEN
    CREATE TRIGGER whatsapp_ordering_counters_updated_at
      BEFORE UPDATE ON public.whatsapp_ordering_counters
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'whatsapp_outbox_updated_at'
  ) THEN
    CREATE TRIGGER whatsapp_outbox_updated_at
      BEFORE UPDATE ON public.whatsapp_outbox
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'tenant_whatsapp_usage_daily_updated_at'
  ) THEN
    CREATE TRIGGER tenant_whatsapp_usage_daily_updated_at
      BEFORE UPDATE ON public.tenant_whatsapp_usage_daily
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
  END IF;
END $$;

-- ── Helper functions ──────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.next_whatsapp_sequence(p_ordering_key text)
RETURNS bigint
LANGUAGE plpgsql
AS $$
DECLARE
  v_seq bigint;
BEGIN
  INSERT INTO public.whatsapp_ordering_counters(ordering_key, last_sequence)
  VALUES (p_ordering_key, 1)
  ON CONFLICT (ordering_key)
  DO UPDATE SET
    last_sequence = public.whatsapp_ordering_counters.last_sequence + 1,
    updated_at = now()
  RETURNING last_sequence INTO v_seq;

  RETURN v_seq;
END;
$$;

CREATE OR REPLACE FUNCTION public.enqueue_whatsapp_outbox(
  p_owner_id uuid,
  p_account_id uuid,
  p_phone_number_id text,
  p_to_phone text,
  p_payload jsonb,
  p_idempotency_key text,
  p_ordering_key text,
  p_available_at timestamptz DEFAULT now()
)
RETURNS uuid
LANGUAGE plpgsql
AS $$
DECLARE
  v_seq bigint;
  v_id uuid;
BEGIN
  v_seq := public.next_whatsapp_sequence(p_ordering_key);

  INSERT INTO public.whatsapp_outbox (
    owner_id, account_id, phone_number_id, to_phone,
    ordering_key, sequence_no, payload, idempotency_key, next_attempt_at
  )
  VALUES (
    p_owner_id, p_account_id, p_phone_number_id, p_to_phone,
    p_ordering_key, v_seq, p_payload, p_idempotency_key, COALESCE(p_available_at, now())
  )
  ON CONFLICT (idempotency_key) DO UPDATE
    SET updated_at = now()
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.claim_whatsapp_outbox_jobs(
  p_worker_id text,
  p_limit integer DEFAULT 50,
  p_lease_seconds integer DEFAULT 30
)
RETURNS SETOF public.whatsapp_outbox
LANGUAGE plpgsql
AS $$
BEGIN
  RETURN QUERY
  WITH candidate AS (
    SELECT q.id
    FROM public.whatsapp_outbox q
    WHERE q.status = 'pending'
      AND q.next_attempt_at <= now()
      AND (q.lease_expires_at IS NULL OR q.lease_expires_at <= now())
      AND NOT EXISTS (
        SELECT 1
        FROM public.whatsapp_outbox prior
        WHERE prior.ordering_key = q.ordering_key
          AND prior.id <> q.id
          AND prior.sequence_no < q.sequence_no
          AND (
            prior.status = 'pending'
            OR (
              prior.status = 'processing'
              AND (prior.lease_expires_at IS NULL OR prior.lease_expires_at > now())
            )
          )
      )
    ORDER BY q.next_attempt_at ASC, q.created_at ASC
    LIMIT GREATEST(1, LEAST(p_limit, 500))
    FOR UPDATE SKIP LOCKED
  ),
  updated AS (
    UPDATE public.whatsapp_outbox outbox
    SET status = 'processing',
        locked_at = now(),
        locked_by = p_worker_id,
        lease_expires_at = now() + make_interval(secs => GREATEST(5, p_lease_seconds)),
        updated_at = now()
    FROM candidate c
    WHERE outbox.id = c.id
    RETURNING outbox.*
  )
  SELECT * FROM updated;
END;
$$;

CREATE OR REPLACE FUNCTION public.move_whatsapp_outbox_to_dead_letter(
  p_job_id uuid,
  p_failure_reason text,
  p_disposition text DEFAULT 'max_attempts'
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO public.whatsapp_dead_letter (
    outbox_job_id, owner_id, account_id, phone_number_id, to_phone,
    ordering_key, sequence_no, payload, idempotency_key, attempt_count,
    failure_reason, disposition
  )
  SELECT
    o.id, o.owner_id, o.account_id, o.phone_number_id, o.to_phone,
    o.ordering_key, o.sequence_no, o.payload, o.idempotency_key, o.attempt_count,
    p_failure_reason, p_disposition
  FROM public.whatsapp_outbox o
  WHERE o.id = p_job_id
  ON CONFLICT (outbox_job_id) DO UPDATE
    SET failure_reason = EXCLUDED.failure_reason,
        disposition = EXCLUDED.disposition;

  UPDATE public.whatsapp_outbox
  SET status = 'dead_letter',
      last_error = p_failure_reason,
      lease_expires_at = NULL,
      locked_at = NULL,
      locked_by = NULL,
      updated_at = now()
  WHERE id = p_job_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.bump_whatsapp_usage(
  p_owner_id uuid,
  p_sent integer DEFAULT 0,
  p_failed integer DEFAULT 0,
  p_retried integer DEFAULT 0
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO public.tenant_whatsapp_usage_daily (
    owner_id, usage_date, sent_count, failed_count, retried_count
  )
  VALUES (
    p_owner_id, CURRENT_DATE, GREATEST(0, p_sent), GREATEST(0, p_failed), GREATEST(0, p_retried)
  )
  ON CONFLICT (owner_id, usage_date)
  DO UPDATE SET
    sent_count = public.tenant_whatsapp_usage_daily.sent_count + GREATEST(0, p_sent),
    failed_count = public.tenant_whatsapp_usage_daily.failed_count + GREATEST(0, p_failed),
    retried_count = public.tenant_whatsapp_usage_daily.retried_count + GREATEST(0, p_retried),
    updated_at = now();
END;
$$;

-- ── Backfill legacy owner credentials into account registry ──────────────────

INSERT INTO public.whatsapp_accounts (
  owner_id,
  status,
  business_number,
  phone_number_id,
  token_ciphertext,
  token_key_version,
  connected_at,
  token_last_verified_at,
  created_at,
  updated_at
)
SELECT
  o.id,
  CASE
    WHEN COALESCE(NULLIF(trim(o.whatsapp_api_token), ''), '') <> ''
      AND COALESCE(NULLIF(trim(o.whatsapp_phone_number_id), ''), '') <> ''
    THEN 'active'
    ELSE 'disconnected'
  END,
  NULLIF(trim(o.whatsapp_business_number), ''),
  NULLIF(trim(o.whatsapp_phone_number_id), ''),
  NULLIF(o.whatsapp_api_token, ''),
  'legacy_plaintext',
  now(),
  CASE
    WHEN COALESCE(NULLIF(trim(o.whatsapp_api_token), ''), '') <> ''
    THEN now()
    ELSE NULL
  END,
  now(),
  now()
FROM public.owners o
WHERE
  COALESCE(NULLIF(trim(o.whatsapp_business_number), ''), '') <> ''
  OR COALESCE(NULLIF(trim(o.whatsapp_phone_number_id), ''), '') <> ''
  OR COALESCE(NULLIF(trim(o.whatsapp_api_token), ''), '') <> ''
ON CONFLICT (owner_id) DO UPDATE
SET
  business_number = COALESCE(EXCLUDED.business_number, public.whatsapp_accounts.business_number),
  phone_number_id = COALESCE(EXCLUDED.phone_number_id, public.whatsapp_accounts.phone_number_id),
  token_ciphertext = COALESCE(EXCLUDED.token_ciphertext, public.whatsapp_accounts.token_ciphertext),
  token_key_version = CASE
    WHEN public.whatsapp_accounts.token_ciphertext IS NULL THEN EXCLUDED.token_key_version
    ELSE public.whatsapp_accounts.token_key_version
  END,
  status = CASE
    WHEN public.whatsapp_accounts.status = 'active' THEN public.whatsapp_accounts.status
    ELSE EXCLUDED.status
  END,
  updated_at = now();

-- ── RLS ───────────────────────────────────────────────────────────────────────

ALTER TABLE public.whatsapp_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.whatsapp_outbox ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.whatsapp_dead_letter ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.whatsapp_account_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tenant_whatsapp_usage_daily ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.whatsapp_ordering_counters ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS whatsapp_accounts_tenant_isolation ON public.whatsapp_accounts;
CREATE POLICY whatsapp_accounts_tenant_isolation
  ON public.whatsapp_accounts
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS whatsapp_outbox_tenant_isolation ON public.whatsapp_outbox;
CREATE POLICY whatsapp_outbox_tenant_isolation
  ON public.whatsapp_outbox
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS whatsapp_dead_letter_tenant_isolation ON public.whatsapp_dead_letter;
CREATE POLICY whatsapp_dead_letter_tenant_isolation
  ON public.whatsapp_dead_letter
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS whatsapp_account_events_tenant_isolation ON public.whatsapp_account_events;
CREATE POLICY whatsapp_account_events_tenant_isolation
  ON public.whatsapp_account_events
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS tenant_whatsapp_usage_daily_tenant_isolation ON public.tenant_whatsapp_usage_daily;
CREATE POLICY tenant_whatsapp_usage_daily_tenant_isolation
  ON public.tenant_whatsapp_usage_daily
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS whatsapp_ordering_counters_deny_all ON public.whatsapp_ordering_counters;
CREATE POLICY whatsapp_ordering_counters_deny_all
  ON public.whatsapp_ordering_counters
  AS PERMISSIVE FOR ALL TO authenticated
  USING (false)
  WITH CHECK (false);

DROP POLICY IF EXISTS admin_select_all_whatsapp_accounts ON public.whatsapp_accounts;
CREATE POLICY admin_select_all_whatsapp_accounts
  ON public.whatsapp_accounts
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS admin_select_all_whatsapp_outbox ON public.whatsapp_outbox;
CREATE POLICY admin_select_all_whatsapp_outbox
  ON public.whatsapp_outbox
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS admin_select_all_whatsapp_dead_letter ON public.whatsapp_dead_letter;
CREATE POLICY admin_select_all_whatsapp_dead_letter
  ON public.whatsapp_dead_letter
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS admin_select_all_whatsapp_account_events ON public.whatsapp_account_events;
CREATE POLICY admin_select_all_whatsapp_account_events
  ON public.whatsapp_account_events
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());

DROP POLICY IF EXISTS admin_select_all_tenant_whatsapp_usage_daily ON public.tenant_whatsapp_usage_daily;
CREATE POLICY admin_select_all_tenant_whatsapp_usage_daily
  ON public.tenant_whatsapp_usage_daily
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());



-- ── 20260423010000_whatsapp_embedded_signup_sessions.sql ──────────────────────────────────
-- supabase/migrations/20260423010000_whatsapp_embedded_signup_sessions.sql
-- Session integrity table for Meta Embedded Signup state/nonce validation.

CREATE TABLE IF NOT EXISTS public.whatsapp_connect_sessions (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id         uuid NOT NULL REFERENCES public.owners(id) ON DELETE CASCADE,
  state            text NOT NULL UNIQUE,
  nonce            text NOT NULL,
  status           text NOT NULL DEFAULT 'pending'
                   CHECK (status IN ('pending', 'completed', 'expired', 'cancelled')),
  meta_config_id   text,
  expires_at       timestamptz NOT NULL,
  completed_at     timestamptz,
  created_at       timestamptz NOT NULL DEFAULT now(),
  updated_at       timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_whatsapp_connect_sessions_owner_status
  ON public.whatsapp_connect_sessions(owner_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_whatsapp_connect_sessions_expires
  ON public.whatsapp_connect_sessions(expires_at);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgname = 'whatsapp_connect_sessions_updated_at'
  ) THEN
    CREATE TRIGGER whatsapp_connect_sessions_updated_at
      BEFORE UPDATE ON public.whatsapp_connect_sessions
      FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
  END IF;
END $$;

ALTER TABLE public.whatsapp_connect_sessions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS whatsapp_connect_sessions_tenant_isolation ON public.whatsapp_connect_sessions;
CREATE POLICY whatsapp_connect_sessions_tenant_isolation
  ON public.whatsapp_connect_sessions
  AS PERMISSIVE FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS admin_select_all_whatsapp_connect_sessions ON public.whatsapp_connect_sessions;
CREATE POLICY admin_select_all_whatsapp_connect_sessions
  ON public.whatsapp_connect_sessions
  AS PERMISSIVE FOR SELECT TO authenticated
  USING (public.is_admin());



-- ── 20260423030000_whatsapp_outbox_scheduler_and_ops_health.sql ──────────────────────────────────
-- Ensure outbox worker runs continuously after queue migration.
-- Schedules process-whatsapp-outbox every minute with run_seconds=60.

CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

DO $$
DECLARE
  v_job_name constant text := 'process-whatsapp-outbox-every-minute';
  v_job_id bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname = 'cron') THEN
    SELECT jobid
      INTO v_job_id
      FROM cron.job
     WHERE jobname = v_job_name
     LIMIT 1;

    IF v_job_id IS NOT NULL THEN
      PERFORM cron.unschedule(v_job_id);
    END IF;

    PERFORM cron.schedule(
      v_job_name,
      '* * * * *',
      $cmd$
      SELECT net.http_post(
        url := 'https://tbfmturpclqponehhdjq.supabase.co/functions/v1/process-whatsapp-outbox?run_seconds=60',
        headers := '{"Content-Type":"application/json"}'::jsonb,
        body := '{}'::jsonb
      ) AS request_id;
      $cmd$
    );
  END IF;
END $$;

-- Lightweight ops health check for incident triage.
CREATE OR REPLACE VIEW public.whatsapp_ops_health AS
WITH pending AS (
  SELECT
    owner_id,
    count(*)::bigint AS pending_jobs,
    min(created_at) AS oldest_pending_at
  FROM public.whatsapp_outbox
  WHERE status = 'pending'
  GROUP BY owner_id
),
dead AS (
  SELECT
    owner_id,
    count(*)::bigint AS dead_letter_jobs
  FROM public.whatsapp_dead_letter
  WHERE status = 'dead'
  GROUP BY owner_id
)
SELECT
  a.owner_id,
  a.status AS account_status,
  a.sending_enabled,
  a.throttled,
  a.last_send_success_at,
  a.last_send_error_at,
  coalesce(p.pending_jobs, 0) AS pending_jobs,
  p.oldest_pending_at,
  CASE
    WHEN p.oldest_pending_at IS NULL THEN NULL
    ELSE extract(epoch FROM (now() - p.oldest_pending_at))::bigint
  END AS oldest_pending_age_seconds,
  coalesce(d.dead_letter_jobs, 0) AS dead_letter_jobs
FROM public.whatsapp_accounts a
LEFT JOIN pending p ON p.owner_id = a.owner_id
LEFT JOIN dead d ON d.owner_id = a.owner_id;



-- ── 20260423040000_whatsapp_response_latency_views.sql ──────────────────────────────────
-- Response latency telemetry from inbound enqueue -> outbound send.
-- Useful to monitor current reply speed (avg, p50, p95) for every owner and globally.

CREATE OR REPLACE VIEW public.whatsapp_response_latency_owner_24h AS
SELECT
  owner_id,
  count(*)::bigint AS sent_count,
  round(avg(extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS avg_ms,
  round(percentile_cont(0.50) WITHIN GROUP (ORDER BY extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS p50_ms,
  round(percentile_cont(0.95) WITHIN GROUP (ORDER BY extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS p95_ms,
  round(min(extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS min_ms,
  round(max(extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS max_ms
FROM public.whatsapp_outbox
WHERE status = 'sent'
  AND sent_at IS NOT NULL
  AND created_at >= now() - interval '24 hours'
GROUP BY owner_id;

CREATE OR REPLACE VIEW public.whatsapp_response_latency_global_24h AS
SELECT
  count(*)::bigint AS sent_count,
  round(avg(extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS avg_ms,
  round(percentile_cont(0.50) WITHIN GROUP (ORDER BY extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS p50_ms,
  round(percentile_cont(0.95) WITHIN GROUP (ORDER BY extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS p95_ms,
  round(min(extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS min_ms,
  round(max(extract(epoch FROM (sent_at - created_at)) * 1000)::numeric, 2) AS max_ms
FROM public.whatsapp_outbox
WHERE status = 'sent'
  AND sent_at IS NOT NULL
  AND created_at >= now() - interval '24 hours';



-- ── 20260503000006_coexistence_enabled.sql ──────────────────────────────────
-- Add coexistence_enabled flag to whatsapp_accounts.
-- True = business keeps WhatsApp app + API runs in parallel (coexistence mode).
-- False (default) = Cloud API only.

ALTER TABLE public.whatsapp_accounts
ADD COLUMN IF NOT EXISTS coexistence_enabled boolean NOT NULL DEFAULT false;



-- ── 20260503000009_conversation_logs_media_url.sql ──────────────────────────────────
ALTER TABLE public.conversation_logs
ADD COLUMN IF NOT EXISTS media_url text;



-- ── 20260524000000_admin_analytics_rpcs.sql ──────────────────────────────────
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



-- ── evolution_tables.sql ──────────────────────────────────
-- Evolution API messages inbox
CREATE TABLE IF NOT EXISTS evolution_messages (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  phone text NOT NULL,
  contact_name text,
  direction text NOT NULL CHECK (direction IN ('inbound', 'outbound')),
  content text NOT NULL,
  msg_type text DEFAULT 'text',
  evolution_msg_id text,
  created_at timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS evolution_messages_phone_idx ON evolution_messages(phone);
CREATE INDEX IF NOT EXISTS evolution_messages_created_at_idx ON evolution_messages(created_at DESC);

ALTER TABLE evolution_messages ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Service role only" ON evolution_messages USING (true);

-- Enable realtime
ALTER PUBLICATION supabase_realtime ADD TABLE evolution_messages;

-- Evolution API scheduled reminders
CREATE TABLE IF NOT EXISTS evolution_reminders (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  phone text NOT NULL,
  message text NOT NULL,
  scheduled_at timestamptz NOT NULL,
  status text DEFAULT 'pending' CHECK (status IN ('pending', 'sent', 'failed', 'cancelled')),
  error text,
  sent_at timestamptz,
  created_at timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS evolution_reminders_status_idx ON evolution_reminders(status, scheduled_at);



-- ── 20260529000000_kirana_marketplace.sql ──────────────────────────────────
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


