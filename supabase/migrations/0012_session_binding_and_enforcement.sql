-- Pearl Unity Milestone 13 P0: bind registry rows to Supabase Auth sessions.
-- Apply only to a disposable local/development Supabase stack first.
-- This migration deliberately does NOT modify auth.sessions; it reads its
-- documented id/user_id columns from fixed-search_path SECURITY DEFINER helpers.

create schema if not exists pearl_private;
revoke all on schema pearl_private from public;
grant usage on schema pearl_private to authenticated;

-- 1) One Pearl Unity registry row per Auth session. device_key remains
-- installation metadata for backwards-compatible RPC parameters only.
alter table public.device_sessions
  add column if not exists auth_session_id uuid;

do $$
declare c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.device_sessions'::regclass
      and contype = 'u'
      and pg_get_constraintdef(oid) like 'UNIQUE (user_id, device_key)%'
  loop
    execute format('alter table public.device_sessions drop constraint %I', c.conname);
  end loop;
end;
$$;

create unique index if not exists device_sessions_user_auth_session_uidx
  on public.device_sessions(user_id, auth_session_id)
  where auth_session_id is not null;
create index if not exists device_sessions_auth_session_idx
  on public.device_sessions(auth_session_id)
  where auth_session_id is not null;

comment on column public.device_sessions.auth_session_id is
  'Supabase Auth session ID derived from the signed JWT by PostgreSQL; NULL means legacy/unbound and never grants access.';
comment on column public.device_sessions.device_key is
  'Client-provided installation metadata only. It is not an Auth session identifier or authorization proof.';

-- 2) Server-derived session identity and live-session checks.
create or replace function pearl_private.current_auth_session_id()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  raw_session_id text;
begin
  if auth.uid() is null then return null; end if;
  raw_session_id := auth.jwt() ->> 'session_id';
  if raw_session_id is null or raw_session_id = '' then return null; end if;
  begin
    return raw_session_id::uuid;
  exception when invalid_text_representation then
    return null;
  end;
end;
$$;

create or replace function pearl_private.current_auth_session_is_live()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from auth.sessions s
    where s.id = pearl_private.current_auth_session_id()
      and s.user_id = auth.uid()
  );
$$;

create or replace function pearl_private.current_pearl_session_is_active()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from auth.sessions s
    join public.device_sessions ds
      on ds.user_id = s.user_id
     and ds.auth_session_id = s.id
    where s.id = pearl_private.current_auth_session_id()
      and s.user_id = auth.uid()
      and ds.revoked_at is null
  );
$$;

create or replace function pearl_private.assert_current_pearl_session()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not pearl_private.current_pearl_session_is_active() then
    raise exception using
      errcode = '42501',
      message = 'An active Pearl Unity session is required';
  end if;
end;
$$;

revoke all on function pearl_private.current_auth_session_id() from public, anon;
revoke all on function pearl_private.current_auth_session_is_live() from public, anon;
revoke all on function pearl_private.current_pearl_session_is_active() from public, anon;
revoke all on function pearl_private.assert_current_pearl_session() from public, anon;
grant execute on function pearl_private.current_pearl_session_is_active() to authenticated;

