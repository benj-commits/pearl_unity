-- Enforce attachment ownership and metadata integrity at the database boundary.
-- Apply after 0004_media_and_read_receipts.sql.

alter table public.messages
  add constraint messages_attachment_owner_path_check
  check (
    message_type = 'text'
    or (
      attachment_path is not null
      and split_part(attachment_path, '/', 1) = conversation_id::text
      and split_part(attachment_path, '/', 2) = sender_id::text
      and split_part(attachment_path, '/', 3) <> ''
      and split_part(attachment_path, '/', 4) = ''
      and (char_length(attachment_path) - char_length(replace(attachment_path, '/', ''))) = 2
    )
  );

alter table public.messages
  add constraint messages_attachment_metadata_check
  check (
    (message_type = 'text'
      and attachment_name is null
      and attachment_mime_type is null
      and attachment_size_bytes is null
      and duration_ms is null)
    or
    (message_type in ('image', 'file')
      and attachment_name is not null
      and char_length(attachment_name) between 1 and 255
      and attachment_mime_type is not null
      and char_length(attachment_mime_type) between 3 and 127
      and attachment_size_bytes is not null
      and attachment_size_bytes between 1 and 15728640
      and duration_ms is null)
    or
    (message_type = 'voice'
      and attachment_name is not null
      and char_length(attachment_name) between 1 and 255
      and attachment_mime_type is not null
      and char_length(attachment_mime_type) between 3 and 127
      and attachment_size_bytes is not null
      and attachment_size_bytes between 1 and 15728640
      and duration_ms is not null
      and duration_ms between 1 and 300000)
  );

comment on constraint messages_attachment_owner_path_check on public.messages is
  'Attachment objects must be stored under this conversation and the authenticated message sender UUID.';
comment on constraint messages_attachment_metadata_check on public.messages is
  'Text messages cannot carry attachment metadata; media messages require bounded metadata.';
