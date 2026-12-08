/* Admin AAL2 implementation. */
-- Run with `supabase test db` after migrations 0001-0013. Synthetic claims have no Auth session row; this suite checks fail-closed gates, while valid-session flows are covered by session_binding.local.mjs.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('11000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'safety-a@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Safety A"}'::jsonb, now(), now()),
  ('11000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'safety-b@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Safety B"}'::jsonb, now(), now()),
  ('11000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'safety-mod@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Safety Moderator"}'::jsonb, now(), now())
on conflict (id) do nothing;
update public.profiles set is_discoverable = true where id in (
  '11000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000002'
);
insert into public.admin_roles(user_id, role) values ('11000000-0000-4000-8000-000000000003', 'moderator') on conflict (user_id) do update set role = excluded.role;
insert into public.conversations (id, kind, created_by)
values ('21000000-0000-4000-8000-000000000001', 'direct', '11000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;
insert into public.conversation_members (conversation_id, user_id) values
  ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001'),
  ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000002')
on conflict do nothing;

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '11000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','11000000-0000-4000-8000-000000000001','session_id','91000000-0000-4000-8000-000000000001')::text, true);
select throws_ok($$select public.block_user('11000000-0000-4000-8000-000000000002')$$, '42501', 'An active Pearl Unity session is required', 'blocking RPC fails closed without a registered live session');
select throws_ok($$select * from public.list_blocked_users()$$, '42501', 'An active Pearl Unity session is required', 'blocked-users RPC requires an active session');
select throws_ok(
  $$insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'blocked send')$$,
  '42501', null, 'message insert is denied without an active session before block logic runs'
);
select throws_ok(
  $$select public.create_direct_conversation('11000000-0000-4000-8000-000000000002')$$,
  '42501', 'An active Pearl Unity session is required', 'direct conversation RPC fails closed without an active session'
);
select throws_ok($$select public.unblock_user('11000000-0000-4000-8000-000000000002')$$, '42501', 'An active Pearl Unity session is required', 'unblock RPC fails closed without an active session');
select throws_ok(
  $$insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'message after unblock')$$,
  '42501', null, 'message insert remains denied after failed unblock'
);
select throws_ok($$do $body$ begin for i in 1..5 loop insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'rate test ' || i); end loop; end $body$$, '42501', null, 'bulk message writes fail closed without active session');
select throws_ok(
  $$insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'rate limit test')$$,
  '42501', null, 'message write remains blocked before throttle logic'
);

insert into public.reports(reporter_id, target_type, target_id, reason)
values ('11000000-0000-4000-8000-000000000001', 'profile', '11000000-0000-4000-8000-000000000002', 'Safety test report');
select throws_ok($$select public.review_report((select id from public.reports where reason = 'Safety test report'), 'resolved')$$, '42501', 'Admin AAL2 and an active Pearl Unity session are required', 'ordinary unregistered user cannot review reports');
select set_config('request.jwt.claim.sub', '11000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','11000000-0000-4000-8000-000000000003','session_id','91000000-0000-4000-8000-000000000003')::text, true);
select throws_ok($$select public.review_report((select id from public.reports where reason = 'Safety test report'), 'resolved')$$, '42501', 'Admin AAL2 and an active Pearl Unity session are required', 'moderator role does not bypass AAL2 and Auth-session gates');
select is((select count(*)::integer from public.reports where reason='Safety test report' and status::text='resolved'), 0, 'report remains unresolved');
reset role;
select is((select count(*)::integer from public.admin_audit_logs where action = 'report_status_updated'), 0, 'no report audit event is written without an active session');
select * from finish();
rollback;-- Run with `supabase test db` after migrations 0001-0012. Synthetic claims have no Auth session row; this suite checks fail-closed gates, while valid-session flows are covered by session_binding.local.mjs.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('11000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'safety-a@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Safety A"}'::jsonb, now(), now()),
  ('11000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'safety-b@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Safety B"}'::jsonb, now(), now()),
  ('11000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'safety-mod@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Safety Moderator"}'::jsonb, now(), now())
on conflict (id) do nothing;
update public.profiles set is_discoverable = true where id in (
  '11000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000002'
);
insert into public.admin_roles(user_id, role) values ('11000000-0000-4000-8000-000000000003', 'moderator') on conflict (user_id) do update set role = excluded.role;
insert into public.conversations (id, kind, created_by)
values ('21000000-0000-4000-8000-000000000001', 'direct', '11000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;
insert into public.conversation_members (conversation_id, user_id) values
  ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001'),
  ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000002')
on conflict do nothing;

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '11000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','11000000-0000-4000-8000-000000000001','session_id','91000000-0000-4000-8000-000000000001')::text, true);
select throws_ok($$select public.block_user('11000000-0000-4000-8000-000000000002')$$, '42501', 'An active Pearl Unity session is required', 'blocking RPC fails closed without a registered live session');
select throws_ok($$select * from public.list_blocked_users()$$, '42501', 'An active Pearl Unity session is required', 'blocked-users RPC requires an active session');
select throws_ok(
  $$insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'blocked send')$$,
  '42501', null, 'message insert is denied without an active session before block logic runs'
);
select throws_ok(
  $$select public.create_direct_conversation('11000000-0000-4000-8000-000000000002')$$,
  '42501', 'An active Pearl Unity session is required', 'direct conversation RPC fails closed without an active session'
);
select throws_ok($$select public.unblock_user('11000000-0000-4000-8000-000000000002')$$, '42501', 'An active Pearl Unity session is required', 'unblock RPC fails closed without an active session');
select throws_ok(
  $$insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'message after unblock')$$,
  '42501', null, 'message insert remains denied after failed unblock'
);
select throws_ok($$do $body$ begin for i in 1..5 loop insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'rate test ' || i); end loop; end $body$$, '42501', null, 'bulk message writes fail closed without active session');
select throws_ok(
  $$insert into public.messages(conversation_id, sender_id, body) values ('21000000-0000-4000-8000-000000000001', '11000000-0000-4000-8000-000000000001', 'rate limit test')$$,
  '42501', null, 'message write remains blocked before throttle logic'
);

insert into public.reports(reporter_id, target_type, target_id, reason)
values ('11000000-0000-4000-8000-000000000001', 'profile', '11000000-0000-4000-8000-000000000002', 'Safety test report');
select throws_ok($$select public.review_report((select id from public.reports where reason = 'Safety test report'), 'resolved')$$, '42501', 'An active Pearl Unity session is required', 'ordinary unregistered user cannot review reports');
select set_config('request.jwt.claim.sub', '11000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','11000000-0000-4000-8000-000000000003','session_id','91000000-0000-4000-8000-000000000003')::text, true);
select throws_ok($$select public.review_report((select id from public.reports where reason = 'Safety test report'), 'resolved')$$, '42501', 'An active Pearl Unity session is required', 'moderator role does not bypass Auth-session gate');
select is((select count(*)::integer from public.reports where reason='Safety test report' and status::text='resolved'), 0, 'report remains unresolved');
reset role;
select is((select count(*)::integer from public.admin_audit_logs where action = 'report_status_updated'), 0, 'no report audit event is written without an active session');
select * from finish();
rollback;