-- 3) Rework registry RPCs. The client never supplies auth_session_id.
create or replace function public.register_my_device_session(
  p_device_key text, p_device_label text, p_platform text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_session_id uuid := pearl_private.current_auth_session_id();
  v_id uuid;
  v_now timestamptz := now();
begin
  if v_user_id is null or v_session_id is null
     or not pearl_private.current_auth_session_is_live() then
    raise exception using errcode = '42501', message = 'A live Supabase Auth session is required';
  end if;
  if p_device_key is null or length(p_device_key) < 32 or length(p_device_key) > 128 then
    raise exception 'Invalid installation key';
  end if;
  if p_platform not in ('android','ios','web','unknown') then
    raise exception 'Invalid platform';
  end if;

  insert into public.device_sessions(
    user_id, auth_session_id, device_key, device_label, platform, last_seen_at, revoked_at
  ) values (
    v_user_id, v_session_id, p_device_key,
    coalesce(nullif(left(trim(p_device_label), 100), ''), 'Pearl Unity device'),
    p_platform, v_now, null
  )
  on conflict (user_id, auth_session_id) where auth_session_id is not null
  do update set
    device_key = excluded.device_key,
    device_label = excluded.device_label,
    platform = excluded.platform,
    last_seen_at = excluded.last_seen_at
  where public.device_sessions.revoked_at is null
  returning id into v_id;

  if v_id is null then
    raise exception using errcode = '42501', message = 'This Auth session was revoked; sign in again to create a new session';
  end if;

  return jsonb_build_object(
    'id', v_id,
    'auth_session_id', v_session_id,
    'last_seen_at', v_now
  );
end;
$$;

-- Return type changed to include is_current; drop the old no-argument function first.
drop function if exists public.list_my_device_sessions();
create function public.list_my_device_sessions()
returns table(
  id uuid,
  device_label text,
  platform text,
  created_at timestamptz,
  last_seen_at timestamptz,
  is_revoked boolean,
  is_current boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.device_label, s.platform, s.created_at, s.last_seen_at,
         (s.revoked_at is not null) as is_revoked,
         (s.auth_session_id = pearl_private.current_auth_session_id()) as is_current
  from public.device_sessions s
  where s.user_id = auth.uid()
    and pearl_private.current_pearl_session_is_active()
  order by s.last_seen_at desc
  limit 25;
$$;

create or replace function public.revoke_my_other_device_sessions(p_current_device_key text)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_session_id uuid := pearl_private.current_auth_session_id();
  v_count integer;
begin
  perform pearl_private.assert_current_pearl_session();
  update public.device_sessions
     set revoked_at = now()
   where user_id = v_user_id
     and auth_session_id is distinct from v_session_id
     and revoked_at is null;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

create or replace function public.revoke_my_current_device_session(p_device_key text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_session_id uuid := pearl_private.current_auth_session_id();
begin
  if auth.uid() is null or not pearl_private.current_auth_session_is_live() then
    raise exception using errcode = '42501', message = 'A live Supabase Auth session is required';
  end if;
  update public.device_sessions
     set revoked_at = coalesce(revoked_at, now())
   where user_id = auth.uid()
     and auth_session_id = v_session_id
     and revoked_at is null;
  return found;
end;
$$;

revoke all on function public.register_my_device_session(text,text,text) from public, anon;
revoke all on function public.list_my_device_sessions() from public, anon;
revoke all on function public.revoke_my_other_device_sessions(text) from public, anon;
revoke all on function public.revoke_my_current_device_session(text) from public, anon;
grant execute on function public.register_my_device_session(text,text,text) to authenticated;
grant execute on function public.list_my_device_sessions() to authenticated;
grant execute on function public.revoke_my_other_device_sessions(text) to authenticated;
grant execute on function public.revoke_my_current_device_session(text) to authenticated;

-- Migration 0003 already drops the obsolete two-argument group RPC.
-- Keep the absence of that overload covered by the session_binding pgTAP test.

-- This helper is intentionally callable from authenticated RLS expressions,
-- but not from anon/PUBLIC. It returns only the caller's pairwise block state.
revoke all on function pearl_private.is_blocked_pair(uuid) from public, anon;
grant execute on function pearl_private.is_blocked_pair(uuid) to authenticated;

-- Trigger entry points are not application RPCs; remove their default PUBLIC
-- EXECUTE grants while preserving the trigger bindings themselves.
revoke all on function public.handle_new_auth_user() from public, anon, authenticated;
revoke all on function public.enforce_message_safety_limits() from public, anon, authenticated;
revoke all on function public.enforce_report_rate_limit() from public, anon, authenticated;
revoke all on function public.notify_conversation_members() from public, anon, authenticated;

-- 4) Gate helper SECURITY DEFINER functions that are called directly by RLS.
create or replace function public.has_admin_role(
  required_roles public.app_role[] default array['owner','admin','moderator','support']::public.app_role[]
)
returns boolean language sql stable security definer set search_path = '' as $$
  select pearl_private.current_pearl_session_is_active() and exists (
    select 1 from public.admin_roles ar
    where ar.user_id = (select auth.uid()) and ar.role = any(required_roles)
  );
$$;

create or replace function public.is_conversation_member(target_conversation uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select pearl_private.current_pearl_session_is_active() and exists (
    select 1 from public.conversation_members cm
    where cm.conversation_id = target_conversation and cm.user_id = (select auth.uid())
  );
$$;

create or replace function public.is_community_member(target_community uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select pearl_private.current_pearl_session_is_active() and exists (
    select 1 from public.community_members cm
    where cm.community_id = target_community and cm.user_id = (select auth.uid())
  );
$$;

create or replace function pearl_private.is_blocked_pair(target_user_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select pearl_private.current_pearl_session_is_active() and exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = auth.uid() and b.blocked_id = target_user_id)
       or (b.blocker_id = target_user_id and b.blocked_id = auth.uid())
  );
$$;

-- 5) Preserve existing SECURITY DEFINER bodies privately and expose guarded wrappers.
-- A wrapper checks the live Auth row AND the Pearl registry before the original
-- SECURITY DEFINER body is allowed to run. The private originals are not granted
-- to anon/authenticated and pearl_private is not an exposed PostgREST schema.

alter function public.create_direct_conversation(uuid) set schema pearl_private;
alter function pearl_private.create_direct_conversation(uuid) rename to create_direct_conversation_m12;
alter function public.create_group_conversation(text, uuid[], text) set schema pearl_private;
alter function pearl_private.create_group_conversation(text, uuid[], text) rename to create_group_conversation_m12;
alter function public.add_group_members(uuid, uuid[]) set schema pearl_private;
alter function pearl_private.add_group_members(uuid, uuid[]) rename to add_group_members_m12;
alter function public.remove_group_member(uuid, uuid) set schema pearl_private;
alter function pearl_private.remove_group_member(uuid, uuid) rename to remove_group_member_m12;
alter function public.update_group_details(uuid, text, text) set schema pearl_private;
alter function pearl_private.update_group_details(uuid, text, text) rename to update_group_details_m12;
alter function public.set_group_member_role(uuid, uuid, text) set schema pearl_private;
alter function pearl_private.set_group_member_role(uuid, uuid, text) rename to set_group_member_role_m12;
alter function public.mark_conversation_read(uuid) set schema pearl_private;
alter function pearl_private.mark_conversation_read(uuid) rename to mark_conversation_read_m12;
alter function public.block_user(uuid) set schema pearl_private;
alter function pearl_private.block_user(uuid) rename to block_user_m12;
alter function public.unblock_user(uuid) set schema pearl_private;
alter function pearl_private.unblock_user(uuid) rename to unblock_user_m12;
alter function public.list_blocked_users() set schema pearl_private;
alter function pearl_private.list_blocked_users() rename to list_blocked_users_m12;
alter function public.review_report(uuid, public.report_status) set schema pearl_private;
alter function pearl_private.review_report(uuid, public.report_status) rename to review_report_m12;
alter function public.set_my_presence(boolean) set schema pearl_private;
alter function pearl_private.set_my_presence(boolean) rename to set_my_presence_m12;
alter function public.mark_notification_read(uuid) set schema pearl_private;
alter function pearl_private.mark_notification_read(uuid) rename to mark_notification_read_m12;
alter function public.mark_all_notifications_read() set schema pearl_private;
alter function pearl_private.mark_all_notifications_read() rename to mark_all_notifications_read_m12;
alter function public.edit_own_message(uuid, text) set schema pearl_private;
alter function pearl_private.edit_own_message(uuid, text) rename to edit_own_message_m12;
alter function public.delete_own_message(uuid) set schema pearl_private;
alter function pearl_private.delete_own_message(uuid) rename to delete_own_message_m12;
alter function public.invite_group_member(uuid, uuid) set schema pearl_private;
alter function pearl_private.invite_group_member(uuid, uuid) rename to invite_group_member_m12;
alter function public.respond_group_invitation(uuid, boolean) set schema pearl_private;
alter function pearl_private.respond_group_invitation(uuid, boolean) rename to respond_group_invitation_m12;
alter function public.revoke_group_invitation(uuid) set schema pearl_private;
alter function pearl_private.revoke_group_invitation(uuid) rename to revoke_group_invitation_m12;
alter function public.transfer_group_ownership(uuid, uuid) set schema pearl_private;
alter function pearl_private.transfer_group_ownership(uuid, uuid) rename to transfer_group_ownership_m12;

revoke all on function pearl_private.create_direct_conversation_m12(uuid) from public, anon, authenticated;
revoke all on function pearl_private.create_group_conversation_m12(text, uuid[], text) from public, anon, authenticated;
revoke all on function pearl_private.add_group_members_m12(uuid, uuid[]) from public, anon, authenticated;
revoke all on function pearl_private.remove_group_member_m12(uuid, uuid) from public, anon, authenticated;
revoke all on function pearl_private.update_group_details_m12(uuid, text, text) from public, anon, authenticated;
revoke all on function pearl_private.set_group_member_role_m12(uuid, uuid, text) from public, anon, authenticated;
revoke all on function pearl_private.mark_conversation_read_m12(uuid) from public, anon, authenticated;
revoke all on function pearl_private.block_user_m12(uuid) from public, anon, authenticated;
revoke all on function pearl_private.unblock_user_m12(uuid) from public, anon, authenticated;
revoke all on function pearl_private.list_blocked_users_m12() from public, anon, authenticated;
revoke all on function pearl_private.review_report_m12(uuid, public.report_status) from public, anon, authenticated;
revoke all on function pearl_private.set_my_presence_m12(boolean) from public, anon, authenticated;
revoke all on function pearl_private.mark_notification_read_m12(uuid) from public, anon, authenticated;
revoke all on function pearl_private.mark_all_notifications_read_m12() from public, anon, authenticated;
revoke all on function pearl_private.edit_own_message_m12(uuid, text) from public, anon, authenticated;
revoke all on function pearl_private.delete_own_message_m12(uuid) from public, anon, authenticated;
revoke all on function pearl_private.invite_group_member_m12(uuid, uuid) from public, anon, authenticated;
revoke all on function pearl_private.respond_group_invitation_m12(uuid, boolean) from public, anon, authenticated;
revoke all on function pearl_private.revoke_group_invitation_m12(uuid) from public, anon, authenticated;
revoke all on function pearl_private.transfer_group_ownership_m12(uuid, uuid) from public, anon, authenticated;

create function public.create_direct_conversation(target_user_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  return pearl_private.create_direct_conversation_m12(target_user_id);
end; $$;
create function public.create_group_conversation(group_title text, participant_ids uuid[], group_description text default '')
returns uuid language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  return pearl_private.create_group_conversation_m12(group_title, participant_ids, group_description);
end; $$;
create function public.add_group_members(target_conversation_id uuid, participant_ids uuid[])
returns integer language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  return pearl_private.add_group_members_m12(target_conversation_id, participant_ids);
end; $$;
create function public.remove_group_member(target_conversation_id uuid, target_user_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.remove_group_member_m12(target_conversation_id, target_user_id);
end; $$;
create function public.update_group_details(target_conversation_id uuid, new_title text, new_description text)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.update_group_details_m12(target_conversation_id, new_title, new_description);
end; $$;
create function public.set_group_member_role(target_conversation_id uuid, target_user_id uuid, new_role text)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.set_group_member_role_m12(target_conversation_id, target_user_id, new_role);
end; $$;
create function public.mark_conversation_read(target_conversation_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  return pearl_private.mark_conversation_read_m12(target_conversation_id);
end; $$;
create function public.block_user(target_user_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.block_user_m12(target_user_id);
end; $$;
create function public.unblock_user(target_user_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.unblock_user_m12(target_user_id);
end; $$;
create function public.list_blocked_users()
returns table(blocked_id uuid, display_name text, username text, blocked_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  return query select * from pearl_private.list_blocked_users_m12();
end; $$;
create function public.review_report(target_report_id uuid, new_status public.report_status)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.review_report_m12(target_report_id, new_status);
end; $$;
create function public.set_my_presence(online boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.set_my_presence_m12(online);
end; $$;
create function public.mark_notification_read(target_notification_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.mark_notification_read_m12(target_notification_id);
end; $$;
create function public.mark_all_notifications_read()
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.mark_all_notifications_read_m12();
end; $$;
create function public.edit_own_message(target_message_id uuid, replacement_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.edit_own_message_m12(target_message_id, replacement_body);
end; $$;
create function public.delete_own_message(target_message_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.delete_own_message_m12(target_message_id);
end; $$;
create function public.invite_group_member(target_conversation_id uuid, target_user_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  return pearl_private.invite_group_member_m12(target_conversation_id, target_user_id);
end; $$;
create function public.respond_group_invitation(target_invitation_id uuid, accept_invitation boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.respond_group_invitation_m12(target_invitation_id, accept_invitation);
end; $$;
create function public.revoke_group_invitation(target_invitation_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.revoke_group_invitation_m12(target_invitation_id);
end; $$;
create function public.transfer_group_ownership(target_conversation_id uuid, new_owner_user_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin perform pearl_private.assert_current_pearl_session();
  perform pearl_private.transfer_group_ownership_m12(target_conversation_id, new_owner_user_id);
end; $$;

-- CREATE FUNCTION grants EXECUTE to PUBLIC by default. Explicitly close that
-- default for every client-facing wrapper; only authenticated may call them.
do $$
declare
  f record;
begin
  for f in
    select p.oid::regprocedure as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = any(array[
        'create_direct_conversation', 'create_group_conversation',
        'add_group_members', 'remove_group_member', 'update_group_details',
        'set_group_member_role', 'mark_conversation_read', 'block_user',
        'unblock_user', 'list_blocked_users', 'review_report',
        'set_my_presence', 'mark_notification_read', 'mark_all_notifications_read',
        'edit_own_message', 'delete_own_message', 'invite_group_member',
        'respond_group_invitation', 'revoke_group_invitation', 'transfer_group_ownership'
      ])
  loop
    execute format('revoke all on function %s from public, anon', f.signature);
    execute format('grant execute on function %s to authenticated', f.signature);
  end loop;
end;
$$;

-- 6) Bind push tokens to Auth sessions too. Old unbound token rows stop dispatching.
alter table public.device_push_tokens add column if not exists auth_session_id uuid;
do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.device_push_tokens'::regclass
      and contype = 'u'
      and pg_get_constraintdef(oid) like 'UNIQUE (user_id, device_id)%'
  loop
    execute format('alter table public.device_push_tokens drop constraint %I', c.conname);
  end loop;
end;
$$;
create unique index if not exists device_push_tokens_user_session_device_uidx
  on public.device_push_tokens(user_id, auth_session_id, device_id)
  where auth_session_id is not null;

create or replace function public.register_my_push_token(
  p_device_id text, p_platform text, p_token text
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_session_id uuid := pearl_private.current_auth_session_id();
begin
  perform pearl_private.assert_current_pearl_session();
  if p_device_id is null or char_length(p_device_id) not between 16 and 100 then
    raise exception 'Invalid device identifier';
  end if;
  if p_platform not in ('android','ios') then raise exception 'Unsupported platform'; end if;
  if p_token is null or char_length(p_token) not between 20 and 4096 then
    raise exception 'Invalid push token';
  end if;
  -- A token is a single-device endpoint. Move it to the newly authenticated
  -- session on this installation rather than leaving the old row active.
  delete from public.device_push_tokens where token = p_token;
  delete from public.device_push_tokens
   where user_id = v_uid and device_id = p_device_id
     and auth_session_id is distinct from v_session_id;
  insert into public.device_push_tokens(user_id, auth_session_id, device_id, platform, token)
  values (v_uid, v_session_id, p_device_id, p_platform, p_token)
  on conflict (user_id, auth_session_id, device_id) where auth_session_id is not null
  do update set
    platform = excluded.platform,
    token = excluded.token,
    updated_at = now(),
    last_seen_at = now(),
    disabled_at = null;
end;
$$;

alter function public.unregister_my_push_device(text) set schema pearl_private;
alter function pearl_private.unregister_my_push_device(text) rename to unregister_my_push_device_m12;
revoke all on function pearl_private.unregister_my_push_device_m12(text) from public, anon, authenticated;
create function public.unregister_my_push_device(p_device_id text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform pearl_private.assert_current_pearl_session();
  update public.device_push_tokens
     set disabled_at = now(), updated_at = now()
   where user_id = auth.uid()
     and auth_session_id = pearl_private.current_auth_session_id()
     and device_id = p_device_id
     and disabled_at is null;
end;
$$;

create or replace function public.list_active_push_tokens(target_user_id uuid)
returns table(id uuid, token text)
language sql
stable
security definer
set search_path = ''
as $$
  select d.id, d.token
  from public.device_push_tokens d
  join auth.sessions s
    on s.id = d.auth_session_id and s.user_id = d.user_id
  join public.device_sessions ds
    on ds.auth_session_id = d.auth_session_id
   and ds.user_id = d.user_id
   and ds.revoked_at is null
  where d.user_id = target_user_id
    and d.disabled_at is null;
$$;
revoke all on function public.list_active_push_tokens(uuid) from public, anon, authenticated;
grant execute on function public.list_active_push_tokens(uuid) to service_role;

revoke all on function public.register_my_push_token(text,text,text) from public, anon;
revoke all on function public.unregister_my_push_device(text) from public, anon;
grant execute on function public.register_my_push_token(text,text,text) to authenticated;
grant execute on function public.unregister_my_push_device(text) to authenticated;

-- 7) A restrictive policy composes with existing permissive policies using AND.
-- It also blocks direct table reads/writes; SECURITY DEFINER RPCs are guarded
-- separately by the wrappers above.
do $$
declare table_name text;
begin
  foreach table_name in array array[
    'profiles', 'admin_roles', 'conversations', 'conversation_members', 'messages',
    'communities', 'community_members', 'reports', 'admin_audit_logs',
    'message_receipts', 'user_blocks', 'notifications', 'notification_preferences',
    'user_presence', 'group_invitations', 'device_sessions', 'device_push_tokens'
  ] loop
    execute format('drop policy if exists pearl_require_active_session on public.%I', table_name);
    execute format(
      'create policy pearl_require_active_session on public.%I as restrictive for all to authenticated using ((select pearl_private.current_pearl_session_is_active())) with check ((select pearl_private.current_pearl_session_is_active()))',
      table_name
    );
  end loop;
end;
$$;

-- Fresh Storage API operations require an active Auth+Pearl session.
-- Previously issued signed URLs remain bearer URLs until their own expiry.
drop policy if exists pearl_require_active_session on storage.objects;
create policy pearl_require_active_session on storage.objects
  as restrictive for all to authenticated
  using ((select pearl_private.current_pearl_session_is_active()))
  with check ((select pearl_private.current_pearl_session_is_active()));

-- Private typing Broadcast: keep topic access limited to active members.
create or replace function pearl_private.can_access_typing_topic()
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  topic_value text := realtime.topic();
  conversation_value uuid;
begin
  if not pearl_private.current_pearl_session_is_active() then return false; end if;
  if topic_value is null or topic_value !~ '^typing:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    return false;
  end if;
  begin
    conversation_value := substring(topic_value from 8)::uuid;
  exception when invalid_text_representation then
    return false;
  end;
  return public.is_conversation_member(conversation_value);
end;
$$;
revoke all on function pearl_private.can_access_typing_topic() from public, anon;
grant execute on function pearl_private.can_access_typing_topic() to authenticated;

-- A permissive policy is required in addition to a restrictive policy.
-- Only authenticated members of a typing:<conversation UUID> topic may use it.
drop policy if exists pearl_typing_member_access on realtime.messages;
create policy pearl_typing_member_access on realtime.messages
  as permissive for all to authenticated
  using (pearl_private.can_access_typing_topic())
  with check (pearl_private.can_access_typing_topic());

drop policy if exists pearl_typing_active_session_gate on realtime.messages;
create policy pearl_typing_active_session_gate on realtime.messages
  as restrictive for all to authenticated
  using ((select pearl_private.current_pearl_session_is_active()))
  with check ((select pearl_private.current_pearl_session_is_active()));

comment on function pearl_private.current_pearl_session_is_active() is
  'True only when the signed JWT session_id exists in auth.sessions for auth.uid() and has an unrevoked public.device_sessions row.';


notify pgrst, 'reload schema';
