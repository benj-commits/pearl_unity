-- Pearl Unity user safety: blocking, reporting guardrails and message abuse limits.
-- Apply after 0005_attachment_integrity.sql on a disposable development project first.

create table public.user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint user_blocks_no_self check (blocker_id <> blocked_id)
);

alter table public.user_blocks enable row level security;
create policy "user_blocks_select_own" on public.user_blocks
  for select to authenticated using (blocker_id = (select auth.uid()));
revoke insert, update, delete on public.user_blocks from authenticated;
grant select on public.user_blocks to authenticated;

create or replace function public.block_user(target_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare actor_id uuid := auth.uid();
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if target_user_id is null or target_user_id = actor_id then
    raise exception 'Choose another user to block';
  end if;
  if not exists (select 1 from auth.users u where u.id = target_user_id) then
    raise exception 'User not found';
  end if;
  insert into public.user_blocks(blocker_id, blocked_id)
  values (actor_id, target_user_id) on conflict do nothing;
end;
$$;

create or replace function public.unblock_user(target_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  delete from public.user_blocks
  where blocker_id = auth.uid() and blocked_id = target_user_id;
end;
$$;

create or replace function public.list_blocked_users()
returns table(blocked_id uuid, display_name text, username text, blocked_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select b.blocked_id, p.display_name, p.username, b.created_at
  from public.user_blocks b
  left join public.profiles p on p.id = b.blocked_id
  where b.blocker_id = auth.uid()
  order by b.created_at desc;
$$;

revoke all on function public.block_user(uuid) from public;
revoke all on function public.unblock_user(uuid) from public;
revoke all on function public.list_blocked_users() from public;
grant execute on function public.block_user(uuid) to authenticated;
grant execute on function public.unblock_user(uuid) to authenticated;
grant execute on function public.list_blocked_users() to authenticated;

-- SECURITY DEFINER helper lets Storage RLS detect reciprocal blocks without
-- exposing another user's private block list to the caller.
create schema if not exists pearl_private;
revoke all on schema pearl_private from public;
grant usage on schema pearl_private to authenticated;

create or replace function pearl_private.is_blocked_pair(target_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = auth.uid() and b.blocked_id = target_user_id)
       or (b.blocker_id = target_user_id and b.blocked_id = auth.uid())
  );
$$;
revoke all on function pearl_private.is_blocked_pair(uuid) from public;
grant execute on function pearl_private.is_blocked_pair(uuid) to authenticated;

-- Recreate the direct-conversation RPC with a mutual block check. Existing direct
-- conversations remain readable, but neither participant can send new messages
-- while either side has blocked the other.
create or replace function public.create_direct_conversation(target_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare actor_id uuid := auth.uid(); existing_id uuid; new_id uuid;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if target_user_id is null or target_user_id = actor_id then
    raise exception 'Choose another valid user';
  end if;
  if not exists (
    select 1 from public.profiles p where p.id = target_user_id and p.is_discoverable = true
  ) then raise exception 'User is not available for discovery'; end if;
  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = actor_id and b.blocked_id = target_user_id)
       or (b.blocker_id = target_user_id and b.blocked_id = actor_id)
  ) then raise exception 'This conversation is unavailable'; end if;

  select c.id into existing_id
  from public.conversations c
  where c.kind = 'direct'
    and exists (select 1 from public.conversation_members a where a.conversation_id = c.id and a.user_id = actor_id)
    and exists (select 1 from public.conversation_members b where b.conversation_id = c.id and b.user_id = target_user_id)
    and (select count(*) from public.conversation_members m where m.conversation_id = c.id) = 2
  limit 1;
  if existing_id is not null then return existing_id; end if;

  insert into public.conversations(kind, created_by) values ('direct', actor_id) returning id into new_id;
  insert into public.conversation_members(conversation_id, user_id)
  values (new_id, actor_id), (new_id, target_user_id);
  return new_id;
end;
$$;

-- Server-side message throttle. Advisory transaction locks serialize concurrent
-- sends by one account. Limits: max 6 messages per 10 seconds and 40 per minute.
create or replace function public.enforce_message_safety_limits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare actor_id uuid := auth.uid(); conv_kind public.conversation_kind; peer_id uuid;
begin
  if actor_id is null or new.sender_id <> actor_id then
    raise exception 'Authentication required';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(actor_id::text, 71931));

  select c.kind into conv_kind
  from public.conversations c where c.id = new.conversation_id;
  if conv_kind is null then raise exception 'Conversation unavailable'; end if;

  if conv_kind = 'direct' then
    select cm.user_id into peer_id
    from public.conversation_members cm
    where cm.conversation_id = new.conversation_id and cm.user_id <> actor_id
    limit 1;
    if peer_id is null or exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = actor_id and b.blocked_id = peer_id)
         or (b.blocker_id = peer_id and b.blocked_id = actor_id)
    ) then
      raise exception 'You cannot send messages in this conversation';
    end if;
  end if;

  if (select count(*) from public.messages m
      where m.sender_id = actor_id and m.created_at > now() - interval '10 seconds') >= 6
     or (select count(*) from public.messages m
         where m.sender_id = actor_id and m.created_at > now() - interval '1 minute') >= 40 then
    raise exception 'You are sending messages too quickly. Please wait a moment.';
  end if;
  return new;
