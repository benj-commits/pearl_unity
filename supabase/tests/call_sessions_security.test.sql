begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

select ok(not has_table_privilege('anon', 'public.call_sessions', 'UPDATE'), 'anon cannot directly update call sessions');
select ok(not has_table_privilege('authenticated', 'public.call_sessions', 'UPDATE'), 'authenticated participants cannot directly update call sessions');
select is((select count(*)::integer from pg_policies where schemaname = 'public' and tablename = 'call_sessions' and cmd = 'UPDATE'), 0, 'no call-session UPDATE RLS policy remains');
select ok(has_table_privilege('authenticated', 'public.call_sessions', 'SELECT'), 'authenticated users retain call-history reads');
select ok(has_table_privilege('authenticated', 'public.call_sessions', 'INSERT'), 'authenticated callers retain call-request inserts');
select ok(exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'call_sessions' and policyname = 'call_sessions_create_caller' and cmd = 'INSERT'), 'caller request policy remains');

select * from finish();
rollback;
