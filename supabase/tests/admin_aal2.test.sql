/* Pearl Unity admin AAL2 safeguards. */
-- Run after migrations 0001-0013 on a disposable local Supabase database.
-- Synthetic claims deliberately have no auth.sessions/device_sessions rows:
-- this suite tests the AAL2 requirement and the independent live-session gate.
begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

insert into auth.users (id, aud, role, email, encrypted_password, email_confirmed_at,
                        raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ('13000000-0000-4000-8000-000000000013', 'authenticated', 'authenticated',
        'admin-aal2@test.invalid', '', now(), '{}',
        '{"display_name":"AAL2 Admin Test"}', now(), now())
on conflict (id) do nothing;
insert into public.admin_roles(user_id, role)
values ('13000000-0000-4000-8000-000000000013', 'admin')
on conflict (user_id) do update set role = excluded.role;

select ok(to_regprocedure('pearl_private.current_auth_aal2()') is not null,
  'signed AAL2 helper exists');
select ok(has_function_privilege('authenticated',
  'pearl_private.current_auth_aal2()', 'EXECUTE'),
  'authenticated requests can evaluate their own AAL claim');
select ok(not has_function_privilege('anon',
  'pearl_private.current_auth_aal2()', 'EXECUTE'),
  'anonymous requests cannot call the AAL helper');
select ok(has_function_privilege('authenticated',
  'pearl_private.assert_admin_aal2_session()', 'EXECUTE'),
  'authenticated requests can use the admin context assertion');
select ok(not has_function_privilege('anon',
  'pearl_private.assert_admin_aal2_session()', 'EXECUTE'),
  'anonymous requests cannot use the admin context assertion');
select ok(pg_get_functiondef('public.has_admin_role(public.app_role[])'::regprocedure)
            ilike '%current_auth_aal2%',
  'the shared staff authorization helper requires signed AAL2');
select ok(pg_get_functiondef('public.review_report(uuid,public.report_status)'::regprocedure)
            ilike '%assert_admin_aal2_session%',
  'report review has an explicit server-side AAL2/session gate');
select ok(has_table_privilege('authenticated', 'public.admin_roles', 'SELECT')
          and not has_table_privilege('authenticated', 'public.admin_roles', 'INSERT')
          and not has_table_privilege('authenticated', 'public.admin_roles', 'UPDATE')
          and not has_table_privilege('authenticated', 'public.admin_roles', 'DELETE'),
  'authenticated users cannot self-assign or modify admin roles');

set local role authenticated;
select set_config('request.jwt.claim.role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '13000000-0000-4000-8000-000000000013', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '13000000-0000-4000-8000-000000000013',
  'session_id', '93000000-0000-4000-8000-000000000013',
  'aal', 'aal1'
)::text, true);

select ok(not pearl_private.current_auth_aal2(),
  'aal1 is not treated as MFA');
select ok(not public.has_admin_role(),
  'a registered admin role does not authorize an aal1 request');
select throws_ok(
  $$select pearl_private.assert_admin_aal2_session()$$,
  '42501', 'Admin AAL2 and an active Pearl Unity session are required',
  'admin context assertion rejects aal1');
select throws_ok(
  $$select public.review_report('13000000-0000-4000-8000-000000000013'::uuid, 'resolved'::public.report_status)$$,
  '42501', 'Admin AAL2 and an active Pearl Unity session are required',
  'report moderation rejects aal1 before changing report state');

select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '13000000-0000-4000-8000-000000000013',
  'session_id', '93000000-0000-4000-8000-000000000013',
  'aal', 'aal2'
)::text, true);
select ok(pearl_private.current_auth_aal2(),
  'the signed aal2 claim is recognized');
select ok(not public.has_admin_role(),
  'aal2 alone is insufficient without an active Pearl Unity session');
select throws_ok(
  $$select pearl_private.assert_admin_aal2_session()$$,
  '42501', 'Admin AAL2 and an active Pearl Unity session are required',
  'aal2 without an active registered session is denied');
select throws_ok(
  $$select public.review_report('13000000-0000-4000-8000-000000000013'::uuid, 'resolved'::public.report_status)$$,
  '42501', 'Admin AAL2 and an active Pearl Unity session are required',
  'report moderation still requires the active registered session');

select set_config('request.jwt.claims', jsonb_build_object(
  'role', 'authenticated',
  'sub', '13000000-0000-4000-8000-000000000013',
  'session_id', '93000000-0000-4000-8000-000000000013'
)::text, true);
select ok(not pearl_private.current_auth_aal2(),
  'a missing assurance claim fails closed');
select ok(not public.has_admin_role(),
  'a missing assurance claim never grants staff authorization');

select * from finish();
rollback;
