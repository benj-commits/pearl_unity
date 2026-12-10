-- Server-owned timestamps and insert columns close timestamp-spoofing paths.
-- Apply as migration 0014 after all prior migrations (including 0013 when present).

-- Clients may supply a stable message UUID for offline outbox idempotency, but
-- every other insertable column is limited to the actual message payload.
revoke insert on table public.messages from authenticated;
grant insert (
  id,
  conversation_id,
  sender_id,
  body,
  message_type,
  attachment_path,
  attachment_name,
  attachment_mime_type,
  attachment_size_bytes,
  duration_ms
) on table public.messages to authenticated;

-- Reports have server-generated IDs, status, timestamps, and review metadata.
revoke insert on table public.reports from authenticated;
grant insert (
  reporter_id,
  target_type,
  target_id,
  reason
) on table public.reports to authenticated;

-- Keep all mutation timestamps and tombstone/review metadata authoritative even
-- for privileged writers that explicitly include those columns in an INSERT.
-- The message timestamp is assigned after the per-user lock so it also anchors
-- rate-limit windows to the actual serialized insert attempt.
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

  new.created_at := clock_timestamp();
  new.edited_at := null;
  new.deleted_at := null;
  new.deleted_by := null;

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
      where m.sender_id = actor_id and m.created_at > clock_timestamp() - interval '10 seconds') >= 6
     or (select count(*) from public.messages m
         where m.sender_id = actor_id and m.created_at > clock_timestamp() - interval '1 minute') >= 40 then
    raise exception 'You are sending messages too quickly. Please wait a moment.';
  end if;
  return new;
end;
$$;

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

  new.created_at := clock_timestamp();
  new.status := 'open';
  new.reviewed_at := null;
  new.reviewed_by := null;

  if (select count(*) from public.reports r
      where r.reporter_id = actor_id and r.created_at > clock_timestamp() - interval '1 hour') >= 5 then
    raise exception 'You have reached the reporting limit. Please try again later.';
  end if;
  return new;
end;
$$;

comment on function public.enforce_message_safety_limits() is
  'Enforces direct-chat block rules, per-account message velocity limits, and server-owned message timestamps.';
comment on function public.enforce_report_rate_limit() is
  'Enforces per-account report velocity limits and server-owned report timestamps and review state.';
