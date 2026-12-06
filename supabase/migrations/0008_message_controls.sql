-- Message edit/delete controls. All mutations go through owner-checked RPCs.
alter table public.messages
  add column if not exists deleted_at timestamptz,
  add column if not exists deleted_by uuid references auth.users(id) on delete set null;

create index if not exists messages_conversation_recent_idx
  on public.messages (conversation_id, created_at desc);

-- Clients cannot update message rows directly; the RPCs validate authorship and time limits.
drop policy if exists message_update_sender on public.messages;
revoke update on public.messages from authenticated;

create or replace function public.edit_own_message(
  target_message_id uuid,
  replacement_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  target public.messages%rowtype;
  cleaned text := trim(coalesce(replacement_body, ''));
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if char_length(cleaned) < 1 or char_length(cleaned) > 10000 then
    raise exception 'Message must contain between 1 and 10000 characters';
  end if;
  select * into target from public.messages where id = target_message_id for update;
  if not found or target.sender_id <> actor_id then raise exception 'Message not found or not yours'; end if;
  if target.deleted_at is not null then raise exception 'Deleted messages cannot be edited'; end if;
  if target.message_type <> 'text' then raise exception 'Only text messages can be edited'; end if;
  if target.created_at < now() - interval '15 minutes' then raise exception 'Messages can only be edited within 15 minutes'; end if;
  if not public.is_conversation_member(target.conversation_id) then raise exception 'Conversation membership required'; end if;
  update public.messages set body = cleaned, edited_at = now() where id = target_message_id;
end;
$$;

create or replace function public.delete_own_message(target_message_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  target public.messages%rowtype;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  select * into target from public.messages where id = target_message_id for update;
  if not found or target.sender_id <> actor_id then raise exception 'Message not found or not yours'; end if;
  if target.deleted_at is not null then return; end if;
  if target.created_at < now() - interval '24 hours' then raise exception 'Messages can only be deleted within 24 hours'; end if;
  if not public.is_conversation_member(target.conversation_id) then raise exception 'Conversation membership required'; end if;
  update public.messages set
    body = 'This message was deleted',
    message_type = 'text',
    deleted_at = now(),
    deleted_by = actor_id,
    attachment_path = null,
    attachment_name = null,
    attachment_mime_type = null,
    attachment_size_bytes = null,
    duration_ms = null
  where id = target_message_id;
end;
$$;

revoke all on function public.edit_own_message(uuid, text) from public;
revoke all on function public.delete_own_message(uuid) from public;
grant execute on function public.edit_own_message(uuid, text) to authenticated;
grant execute on function public.delete_own_message(uuid) to authenticated;

comment on column public.messages.deleted_at is 'Soft-delete timestamp; message tombstone remains in conversation history.';
