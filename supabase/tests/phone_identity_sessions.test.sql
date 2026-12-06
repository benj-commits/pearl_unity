-- Run after migrations 0001-0011 on a disposable Supabase test database.
begin;
select plan(7);
select has_table('public','device_sessions','device session registry exists');
select ok((select relrowsecurity from pg_class where oid='public.device_sessions'::regclass),'RLS is enabled');
select ok(not has_table_privilege('authenticated','public.device_sessions','SELECT'),'clients cannot read session table directly');
select ok(has_function_privilege('authenticated','public.register_my_device_session(text,text,text)','EXECUTE'),'authenticated registration RPC is executable');
select ok(has_function_privilege('authenticated','public.list_my_device_sessions()','EXECUTE'),'authenticated list RPC is executable');
select ok(has_function_privilege('authenticated','public.revoke_my_other_device_sessions(text)','EXECUTE'),'authenticated revoke RPC is executable');
select ok(not has_function_privilege('anon','public.register_my_device_session(text,text,text)','EXECUTE'),'anonymous registration is denied');
select * from finish();
rollback;
