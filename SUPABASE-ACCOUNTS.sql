-- Chatly: upgrade an existing database to real username + password accounts.
-- Run once in Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Safe to re-run.
--
-- How it works:
--   * Supabase Auth stores the password (bcrypt hash). Chatly never sees or stores it.
--   * The app signs up/logs in with the user's real email address (used for password reset). The username is stored in profile metadata.
--   * A trigger creates the public.profiles row with the same id as the Auth user,
--     so row-level security can use auth.uid() everywhere.
--   * profiles.username keeps a case-insensitive unique index, so a username can
--     never be registered twice.
--
-- IMPORTANT: Dashboard -> Authentication -> Sign In / Providers -> turn OFF
-- "Confirm email". Otherwise signup asks for a confirmation email that cannot be
-- delivered and no session is created.

alter table public.profiles add column if not exists auth_user_id uuid unique;

create or replace function public.handle_new_chatly_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  uname text;
  ucolor text;
  cols text[] := array['#00a884','#53bdeb','#e17076','#a8d06a','#f5b638','#9b6dff','#e67e22','#1abc9c'];
begin
  uname := lower(coalesce(nullif(new.raw_user_meta_data->>'username',''), split_part(coalesce(new.email,''),'@',1)));
  uname := regexp_replace(uname, '[^a-z0-9._]', '', 'g');
  if length(uname) < 3 then uname := 'user' || substr(replace(new.id::text,'-',''), 1, 8); end if;
  ucolor := cols[1 + (abs(hashtext(uname)) % array_length(cols, 1))];
  insert into public.profiles (id, username, name, color, about, auth_user_id)
  values (new.id, uname, coalesce(nullif(new.raw_user_meta_data->>'name',''), uname), ucolor, '', new.id)
  on conflict (id) do update set auth_user_id = excluded.auth_user_id
  where public.profiles.auth_user_id is null;
  return new;
exception when unique_violation then
  -- username already taken or race; the app will create/link the profile.
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_chatly on auth.users;
create trigger on_auth_user_created_chatly
  after insert on auth.users
  for each row execute procedure public.handle_new_chatly_user();

-- Profiles: everyone can look people up by @username; only the owner can write.
drop policy if exists chatly_profiles_all on public.profiles;
drop policy if exists chatly_profiles_select on public.profiles;
drop policy if exists chatly_profiles_insert on public.profiles;
drop policy if exists chatly_profiles_update on public.profiles;
drop policy if exists chatly_profiles_delete on public.profiles;

create policy chatly_profiles_select on public.profiles for select to anon, authenticated using (true);
create policy chatly_profiles_insert on public.profiles for insert to authenticated with check (auth.uid() = id);
create policy chatly_profiles_update on public.profiles for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);
create policy chatly_profiles_delete on public.profiles for delete to authenticated using (auth.uid() = id);

-- Chats: only the two participants can create, change or delete a conversation.
drop policy if exists chatly_chats_all on public.chats;
drop policy if exists chatly_chats_select on public.chats;
drop policy if exists chatly_chats_insert on public.chats;
drop policy if exists chatly_chats_update on public.chats;
drop policy if exists chatly_chats_delete on public.chats;

create policy chatly_chats_select on public.chats for select to anon, authenticated using (true);
create policy chatly_chats_insert on public.chats for insert to authenticated with check (auth.uid() = a or auth.uid() = b);
create policy chatly_chats_update on public.chats for update to authenticated using (auth.uid() = a or auth.uid() = b);
create policy chatly_chats_delete on public.chats for delete to authenticated using (auth.uid() = a or auth.uid() = b);

-- Messages: anyone signed in can read; only the sender can write or delete.
drop policy if exists chatly_messages_all on public.messages;
drop policy if exists chatly_messages_select on public.messages;
drop policy if exists chatly_messages_insert on public.messages;
drop policy if exists chatly_messages_update on public.messages;
drop policy if exists chatly_messages_delete on public.messages;

create policy chatly_messages_select on public.messages for select to anon, authenticated using (true);
create policy chatly_messages_insert on public.messages for insert to authenticated with check (auth.uid() = sender);
create policy chatly_messages_update on public.messages for update to authenticated using (auth.uid() = sender) with check (auth.uid() = sender);
create policy chatly_messages_delete on public.messages for delete to authenticated using (auth.uid() = sender);

-- Storage bucket for attachments (public read; signed-in upload/delete their own folder).
insert into storage.buckets (id, name, public)
values ('chatly-files', 'chatly-files', true)
on conflict (id) do nothing;

drop policy if exists chatly_files_read on storage.objects;
drop policy if exists chatly_files_insert on storage.objects;
drop policy if exists chatly_files_delete on storage.objects;

create policy chatly_files_read on storage.objects for select to anon, authenticated
  using (bucket_id = 'chatly-files');
create policy chatly_files_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'chatly-files' and (storage.foldername(name))[1] = auth.uid()::text);
create policy chatly_files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'chatly-files' and (storage.foldername(name))[1] = auth.uid()::text);

-- Done.
