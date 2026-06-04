-- Sleep Studio Furniture — create client + auto-verify email + 1 year pro plan

CREATE EXTENSION IF NOT EXISTS pgcrypto;

DO $$
DECLARE
  v_uid uuid := gen_random_uuid();
BEGIN

-- ── 1. Create auth user (email pre-confirmed) ─────────────────────────────────
INSERT INTO auth.users (
  id,
  instance_id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at,
  confirmation_token,
  email_change,
  email_change_token_new,
  recovery_token
)
VALUES (
  v_uid,
  '00000000-0000-0000-0000-000000000000',
  'authenticated',
  'authenticated',
  'admin@sleepstudio.in',
  extensions.crypt('SleepStudio@2026', extensions.gen_salt('bf')),
  now(),                            -- email auto-verified
  '{"provider":"email","providers":["email"]}',
  '{"full_name":"Sleep Studio Furniture"}',
  now(),
  now(),
  '', '', '', ''
);

-- handle_new_user trigger fires automatically → creates owners row

-- ── 2. Upgrade to pro plan ────────────────────────────────────────────────────
UPDATE public.owners
SET
  plan_type  = 'pro',
  updated_at = now()
WHERE id = v_uid;

RAISE NOTICE 'Sleep Studio Furniture created. owner_id = %', v_uid;

END $$;
