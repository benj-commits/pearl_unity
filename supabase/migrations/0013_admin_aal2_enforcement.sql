/* Pearl Unity admin AAL2 safeguards. */
-- Pearl Unity: require Supabase Auth AAL2 for every server-authorized admin path.
-- Apply after migrations 0001-0012, only to a disposable/local development DB
-- until the admin app supports MFA enrollment/challenge and coordinated rollout.
-- This intentionally does not gate ordinary user/session helpers on AAL2.

-- Read the signed Auth assurance claim only. Missing/unknown claims fail closed;
-- client metadata and device/session registration are not MFA proof.
create or replace function pearl_private.current_auth_aal2()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    auth.uid() is not null and (auth.jwt() ->> 'aal') = 'aal2',
    false
  );
$$;

revoke all on function pearl_private.current_auth_aal2() from public, anon;
grant execute on function pearl_private.current_auth_aal2() to authenticated;

-- This is a context gate, not a role grant. Role authorization remains enforced
-- by has_admin_role()/the existing report-review implementation.
create or replace function pearl_private.assert_admin_aal2_session()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not pearl_private.current_auth_aal2()
     or not pearl_private.current_pearl_session_is_active() then
    raise exception using
      errcode = '42501',
      message = 'Admin AAL2 and an active Pearl Unity session are required';
  end if;
end;
$$;

revoke all on function pearl_private.assert_admin_aal2_session() from public, anon;
grant execute on function pearl_private.assert_admin_aal2_session() to authenticated;

-- Every existing RLS policy that grants staff visibility/action calls this
-- helper (including profiles, communities, reports, and audit logs). Preserve
-- the existing role list and active-device-session requirement, adding the
-- signed AAL2 requirement only to admin authorization.
create or replace function public.has_admin_role(
  required_roles public.app_role[] default array['owner','admin','moderator','support']::public.app_role[]
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select pearl_private.current_auth_aal2()
     and pearl_private.current_pearl_session_is_active()
     and exists (
       select 1 from public.admin_roles ar
       where ar.user_id = (select auth.uid())
         and ar.role = any(required_roles)
     );
$$;

-- The report-review RPC's original SECURITY DEFINER implementation already
-- checks the caller's moderator role via has_admin_role(). Add an explicit
-- early AAL2/session gate as defense in depth. Ordinary user RPCs are untouched.
create or replace function public.review_report(
  target_report_id uuid,
  new_status public.report_status
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pearl_private.assert_admin_aal2_session();
  perform pearl_private.review_report_m12(target_report_id, new_status);
end;
$$;

-- CREATE OR REPLACE preserves the existing authenticated EXECUTE grant.
comment on function pearl_private.current_auth_aal2() is
  'True only when the signed Supabase Auth JWT has aal=aal2 and an authenticated subject; missing claims fail closed.';
comment on function public.has_admin_role(public.app_role[]) is
  'Admin role authorization requires signed Auth AAL2 plus a live registered Pearl Unity session.';
comment on function public.review_report(uuid, public.report_status) is
  'Report moderation requires signed Auth AAL2, a live registered session, and the existing moderator-role authorization.';

notify pgrst, 'reload schema';
