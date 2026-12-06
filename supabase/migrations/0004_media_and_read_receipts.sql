-- Pearl Unity private media attachments, voice notes and read receipts.
-- Apply after 0001_core.sql, 0002_messaging.sql and 0003_group_messaging.sql.

alter table public.messages
  add column if not exists message_type text not null default 'text',
  add column if not exists attachment_path text,
  add column if not exists attachment_name text,
  add column if not exists attachment_mime_type text,
  add column if not exists attachment_size_bytes bigint,
  add column if not exists duration_ms integer;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'messages_message_type_check'
      and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages add constraint messages_message_type_check
      check (message_type in ('text', 'image', 'file', 'voice'));
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'messages_attachment_shape_check'
      and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages add constraint messages_attachment_shape_check
      check (
        (message_type = 'text' and attachment_path is null)
        or
        (message_type in ('image', 'file', 'voice') and attachment_path is not null)
      );
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'messages_attachment_size_check'
      and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages add constraint messages_attachment_size_check
      check (attachment_size_bytes is null or attachment_size_bytes between 1 and 15728640);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'messages_voice_duration_check'
      and conrelid = 'public.messages'::regclass
  ) then
    alter table public.messages add constraint messages_voice_duration_check
      check (duration_ms is null or duration_ms between 1 and 300000);
  end if;
end $$;

create table if not exists public.message_receipts (
  message_id uuid not null references public.messages(id) on delete cascade,
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  delivered_at timestamptz not null default now(),
  read_at timestamptz,
  primary key (message_id, user_id)
);

create index if not exists message_receipts_conversation_idx
  on public.message_receipts (conversation_id, message_id);

alter table public.message_receipts enable row level security;

-- A user can see their own receipt rows; a sender can see receipts for their messages.
create policy "receipt_select_member_or_sender"
on public.message_receipts for select to authenticated
using (
  public.is_conversation_member(conversation_id)
  and (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.messages m
      where m.id = message_id
        and m.conversation_id = message_receipts.conversation_id
        and m.sender_id = (select auth.uid())
    )
  )
);

-- Clients cannot forge receipts for other users. Receipt writes are performed by the RPC below.
revoke insert, update, delete on public.message_receipts from authenticated;
grant select on public.message_receipts to authenticated;

create or replace function public.mark_conversation_read(target_conversation_id uuid)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  changed_count integer := 0;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if not public.is_conversation_member(target_conversation_id) then
    raise exception 'Conversation membership required';
  end if;

  insert into public.message_receipts as existing_receipt (
    message_id, conversation_id, user_id, delivered_at, read_at
  )
  select m.id, m.conversation_id, actor_id, now(), now()
  from public.messages m
  where m.conversation_id = target_conversation_id
    and m.sender_id <> actor_id
  on conflict (message_id, user_id) do update
    set delivered_at = coalesce(existing_receipt.delivered_at, excluded.delivered_at),
        read_at = coalesce(existing_receipt.read_at, excluded.read_at)
    where existing_receipt.read_at is null;

  get diagnostics changed_count = row_count;
  return changed_count;
end;
$$;

revoke all on function public.mark_conversation_read(uuid) from public;
grant execute on function public.mark_conversation_read(uuid) to authenticated;

-- Private bucket. Object paths must begin with the conversation UUID.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'pearl-message-media',
  'pearl-message-media',
  false,
  15728640,
  array[
    'image/jpeg', 'image/png', 'image/webp', 'image/gif',
    'audio/aac', 'audio/mp4', 'audio/mpeg', 'audio/ogg', 'audio/webm', 'video/mp4',
    'application/pdf', 'text/plain', 'text/csv', 'application/msword',
    'application/zip', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation'
  ]
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "conversation_members_read_message_media"
on storage.objects for select to authenticated
using (
  bucket_id = 'pearl-message-media'
  and exists (
    select 1 from public.conversations c
    where c.id::text = (storage.foldername(name))[1]
      and public.is_conversation_member(c.id)
  )
);

create policy "conversation_members_upload_message_media"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'pearl-message-media'
  and exists (
    select 1 from public.conversations c
    where c.id::text = (storage.foldername(name))[1]
      and public.is_conversation_member(c.id)
  )
  and (storage.foldername(name))[2] = (select auth.uid())::text
);

-- Receipt changes are streamed only to conversation members under the table's RLS policy.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'message_receipts'
  ) then
    alter publication supabase_realtime add table public.message_receipts;
  end if;
end $$;

comment on table public.message_receipts is
  'Per-recipient delivery/read state. Receipt visibility is restricted to the recipient and message sender.';
comment on column public.messages.attachment_path is
  'Private Storage object path; clients must request a short-lived signed URL.';