end;
$$;

drop trigger if exists messages_safety_limits_before_insert on public.messages;
create trigger messages_safety_limits_before_insert
  before insert on public.messages
  for each row execute function public.enforce_message_safety_limits();

-- Prevent report flooding (maximum 5 reports per account per hour).
create or replace function public.enforce_report_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare actor_id uuid := auth.uid();
begin
  if actor_id is null or new.reporter_id <> actor_id then
    raise exception 'Authentication required';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(actor_id::text, 71932));
  if (select count(*) from public.reports r
      where r.reporter_id = actor_id and r.created_at > now() - interval '1 hour') >= 5 then
    raise exception 'You have reached the reporting limit. Please try again later.';
  end if;
  return new;
end;
$$;

drop trigger if exists reports_rate_limit_before_insert on public.reports;
create trigger reports_rate_limit_before_insert
  before insert on public.reports
  for each row execute function public.enforce_report_rate_limit();

-- Avoid surfacing blocked accounts in people search. The app also filters on
-- this RPC-backed relation, but server-side RLS remains the security boundary.
comment on table public.user_blocks is
  'Private user blocking relationships. A block is enforced by the message insert trigger and direct-chat creation RPC.';
comment on function public.enforce_message_safety_limits() is
  'Enforces direct-chat block rules and per-account message velocity limits at the database boundary.';

-- A blocked participant cannot upload new media into an existing direct chat.
drop policy if exists "conversation_members_upload_message_media" on storage.objects;
create policy "conversation_members_upload_message_media"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'pearl-message-media'
  and exists (
    select 1 from public.conversations c
    where c.id::text = (storage.foldername(name))[1]
      and public.is_conversation_member(c.id)
      and (
        c.kind = 'group'
        or not exists (
          select 1 from public.conversation_members peer
          where peer.conversation_id = c.id
            and peer.user_id <> (select auth.uid())
            and pearl_private.is_blocked_pair(peer.user_id)
        )
      )
  )
  and (storage.foldername(name))[2] = (select auth.uid())::text
);

-- Audited report moderation RPC. Moderators/admins may change report status;
-- ordinary clients cannot update reports directly through this function.
create or replace function public.review_report(
  target_report_id uuid,
  new_status public.report_status
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare actor_id uuid := auth.uid();
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if not public.has_admin_role(array['owner','admin','moderator']::public.app_role[]) then
    raise exception 'Moderator permission required';
  end if;
  if new_status not in ('reviewing', 'resolved', 'dismissed') then
    raise exception 'Invalid moderation status';
  end if;
  update public.reports
  set status = new_status,
      reviewed_at = now(),
      reviewed_by = actor_id
  where id = target_report_id;
  if not found then raise exception 'Report not found'; end if;

  insert into public.admin_audit_logs(actor_id, action, target_type, target_id, metadata)
  values (
    actor_id,
    'report_status_updated',
    'report',
    target_report_id::text,
    jsonb_build_object('status', new_status::text)
  );
end;
$$;
revoke all on function public.review_report(uuid, public.report_status) from public;
grant execute on function public.review_report(uuid, public.report_status) to authenticated;

-- All report status changes must pass through review_report so they are audited.
revoke update on public.reports from authenticated;
drop policy if exists "report_update_staff" on public.reports;
