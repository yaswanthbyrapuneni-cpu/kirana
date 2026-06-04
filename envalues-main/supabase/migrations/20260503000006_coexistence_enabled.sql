-- Add coexistence_enabled flag to whatsapp_accounts.
-- True = business keeps WhatsApp app + API runs in parallel (coexistence mode).
-- False (default) = Cloud API only.

ALTER TABLE public.whatsapp_accounts
ADD COLUMN IF NOT EXISTS coexistence_enabled boolean NOT NULL DEFAULT false;
