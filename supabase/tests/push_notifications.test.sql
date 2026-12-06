-- Run after migrations 0001-0012 in a disposable Supabase test database.
begin;
create extension if not exists pgtap with schema extensions;
select plan(7);
select has_table('public', 'device_push_tokens', 'device token table exists');
select ok((select relrowsecurity from pg_class where oid = 'public.device_push_tokens'::regclass), 'RLS is enabled');
select ok(not has_table_privilege('authenticated', 'public.device_push_tokens', 'SELECT'), 'clients cannot read raw push tokens');
select ok(has_function_privilege('authenticated', 'public.register_my_push_token(text,text,text)', 'EXECUTE'), 'authenticated users can register a session-bound token through RPC');
select ok(not has_function_privilege('anon', 'public.register_my_push_token(text,text,text)', 'EXECUTE'), 'anonymous users cannot register tokens');
select ok(has_function_privilege('service_role', 'public.list_active_push_tokens(uuid)', 'EXECUTE'), 'push dispatcher can request only active-session tokens');
select ok(not has_function_privilege('authenticated', 'public.list_active_push_tokens(uuid)', 'EXECUTE'), 'app clients cannot enumerate push tokens for another user');
select * from finish();
rollback;
