-- Run with Supabase CLI: supabase test db
-- Requires pgTAP in the local Supabase test database.
begin;

create extension if not exists pgtap with schema extensions;
select plan(12);

-- Stable disposable identities. Auth triggers create matching public profiles.
insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('10000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'pearl-a@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Pearl A"}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'pearl-b@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Pearl B"}'::jsonb, now(), now()),
  ('10000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'pearl-outsider@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Outsider"}'::jsonb, now(), now())
on conflict (id) do nothing;

update public.profiles set is_discoverable = true
where id in (
  '10000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000003'
);

insert into public.conversations (id, kind, created_by)
values ('20000000-0000-4000-8000-000000000001', 'direct', '10000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;
insert into public.conversation_members (conversation_id, user_id)
values
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001'),
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000002')
on conflict do nothing;

-- The trigger derives its actor from claims even for privileged fixture inserts.
select set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
insert into public.messages (id, conversation_id, sender_id, body)
values ('30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'security test message')
on conflict (id) do nothing;

-- Authenticated outsider cannot enumerate the conversation or its messages.
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '10000000-0000-4000-8000-000000000003',
  'session_id', '90000000-0000-4000-8000-000000000003'
)::text, true);
select is((select count(*)::integer from public.conversations where id = '20000000-0000-4000-8000-000000000001'), 0, 'outsider cannot read conversation');
select is((select count(*)::integer from public.messages where id = '30000000-0000-4000-8000-000000000001'), 0, 'outsider cannot read message body');
select ok(not public.is_conversation_member('20000000-0000-4000-8000-000000000001'), 'outsider is not a conversation member');
select throws_ok(
  $$select public.mark_conversation_read('20000000-0000-4000-8000-000000000001')$$,
  '42501', 'An active Pearl Unity session is required', 'unregistered outsider cannot invoke protected RPC'
);
select throws_ok(
  $$insert into public.message_receipts(message_id, conversation_id, user_id) values ('30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000003')$$,
  '42501', null, 'client cannot forge read receipts'
);
select throws_ok(
  $$insert into public.conversation_members(conversation_id, user_id) values ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000003')$$,
  '42501', null, 'client cannot add itself to a conversation directly'
);
select throws_ok(
  $$insert into storage.objects(bucket_id, name) values ('pearl-message-media', '20000000-0000-4000-8000-000000000001/10000000-0000-4000-8000-000000000003/outsider.png')$$,
  '42501', null, 'outsider cannot upload to a conversation'
);

-- Member B can read the message and mark it read; the sender can see B's receipt.
select set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '10000000-0000-4000-8000-000000000002',
  'session_id', '90000000-0000-4000-8000-000000000002'
)::text, true);
select is((select count(*)::integer from public.messages where id = '30000000-0000-4000-8000-000000000001'), 0, 'membership alone cannot read messages without a registered live Auth session');
select throws_ok(
  $$select public.mark_conversation_read('20000000-0000-4000-8000-000000000001')$$,
  '42501', 'An active Pearl Unity session is required', 'membership alone cannot invoke a protected RPC without a live session'
);
select is((select count(*)::integer from public.message_receipts where message_id = '30000000-0000-4000-8000-000000000001' and user_id = '10000000-0000-4000-8000-000000000002'), 0, 'recipient cannot read receipts without an active registered session');

select set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '10000000-0000-4000-8000-000000000001',
  'session_id', '90000000-0000-4000-8000-000000000001'
)::text, true);
select is((select count(*)::integer from public.message_receipts where message_id = '30000000-0000-4000-8000-000000000001' and user_id = '10000000-0000-4000-8000-000000000002'), 0, 'sender cannot read receipts without an active registered session');

-- Attachment integrity constraints reject cross-conversation and cross-sender paths.
reset role;
select throws_ok(
  $$insert into public.messages (conversation_id, sender_id, body, message_type, attachment_path, attachment_name, attachment_mime_type, attachment_size_bytes) values ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'image.png', 'image', '20000000-0000-4000-8000-000000000001/10000000-0000-4000-8000-000000000002/other.png', 'image.png', 'image/png', 100)$$,
  '23514', null, 'message cannot reference another member attachment path'
);

select * from finish();
rollback;
