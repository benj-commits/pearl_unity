-- Run with `supabase test db` after migrations 0001-0014.
-- Privileged fixture inserts exercise the BEFORE INSERT triggers; client-role
-- checks verify untrusted callers cannot set server-owned columns.
begin;
create extension if not exists pgtap with schema extensions;
select plan(21);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values
  ('13000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'timestamps-a@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Timestamp A"}'::jsonb, now(), now()),
  ('13000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'timestamps-b@test.invalid', '', now(), '{}'::jsonb, '{"display_name":"Timestamp B"}'::jsonb, now(), now())
on conflict (id) do nothing;
insert into public.conversations(id, kind, created_by)
values ('23000000-0000-4000-8000-000000000001', 'group', '13000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;
insert into public.conversation_members(conversation_id, user_id) values
  ('23000000-0000-4000-8000-000000000001', '13000000-0000-4000-8000-000000000001'),
  ('23000000-0000-4000-8000-000000000001', '13000000-0000-4000-8000-000000000002')
on conflict do nothing;

select ok(not has_column_privilege('authenticated', 'public.messages', 'created_at', 'INSERT'), 'clients cannot supply message creation time');
select ok(not has_column_privilege('authenticated', 'public.messages', 'edited_at', 'INSERT'), 'clients cannot supply message edit time');
select ok(not has_column_privilege('authenticated', 'public.messages', 'deleted_at', 'INSERT'), 'clients cannot forge a message tombstone');
select ok(not has_column_privilege('authenticated', 'public.messages', 'deleted_by', 'INSERT'), 'clients cannot forge the message deleter');
select ok(has_column_privilege('authenticated', 'public.messages', 'id', 'INSERT'), 'stable client message UUIDs remain allowed for offline idempotency');
select ok(
  has_column_privilege('authenticated', 'public.messages', 'conversation_id', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'sender_id', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'body', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'message_type', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'attachment_path', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'attachment_name', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'attachment_mime_type', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'attachment_size_bytes', 'INSERT')
  and has_column_privilege('authenticated', 'public.messages', 'duration_ms', 'INSERT'),
  'current text, offline-queue, and attachment payload fields remain insertable'
);
select ok(
  has_column_privilege('authenticated', 'public.reports', 'reporter_id', 'INSERT')
  and has_column_privilege('authenticated', 'public.reports', 'target_type', 'INSERT')
  and has_column_privilege('authenticated', 'public.reports', 'target_id', 'INSERT')
  and has_column_privilege('authenticated', 'public.reports', 'reason', 'INSERT'),
  'current report submission fields remain insertable'
);
select ok(not has_column_privilege('authenticated', 'public.reports', 'created_at', 'INSERT'), 'clients cannot supply report creation time');
select ok(not has_column_privilege('authenticated', 'public.reports', 'id', 'INSERT'), 'report IDs remain server-generated');
select ok(not has_column_privilege('authenticated', 'public.reports', 'status', 'INSERT'), 'clients cannot forge report status');
select ok(not has_column_privilege('authenticated', 'public.reports', 'reviewed_at', 'INSERT'), 'clients cannot forge report review time');
select ok(not has_column_privilege('authenticated', 'public.reports', 'reviewed_by', 'INSERT'), 'clients cannot forge report reviewer');

select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '13000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '13000000-0000-4000-8000-000000000001',
  'session_id', '93000000-0000-4000-8000-000000000001'
)::text, true);
set local role authenticated;
select throws_ok(
  $$insert into public.messages(id, conversation_id, sender_id, body, created_at, edited_at)
    values ('33000000-0000-4000-8000-000000000001', '23000000-0000-4000-8000-000000000001', '13000000-0000-4000-8000-000000000001', 'Timestamp fixture', '2000-01-01', '2000-01-01')$$,
  '42501', null, 'authenticated insert cannot forge message timestamps'
);
select throws_ok(
  $$insert into public.reports(reporter_id, target_type, target_id, reason, created_at, status, reviewed_at)
    values ('13000000-0000-4000-8000-000000000001', 'profile', '13000000-0000-4000-8000-000000000002', 'Report fixture', '2000-01-01', 'resolved', '2000-01-01')$$,
  '42501', null, 'authenticated insert cannot forge report timestamps or review state'
);
reset role;

-- A privileged insert with stale/fabricated fields must still be normalized by
-- the trigger; this models the trigger's mandatory behavior independently of RLS.
insert into public.messages(id, conversation_id, sender_id, body, created_at, edited_at, deleted_at, deleted_by)
values ('33000000-0000-4000-8000-000000000002', '23000000-0000-4000-8000-000000000001', '13000000-0000-4000-8000-000000000001', 'Timestamp fixture', '2000-01-01', '2000-01-01', '2000-01-01', '13000000-0000-4000-8000-000000000002');
select ok((select created_at > clock_timestamp() - interval '15 minutes' from public.messages where id = '33000000-0000-4000-8000-000000000002'), 'stale message timestamp is replaced, closing edit-window bypass');
select ok((select edited_at is null and deleted_at is null and deleted_by is null from public.messages where id = '33000000-0000-4000-8000-000000000002'), 'message edit and delete metadata is cleared on insert');

do $body$
begin
  for i in 1..5 loop
    insert into public.messages(conversation_id, sender_id, body, created_at)
    values ('23000000-0000-4000-8000-000000000001', '13000000-0000-4000-8000-000000000001', 'Rate fixture', '2000-01-01');
  end loop;
end;
$body$;
select is((select count(*)::integer from public.messages where sender_id = '13000000-0000-4000-8000-000000000001' and created_at > clock_timestamp() - interval '10 seconds'), 6, 'six messages use server timestamps inside the rate window');
select throws_ok(
  $$insert into public.messages(conversation_id, sender_id, body, created_at)
    values ('23000000-0000-4000-8000-000000000001', '13000000-0000-4000-8000-000000000001', 'Rate fixture', '2000-01-01')$$,
  'P0001', 'You are sending messages too quickly. Please wait a moment.', 'stale client timestamps cannot bypass the message rate limit'
);

insert into public.reports(reporter_id, target_type, target_id, reason, created_at, status, reviewed_at, reviewed_by)
values ('13000000-0000-4000-8000-000000000001', 'profile', '13000000-0000-4000-8000-000000000002', 'Report fixture', '2000-01-01', 'resolved', '2000-01-01', '13000000-0000-4000-8000-000000000002');
select ok((select created_at > clock_timestamp() - interval '1 hour' and status = 'open' and reviewed_at is null and reviewed_by is null from public.reports where reporter_id = '13000000-0000-4000-8000-000000000001' and reason = 'Report fixture'), 'report timestamps and review state are reset by the server');

do $body$
begin
  for i in 2..5 loop
    insert into public.reports(reporter_id, target_type, target_id, reason, created_at)
    values ('13000000-0000-4000-8000-000000000001', 'profile', '13000000-0000-4000-8000-000000000002', 'Report fixture ' || i, '2000-01-01');
  end loop;
end;
$body$;
select is((select count(*)::integer from public.reports where reporter_id = '13000000-0000-4000-8000-000000000001' and created_at > clock_timestamp() - interval '1 hour'), 5, 'five reports use server timestamps inside the rate window');
select throws_ok(
  $$insert into public.reports(reporter_id, target_type, target_id, reason, created_at)
    values ('13000000-0000-4000-8000-000000000001', 'profile', '13000000-0000-4000-8000-000000000002', 'Report fixture', '2000-01-01')$$,
  'P0001', 'You have reached the reporting limit. Please try again later.', 'stale client timestamps cannot bypass the report rate limit'
);

select * from finish();
rollback;
