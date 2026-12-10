-- Run with `supabase test db` after migrations 0001-0012. Synthetic claims have no Auth session row; valid-session notification and presence operations are exercised in local Auth integration.
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('17000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'notify-a@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Notify A"}'::jsonb, now(), now()),
  ('17000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'notify-b@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Notify B"}'::jsonb, now(), now())
on conflict (id) do nothing;
insert into public.conversations(id, kind, created_by)
values ('27000000-0000-4000-8000-000000000001', 'direct', '17000000-0000-4000-8000-000000000001') on conflict do nothing;
insert into public.conversation_members(conversation_id, user_id) values
('27000000-0000-4000-8000-000000000001','17000000-0000-4000-8000-000000000001'),
('27000000-0000-4000-8000-000000000001','17000000-0000-4000-8000-000000000002') on conflict do nothing;
-- Seed privileged fixture data with the sender identity expected by the trigger.
select set_config('request.jwt.claim.sub', '17000000-0000-4000-8000-000000000001', true);
insert into public.messages(conversation_id, sender_id, body, message_type)
values ('27000000-0000-4000-8000-000000000001','17000000-0000-4000-8000-000000000001','Hello notification test','text');

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '17000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated','sub','17000000-0000-4000-8000-000000000002','session_id','97000000-0000-4000-8000-000000000002')::text, true);
select is((select count(*)::integer from public.notifications), 0, 'recipient without registered live session cannot read notifications');
select throws_ok($$select public.mark_notification_read('37000000-0000-4000-8000-000000000002')$$, '42501', 'An active Pearl Unity session is required', 'recipient without active session cannot mark notification read');
select is((select count(*)::integer from public.notifications where read_at is not null), 0, 'notification remains unread');
select throws_ok($$select public.set_my_presence(true)$$, '42501', 'An active Pearl Unity session is required', 'user without active session cannot update presence');
select is((select count(*)::integer from public.user_presence_status where user_id = auth.uid()), 0, 'no presence row is visible or created');
select throws_ok($$insert into public.notification_preferences(user_id, messages_enabled, group_messages_enabled) values (auth.uid(), false, true) on conflict (user_id) do update set messages_enabled = excluded.messages_enabled$$, '42501', null, 'user without active session cannot change notification preferences');
select is((select count(*)::integer from public.notification_preferences where user_id = auth.uid()), 0, 'no preference row was created');
reset role;
select * from finish();
rollback;
