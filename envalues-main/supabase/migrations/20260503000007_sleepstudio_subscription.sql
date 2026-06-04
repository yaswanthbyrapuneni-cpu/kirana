-- Sleep Studio Furniture — 1-year pro subscription
-- Adds plan_expires_at column (if not exists) and activates pro plan.

ALTER TABLE public.owners
  ADD COLUMN IF NOT EXISTS plan_expires_at timestamptz;

UPDATE public.owners
SET
  plan_type       = 'pro',
  plan_expires_at = now() + interval '1 year',
  updated_at      = now()
WHERE email = 'admin@sleepstudio.in';
