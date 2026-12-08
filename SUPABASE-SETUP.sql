-- Chatly online setup — FRESH PROJECT ONLY. This DELETES all profiles, chats
-- and messages. If Chatly is already running, do not run this file: run
-- SUPABASE-ACCOUNTS.sql instead (it upgrades in place and keeps your data).
--
-- Dashboard -> SQL Editor -> New query -> paste all of this -> Run.
-- Then run SUPABASE-ACCOUNTS.sql to enable username + password accounts.

drop table if exists public.messages cascade;
drop table if exists public.chats cascade;
drop table if exists public.profiles cascade;
drop trigger if exists on_auth_user_created on auth.users;
drop function if exists public.handle_new_user();

create extension if not exists pgcrypto;

-- 1. Profiles: identity is @username, nothing else.
create table public.profiles (
  id uuid primary key default gen_random_uuid(),
  username text not null,
  name text not null,
  color text not null default '#00a884',
  about text not null default '',
  online boolean not null default false,
  last_seen timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create unique index profiles_username_lower on public.profiles (lower(username));

-- 2. One-to-one chats. Both unique pairs prevent duplicate conversations.
create table public.chats (
  id uuid primary key default gen_random_uuid(),
  a uuid not null references public.profiles(id) on delete cascade,
  b uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint chats_no_self check (a <> b)
);
-- One conversation per pair, regardless of who started it.
create unique index chats_pair_unique on public.chats (least(a, b), greatest(a, b));

-- 3. Messages
create table public.messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.chats(id) on delete cascade,
  sender uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 4000),
  kind text not null default 'text',
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index messages_chat_created on public.messages (chat_id, created_at);

-- 4. Access. There is no login, so the browser talks to Postgres with the
--    publishable (anon) key. Older-style anon key OR new publishable key both
--    map to the "anon" role, so both are covered here.
alter table public.profiles enable row level security;
alter table public.chats enable row level security;
alter table public.messages enable row level security;

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.profiles, public.chats, public.messages to anon, authenticated;

drop policy if exists chatly_profiles_all on public.profiles;
create policy chatly_profiles_all on public.profiles
  for all to anon, authenticated using (true) with check (true);

drop policy if exists chatly_chats_all on public.chats;
create policy chatly_chats_all on public.chats
  for all to anon, authenticated using (true) with check (true);

drop policy if exists chatly_messages_all on public.messages;
create policy chatly_messages_all on public.messages
  for all to anon, authenticated using (true) with check (true);

-- 5. Realtime: push inserts/updates to every open tab.
alter table public.messages replica identity full;
alter table public.chats replica identity full;
alter table public.profiles replica identity full;

do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'chats') then
    alter publication supabase_realtime add table public.chats;
  end if;
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'profiles') then
    alter publication supabase_realtime add table public.profiles;
  end if;
end $$;

-- Done. Nothing else to switch on: no email confirmation, no auth providers.
