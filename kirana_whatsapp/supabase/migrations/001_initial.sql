-- Enable UUID generation
create extension if not exists "pgcrypto";

-- ─────────────────────────────────────────────
-- STORES
-- ─────────────────────────────────────────────
create table stores (
  id                uuid primary key default gen_random_uuid(),
  store_name        text not null,
  owner_name        text not null,
  owner_whatsapp    text not null,          -- owner's existing WhatsApp number
  address           text not null,
  latitude          decimal(10, 7) not null,
  longitude         decimal(10, 7) not null,
  city              text not null default 'vizag',
  categories        text[] not null default '{}',
  status            text not null default 'pending'
                      check (status in ('pending', 'active', 'inactive')),
  handler_mode      text not null default 'relay'
                      check (handler_mode in ('relay', 'bot')),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);

-- ─────────────────────────────────────────────
-- PHONE NUMBERS
-- ─────────────────────────────────────────────
create table phone_numbers (
  id              uuid primary key default gen_random_uuid(),
  number          text not null unique,   -- E.164 format e.g. +918919XXXXXX
  meta_number_id  text not null unique,   -- Meta's phone_number_id from webhook metadata
  role            text not null check (role in ('central', 'store')),
  store_id        uuid references stores(id) on delete set null,
  created_at      timestamptz not null default now()
);

-- ─────────────────────────────────────────────
-- CUSTOMERS
-- ─────────────────────────────────────────────
create table customers (
  id            uuid primary key default gen_random_uuid(),
  phone         text not null unique,
  name          text,
  city          text,
  created_at    timestamptz not null default now(),
  last_seen_at  timestamptz not null default now()
);

-- ─────────────────────────────────────────────
-- SESSIONS
-- ─────────────────────────────────────────────
create table sessions (
  id                 uuid primary key default gen_random_uuid(),
  customer_phone     text not null,
  stores_shown       text[] not null default '{}',
  current_store_id   uuid references stores(id) on delete set null,
  state              text not null default 'discovering'
                       check (state in ('discovering', 'ordering', 'awaiting_reply', 'completed')),
  context            jsonb not null default '{}',
  search_radius_km   decimal(5,2) not null default 2.0,
  expires_at         timestamptz not null,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

create index sessions_customer_phone_idx on sessions(customer_phone);
create index sessions_expires_at_idx on sessions(expires_at);

-- ─────────────────────────────────────────────
-- CONVERSATIONS
-- ─────────────────────────────────────────────
create table conversations (
  id                uuid primary key default gen_random_uuid(),
  direction         text not null check (direction in ('inbound', 'outbound')),
  from_number       text not null,
  to_number         text not null,
  message_type      text not null default 'text'
                      check (message_type in ('text', 'location', 'image', 'audio')),
  body              text,
  store_id          uuid references stores(id) on delete set null,
  customer_phone    text,
  meta_message_id   text unique,
  created_at        timestamptz not null default now()
);

create index conversations_customer_phone_idx on conversations(customer_phone);
create index conversations_store_id_idx on conversations(store_id);

-- ─────────────────────────────────────────────
-- AUTO-UPDATE updated_at
-- ─────────────────────────────────────────────
create or replace function update_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger stores_updated_at
  before update on stores
  for each row execute function update_updated_at();

create trigger sessions_updated_at
  before update on sessions
  for each row execute function update_updated_at();
