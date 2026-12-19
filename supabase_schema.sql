-- ============================================================
-- Feasible-bet · Supabase Backend Schema
-- Compatible with the current frontend (single app_state blob)
-- Run this in the Supabase SQL Editor
-- ============================================================

-- 1. Main app state table (what the frontend already uses)
CREATE TABLE IF NOT EXISTS public.app_state (
  id          integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  data        jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at  timestamptz NOT NULL DEFAULT now()
);

-- Ensure the single row exists
INSERT INTO public.app_state (id, data)
VALUES (1, '{}'::jsonb)
ON CONFLICT (id) DO NOTHING;

-- 2. Optional: dedicated users table (for future migration / better security)
CREATE TABLE IF NOT EXISTS public.users (
  phone       text PRIMARY KEY,
  pin_hash    text,                     -- store hashed PIN if you move auth server-side
  bal         numeric(14,2) DEFAULT 0,
  is_admin    boolean DEFAULT false,
  data        jsonb DEFAULT '{}'::jsonb, -- extra profile / managerGame etc.
  created_at  timestamptz DEFAULT now(),
  updated_at  timestamptz DEFAULT now()
);

-- 3. Optional: transactions log (audit trail)
CREATE TABLE IF NOT EXISTS public.transactions (
  id          bigserial PRIMARY KEY,
  phone       text REFERENCES public.users(phone) ON DELETE SET NULL,
  type        text,
  amount      numeric(14,2),
  note        text,
  created_at  timestamptz DEFAULT now()
);

-- 4. Optional: chat messages (if you later split chat out of the blob)
CREATE TABLE IF NOT EXISTS public.chat_messages (
  id          bigserial PRIMARY KEY,
  room        text NOT NULL,            -- 'community' | 'admin' | direct chat id
  sender      text,
  body        text,
  media_url   text,
  created_at  timestamptz DEFAULT now()
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_app_state_updated ON public.app_state (updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_transactions_phone ON public.transactions (phone);
CREATE INDEX IF NOT EXISTS idx_chat_room ON public.chat_messages (room, created_at DESC);

-- ============================================================
-- Row Level Security
-- ============================================================

ALTER TABLE public.app_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;

-- For the current single-blob design the frontend uses the ANON key.
-- These policies allow the anon role to read/write the single row.
-- (Tighten later once you add proper auth.)

DROP POLICY IF EXISTS "Allow anon read app_state" ON public.app_state;
CREATE POLICY "Allow anon read app_state"
  ON public.app_state FOR SELECT
  TO anon
  USING (true);

DROP POLICY IF EXISTS "Allow anon upsert app_state" ON public.app_state;
CREATE POLICY "Allow anon upsert app_state"
  ON public.app_state FOR ALL
  TO anon
  USING (true)
  WITH CHECK (true);

-- Users table policies (more restrictive example)
DROP POLICY IF EXISTS "Users can read own row" ON public.users;
CREATE POLICY "Users can read own row"
  ON public.users FOR SELECT
  TO authenticated
  USING (auth.jwt() ->> 'phone' = phone);

-- Enable Realtime for the main table (so all clients stay in sync)
-- In Supabase Dashboard → Database → Replication → enable app_state

COMMENT ON TABLE public.app_state IS 'Single source of truth for Feasible-bet app state (JSON blob). Frontend upserts the whole state.';
COMMENT ON TABLE public.users IS 'Optional normalized users table for future migration.';
