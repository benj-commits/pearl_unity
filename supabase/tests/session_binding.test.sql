/* Admin AAL2 implementation. */
-- Run after migrations 0001-0013 in a disposable local Supabase database.
-- This suite proves fail-closed behaviour for an absent/non-live Auth session.
-- Valid sessions are exercised by session_binding.local.mjs through local Auth.
begin;
create extension if not exists pgtap with schema extensions;
select plan(42);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('10000000-0000-4000-8000-000000000012', 'authenticated', 'authenticated',
        'pearl-session-binding@test.invalid', '', now(), '{}',
        '{"display_name":"Session Binding Test"}', now(), now())
on conflict (id) do nothing;

insert into public.conversations (id, kind, created_by)
values ('20000000-0000-4000-8000-000000000012', 'direct',
        '10000000-0000-4000-8000-000000000012')
on conflict (id) do nothing;
insert into public.conversation_members (conversation_id, user_id)
values ('20000000-0000-4000-8000-000000000012', '10000000-0000-4000-8000-000000000012')
on conflict do nothing;
insert into public.messages (id, conversation_id, sender_id, body)
values ('30000000-0000-4000-8000-000000000012',
        '20000000-0000-4000-8000-000000000012',
        '10000000-0000-4000-8000-000000000012', 'session-bound fixture')
on conflict (id) do nothing;

select has_column('public', 'device_sessions', 'auth_session_id',
  'device registry stores an Auth session identifier');
select ok(exists (
  select 1 from pg_indexes
  where schemaname = 'public' and tablename = 'device_sessions'
    and indexname = 'device_sessions_user_auth_session_uidx'
), 'registry has a unique partial index by user and Auth session');
select ok(has_function_privilege('authenticated',
  'public.create_group_conversation(text,uuid[],text)', 'EXECUTE'),
  'authenticated can call the public guarded group RPC');
select ok(not has_function_privilege('anon',
  'public.create_group_conversation(text,uuid[],text)', 'EXECUTE'),
  'anonymous cannot call the guarded group RPC');
select ok(not has_function_privilege('authenticated',
  'pearl_private.create_group_conversation_m12(text,uuid[],text)', 'EXECUTE'),
  'authenticated cannot bypass the wrapper to call the private original');
select ok(to_regprocedure('public.create_group_conversation(text,uuid[])') is null,
  'legacy two-argument group RPC remains absent from the public API');
select ok(has_function_privilege('authenticated',
  'pearl_private.is_blocked_pair(uuid)', 'EXECUTE') and
  not has_function_privilege('anon', 'pearl_private.is_blocked_pair(uuid)', 'EXECUTE'),
  'blocked-pair helper is available to authenticated RLS but not anonymous callers');
select ok(exists (
  select 1 from pg_policy
  where polrelid = 'public.messages'::regclass
    and polname = 'pearl_require_active_session' and not polpermissive
), 'messages have a restrictive active-session policy');
select ok(exists (
  select 1 from pg_policy
  where polrelid = 'storage.objects'::regclass
    and polname = 'pearl_require_active_session' and not polpermissive
), 'Storage objects have a restrictive active-session policy');
select ok(exists (
  select 1 from pg_policy
  where polrelid = 'realtime.messages'::regclass
    and polname = 'pearl_typing_member_access' and polpermissive
) and exists (
  select 1 from pg_policy
  where polrelid = 'realtime.messages'::regclass
    and polname = 'pearl_typing_active_session_gate' and not polpermissive
), 'typing Broadcast has both member access and active-session gate policies');

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000012', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '10000000-0000-4000-8000-000000000012',
  'session_id', '90000000-0000-4000-8000-000000000012'
)::text, true);

select ok(not pearl_private.current_pearl_session_is_active(),
  'a signed-in identity without a matching auth.sessions and registry row is inactive');
select is((select count(*)::integer from public.messages
  where id = '30000000-0000-4000-8000-000000000012'), 0,
  'a member with no registered live Auth session cannot read messages');
select throws_ok(
  $$select public.register_my_device_session(repeat('a',64), 'Test device', 'android')$$,
  '42501', 'A live Supabase Auth session is required',
  'registration rejects a client-supplied session claim absent from auth.sessions'
);
select throws_ok(
  $$select public.set_my_presence(true)$$,
  '42501', 'An active Pearl Unity session is required',
  'protected SECURITY DEFINER RPC rejects a session without an active registry entry'
);

