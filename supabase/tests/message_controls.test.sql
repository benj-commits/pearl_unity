-- Run with `supabase test db` after migrations 0001-0012. This suite verifies fail-closed behaviour without a live Auth session; valid-session message control flows are covered by local Auth integration.
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('18000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'msg-owner@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Message Owner"}'::jsonb, now(), now()),
  ('18000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'msg-peer@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Message Peer"}'::jsonb, now(), now())
on conflict (id) do nothing;
insert into public.conversations(id, kind, created_by)
values ('28000000-0000-4000-8000-000000000001', 'direct', '18000000-0000-4000-8000-000000000001') on conflict do nothing;
insert into public.conversation_members(conversation_id, user_id) values
('28000000-0000-4000-8000-000000000001','18000000-0000-4000-8000-000000000001'),
('28000000-0000-4000-8000-000000000001','18000000-0000-4000-8000-000000000002') on conflict do nothing;
-- The trigger requires an actor even for privileged fixture inserts; set each
-- synthetic actor before seeding that sender's row.
select set_config('request.jwt.claim.sub', '18000000-0000-4000-8000-000000000001', true);
insert into public.messages(id, conversation_id, sender_id, body, message_type)
values ('38000000-0000-4000-8000-000000000001','28000000-0000-4000-8000-000000000001','18000000-0000-4000-8000-000000000001','Original text','text');
select set_config('request.jwt.claim.sub', '18000000-0000-4000-8000-000000000002', true);
insert into public.messages(id, conversation_id, sender_id, body, message_type)
values ('38000000-0000-4000-8000-000000000002','28000000-0000-4000-8000-000000000001','18000000-0000-4000-8000-000000000002','Peer text','text');

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '18000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','18000000-0000-4000-8000-000000000001','session_id','98000000-0000-4000-8000-000000000001')::text, true);
select throws_ok($$select public.edit_own_message('38000000-0000-4000-8000-000000000001','Updated text')$$, '42501', 'An active Pearl Unity session is required', 'author without a live registered session cannot edit');
reset role;
select is((select count(*)::integer from public.messages where id='38000000-0000-4000-8000-000000000001' and body='Original text'), 1, 'message body remains unchanged');
select ok((select edited_at is null from public.messages where id = '38000000-0000-4000-8000-000000000001'), 'edit timestamp remains unset');
set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '18000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','18000000-0000-4000-8000-000000000001','session_id','98000000-0000-4000-8000-000000000001')::text, true);
select throws_ok($$select public.edit_own_message('38000000-0000-4000-8000-000000000002','Tampered')$$, '42501', 'An active Pearl Unity session is required', 'session gate runs before message ownership logic');
select throws_ok($$select public.delete_own_message('38000000-0000-4000-8000-000000000001')$$, '42501', 'An active Pearl Unity session is required', 'author without a live registered session cannot delete');
reset role;
select is((select count(*)::integer from public.messages where id='38000000-0000-4000-8000-000000000001' and body='Original text' and deleted_at is null), 1, 'message remains unchanged and undeleted');
reset role;
select * from finish();
rollback;
