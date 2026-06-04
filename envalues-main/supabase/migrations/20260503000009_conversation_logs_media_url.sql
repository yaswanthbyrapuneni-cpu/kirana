ALTER TABLE public.conversation_logs
ADD COLUMN IF NOT EXISTS media_url text;