select throws_ok($$select public.create_direct_conversation('10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'direct conversation RPC rejects an unregistered session');
select throws_ok($$select public.create_group_conversation('Test group', array['10000000-0000-4000-8000-000000000099'::uuid], '')$$,
  '42501', 'An active Pearl Unity session is required', 'group creation RPC rejects an unregistered session');
select throws_ok($$select public.add_group_members('20000000-0000-4000-8000-000000000012'::uuid, array[]::uuid[])$$,
  '42501', 'An active Pearl Unity session is required', 'group add-member RPC rejects an unregistered session');
select throws_ok($$select public.remove_group_member('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'group remove-member RPC rejects an unregistered session');
select throws_ok($$select public.update_group_details('20000000-0000-4000-8000-000000000012'::uuid, 'title', 'description')$$,
  '42501', 'An active Pearl Unity session is required', 'group-details RPC rejects an unregistered session');
select throws_ok($$select public.set_group_member_role('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid, 'member')$$,
  '42501', 'An active Pearl Unity session is required', 'group-role RPC rejects an unregistered session');
select throws_ok($$select public.mark_conversation_read('20000000-0000-4000-8000-000000000012'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'read-receipt RPC rejects an unregistered session');
select throws_ok($$select public.block_user('10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'block-user RPC rejects an unregistered session');
select throws_ok($$select public.unblock_user('10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'unblock-user RPC rejects an unregistered session');
select throws_ok($$select * from public.list_blocked_users()$$,
  '42501', 'An active Pearl Unity session is required', 'blocked-user listing RPC rejects an unregistered session');
select throws_ok($$select public.review_report('30000000-0000-4000-8000-000000000099'::uuid, 'open'::public.report_status)$$,
  '42501', 'Admin AAL2 and an active Pearl Unity session are required', 'report review RPC rejects a request without AAL2 and an active session');
select throws_ok($$select public.mark_notification_read('30000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'notification-read RPC rejects an unregistered session');
select throws_ok($$select public.mark_all_notifications_read()$$,
  '42501', 'An active Pearl Unity session is required', 'mark-all-notifications RPC rejects an unregistered session');
select throws_ok($$select public.edit_own_message('30000000-0000-4000-8000-000000000012'::uuid, 'replacement')$$,
  '42501', 'An active Pearl Unity session is required', 'message-edit RPC rejects an unregistered session');
select throws_ok($$select public.delete_own_message('30000000-0000-4000-8000-000000000012'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'message-delete RPC rejects an unregistered session');
select throws_ok($$select public.invite_group_member('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'group invitation RPC rejects an unregistered session');
select throws_ok($$select public.respond_group_invitation('30000000-0000-4000-8000-000000000099'::uuid, true)$$,
  '42501', 'An active Pearl Unity session is required', 'invitation response RPC rejects an unregistered session');
select throws_ok($$select public.revoke_group_invitation('30000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'invitation revocation RPC rejects an unregistered session');
select throws_ok($$select public.transfer_group_ownership('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'ownership-transfer RPC rejects an unregistered session');
select throws_ok($$select public.unregister_my_push_device('synthetic-local-device')$$,
  '42501', 'An active Pearl Unity session is required', 'push unregistration RPC rejects an unregistered session');
select throws_ok($$select public.register_my_push_token('synthetic-local-device', 'android', 'synthetic-token-value-1234567890')$$,
  '42501', 'An active Pearl Unity session is required', 'push registration RPC rejects an unregistered session');
select throws_ok($$select public.revoke_my_other_device_sessions(repeat('a',64))$$,
  '42501', 'An active Pearl Unity session is required', 'revoke-other-sessions RPC rejects an unregistered session');
select throws_ok($$select public.revoke_my_current_device_session(repeat('a',64))$$,
  '42501', 'A live Supabase Auth session is required', 'current-session revocation rejects a missing Auth session');
select ok(not public.has_admin_role(), 'admin helper returns false for an unregistered session');
select ok(not public.is_conversation_member('20000000-0000-4000-8000-000000000012'::uuid),
  'conversation membership helper returns false for an unregistered session');
select ok(not public.is_community_member('40000000-0000-4000-8000-000000000012'::uuid),
  'community membership helper returns false for an unregistered session');
select ok(not pearl_private.is_blocked_pair('10000000-0000-4000-8000-000000000099'::uuid),
  'pairwise block helper returns false for an unregistered session');
select ok(
  not has_function_privilege('authenticated', 'public.handle_new_auth_user()', 'EXECUTE') and
  not has_function_privilege('authenticated', 'public.enforce_message_safety_limits()', 'EXECUTE') and
  not has_function_privilege('authenticated', 'public.enforce_report_rate_limit()', 'EXECUTE') and
  not has_function_privilege('authenticated', 'public.notify_conversation_members()', 'EXECUTE'),
  'trigger-only SECURITY DEFINER entry points are not directly executable by app users');

select * from finish();
rollback;-- Run after migrations 0001-0012 in a disposable local Supabase database.
-- This suite proves fail-closed behaviour for an absent/non-live Auth session.
-- Valid sessions are exercised by session_binding.local.mjs through local Auth.
begin;
create extension if not exists pgtap with schema extensions;
select plan(42);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('10000000-0000-4000-8000-000000000012', 'authenticated', 'authenticated',
        'pearl-session-binding@test.invalid', '', now(), '{}',
        '{"display_name":"Session Binding Test"}', now(), now())
on conflict (id) do nothing;

insert into public.conversations (id, kind, created_by)
values ('20000000-0000-4000-8000-000000000012', 'direct',
        '10000000-0000-4000-8000-000000000012')
on conflict (id) do nothing;
insert into public.conversation_members (conversation_id, user_id)
values ('20000000-0000-4000-8000-000000000012', '10000000-0000-4000-8000-000000000012')
on conflict do nothing;
insert into public.messages (id, conversation_id, sender_id, body)
values ('30000000-0000-4000-8000-000000000012',
        '20000000-0000-4000-8000-000000000012',
        '10000000-0000-4000-8000-000000000012', 'session-bound fixture')
on conflict (id) do nothing;

select has_column('public', 'device_sessions', 'auth_session_id',
  'device registry stores an Auth session identifier');
select ok(exists (
  select 1 from pg_indexes
  where schemaname = 'public' and tablename = 'device_sessions'
    and indexname = 'device_sessions_user_auth_session_uidx'
), 'registry has a unique partial index by user and Auth session');
select ok(has_function_privilege('authenticated',
  'public.create_group_conversation(text,uuid[],text)', 'EXECUTE'),
  'authenticated can call the public guarded group RPC');
select ok(not has_function_privilege('anon',
  'public.create_group_conversation(text,uuid[],text)', 'EXECUTE'),
  'anonymous cannot call the guarded group RPC');
select ok(not has_function_privilege('authenticated',
  'pearl_private.create_group_conversation_m12(text,uuid[],text)', 'EXECUTE'),
  'authenticated cannot bypass the wrapper to call the private original');
select ok(to_regprocedure('public.create_group_conversation(text,uuid[])') is null,
  'legacy two-argument group RPC remains absent from the public API');
select ok(has_function_privilege('authenticated',
  'pearl_private.is_blocked_pair(uuid)', 'EXECUTE') and
  not has_function_privilege('anon', 'pearl_private.is_blocked_pair(uuid)', 'EXECUTE'),
  'blocked-pair helper is available to authenticated RLS but not anonymous callers');
select ok(exists (
  select 1 from pg_policy
  where polrelid = 'public.messages'::regclass
    and polname = 'pearl_require_active_session' and not polpermissive
), 'messages have a restrictive active-session policy');
select ok(exists (
  select 1 from pg_policy
  where polrelid = 'storage.objects'::regclass
    and polname = 'pearl_require_active_session' and not polpermissive
), 'Storage objects have a restrictive active-session policy');
select ok(exists (
  select 1 from pg_policy
  where polrelid = 'realtime.messages'::regclass
    and polname = 'pearl_typing_member_access' and polpermissive
) and exists (
  select 1 from pg_policy
  where polrelid = 'realtime.messages'::regclass
    and polname = 'pearl_typing_active_session_gate' and not polpermissive
), 'typing Broadcast has both member access and active-session gate policies');

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000012', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '10000000-0000-4000-8000-000000000012',
  'session_id', '90000000-0000-4000-8000-000000000012'
)::text, true);

select ok(not pearl_private.current_pearl_session_is_active(),
  'a signed-in identity without a matching auth.sessions and registry row is inactive');
select is((select count(*)::integer from public.messages
  where id = '30000000-0000-4000-8000-000000000012'), 0,
  'a member with no registered live Auth session cannot read messages');
select throws_ok(
  $$select public.register_my_device_session(repeat('a',64), 'Test device', 'android')$$,
  '42501', 'A live Supabase Auth session is required',
  'registration rejects a client-supplied session claim absent from auth.sessions'
);
select throws_ok(
  $$select public.set_my_presence(true)$$,
  '42501', 'An active Pearl Unity session is required',
  'protected SECURITY DEFINER RPC rejects a session without an active registry entry'
);

select throws_ok($$select public.create_direct_conversation('10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'direct conversation RPC rejects an unregistered session');
select throws_ok($$select public.create_group_conversation('Test group', array['10000000-0000-4000-8000-000000000099'::uuid], '')$$,
  '42501', 'An active Pearl Unity session is required', 'group creation RPC rejects an unregistered session');
select throws_ok($$select public.add_group_members('20000000-0000-4000-8000-000000000012'::uuid, array[]::uuid[])$$,
  '42501', 'An active Pearl Unity session is required', 'group add-member RPC rejects an unregistered session');
select throws_ok($$select public.remove_group_member('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'group remove-member RPC rejects an unregistered session');
select throws_ok($$select public.update_group_details('20000000-0000-4000-8000-000000000012'::uuid, 'title', 'description')$$,
  '42501', 'An active Pearl Unity session is required', 'group-details RPC rejects an unregistered session');
select throws_ok($$select public.set_group_member_role('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid, 'member')$$,
  '42501', 'An active Pearl Unity session is required', 'group-role RPC rejects an unregistered session');
select throws_ok($$select public.mark_conversation_read('20000000-0000-4000-8000-000000000012'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'read-receipt RPC rejects an unregistered session');
select throws_ok($$select public.block_user('10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'block-user RPC rejects an unregistered session');
select throws_ok($$select public.unblock_user('10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'unblock-user RPC rejects an unregistered session');
select throws_ok($$select * from public.list_blocked_users()$$,
  '42501', 'An active Pearl Unity session is required', 'blocked-user listing RPC rejects an unregistered session');
select throws_ok($$select public.review_report('30000000-0000-4000-8000-000000000099'::uuid, 'open'::public.report_status)$$,
  '42501', 'An active Pearl Unity session is required', 'report review RPC rejects an unregistered session');
select throws_ok($$select public.mark_notification_read('30000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'notification-read RPC rejects an unregistered session');
select throws_ok($$select public.mark_all_notifications_read()$$,
  '42501', 'An active Pearl Unity session is required', 'mark-all-notifications RPC rejects an unregistered session');
select throws_ok($$select public.edit_own_message('30000000-0000-4000-8000-000000000012'::uuid, 'replacement')$$,
  '42501', 'An active Pearl Unity session is required', 'message-edit RPC rejects an unregistered session');
select throws_ok($$select public.delete_own_message('30000000-0000-4000-8000-000000000012'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'message-delete RPC rejects an unregistered session');
select throws_ok($$select public.invite_group_member('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'group invitation RPC rejects an unregistered session');
select throws_ok($$select public.respond_group_invitation('30000000-0000-4000-8000-000000000099'::uuid, true)$$,
  '42501', 'An active Pearl Unity session is required', 'invitation response RPC rejects an unregistered session');
select throws_ok($$select public.revoke_group_invitation('30000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'invitation revocation RPC rejects an unregistered session');
select throws_ok($$select public.transfer_group_ownership('20000000-0000-4000-8000-000000000012'::uuid, '10000000-0000-4000-8000-000000000099'::uuid)$$,
  '42501', 'An active Pearl Unity session is required', 'ownership-transfer RPC rejects an unregistered session');
select throws_ok($$select public.unregister_my_push_device('synthetic-local-device')$$,
  '42501', 'An active Pearl Unity session is required', 'push unregistration RPC rejects an unregistered session');
select throws_ok($$select public.register_my_push_token('synthetic-local-device', 'android', 'synthetic-token-value-1234567890')$$,
  '42501', 'An active Pearl Unity session is required', 'push registration RPC rejects an unregistered session');
select throws_ok($$select public.revoke_my_other_device_sessions(repeat('a',64))$$,
  '42501', 'An active Pearl Unity session is required', 'revoke-other-sessions RPC rejects an unregistered session');
select throws_ok($$select public.revoke_my_current_device_session(repeat('a',64))$$,
  '42501', 'A live Supabase Auth session is required', 'current-session revocation rejects a missing Auth session');
select ok(not public.has_admin_role(), 'admin helper returns false for an unregistered session');
select ok(not public.is_conversation_member('20000000-0000-4000-8000-000000000012'::uuid),
  'conversation membership helper returns false for an unregistered session');
select ok(not public.is_community_member('40000000-0000-4000-8000-000000000012'::uuid),
  'community membership helper returns false for an unregistered session');
select ok(not pearl_private.is_blocked_pair('10000000-0000-4000-8000-000000000099'::uuid),
  'pairwise block helper returns false for an unregistered session');
select ok(
  not has_function_privilege('authenticated', 'public.handle_new_auth_user()', 'EXECUTE') and
  not has_function_privilege('authenticated', 'public.enforce_message_safety_limits()', 'EXECUTE') and
  not has_function_privilege('authenticated', 'public.enforce_report_rate_limit()', 'EXECUTE') and
  not has_function_privilege('authenticated', 'public.notify_conversation_members()', 'EXECUTE'),
  'trigger-only SECURITY DEFINER entry points are not directly executable by app users');

select * from finish();
rollback;
