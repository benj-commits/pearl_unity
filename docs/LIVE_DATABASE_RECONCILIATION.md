# Live Supabase reconciliation

Last checked: 2026-12-11  
Project: Pearl-unity (hrdqyjwfeleymqnlthpp)  
Status at inspection: ACTIVE_HEALTHY

## Applied to the live project

The following repository migrations were reviewed and executed in order:

- 0013_connect_people_discovery.sql
- 0014_server_owned_message_report_timestamps.sql
- 0015_remaining_modules.sql
- 0016_circle_rls_helper.sql
- 0017_call_session_mutation_lockdown.sql

Verified afterwards:
- Connect discovery, discoverability and admin profile RPCs exist.
- Moments, Circles, Circle members, call sessions, Vault files and Pearl AI usage tables exist.
- RLS is enabled on all six tables.
- Vault bucket pearl-vault exists and is private, with a 50 MB object limit.
- Client INSERT privileges on messages and reports are restricted to payload columns; timestamps and review state remain server-owned.
- Authenticated clients cannot UPDATE call-session rows.
- The automatic RLS event trigger remains enabled; direct EXECUTE on its SECURITY DEFINER function is revoked from PUBLIC, anon and authenticated.
- Five notification/presence policies use statement-scoped (select auth.uid()).
- New module tables have restrictive active-Pearl-session policies. Circle helpers and Pearl AI quota consumption check the active session.

## Additional live hardening applied

These changes were applied directly through reviewed SQL after migrations 0013–0017:

```sql
REVOKE ALL ON FUNCTION public.rls_auto_enable()
  FROM PUBLIC, anon, authenticated;

CREATE POLICY pearl_require_active_session ON public.moments
  AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT pearl_private.current_pearl_session_is_active()))
  WITH CHECK ((SELECT pearl_private.current_pearl_session_is_active()));

CREATE POLICY pearl_require_active_session ON public.circles
  AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT pearl_private.current_pearl_session_is_active()))
  WITH CHECK ((SELECT pearl_private.current_pearl_session_is_active()));

CREATE POLICY pearl_require_active_session ON public.circle_members
  AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT pearl_private.current_pearl_session_is_active()))
  WITH CHECK ((SELECT pearl_private.current_pearl_session_is_active()));

CREATE POLICY pearl_require_active_session ON public.call_sessions
  AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT pearl_private.current_pearl_session_is_active()))
  WITH CHECK ((SELECT pearl_private.current_pearl_session_is_active()));

CREATE POLICY pearl_require_active_session ON public.vault_files
  AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT pearl_private.current_pearl_session_is_active()))
  WITH CHECK ((SELECT pearl_private.current_pearl_session_is_active()));
```

The is_circle_member, is_circle_owner, and consume_pearl_ai_quota SECURITY DEFINER functions were also replaced with fixed empty search paths and active-session checks. Their execute grants remain limited to authenticated users; do not revoke these blindly because the application and RLS policies use them.

## Migration tracking gap — important

The project had no supabase_migrations.schema_migrations table and Supabase returned an empty migration list even though the live schema contained migrations through the device-session enforcement work. This indicates schema changes were applied outside normal migration tracking.

The new SQL changes were applied with direct execution after review; this does not create migration-history entries. Before using automated migration deployment:
1. Export/pull the actual live schema into a local Supabase project.
2. Compare every object against migrations 0001–0017, including functions, triggers, grants, policies, indexes and Storage policies.
3. Create a verified baseline matching the live project.
4. Test the complete migration chain against a disposable project with realistic test accounts.
5. Only then enable automated migration deployment.

Do not recreate migration history by guessing which files ran. Do not replay 0001–0012 against this live database.

## Remaining operational prerequisites

- Deploy push-notification only after server-side secrets PEARL_PUSH_WEBHOOK_SECRET, FIREBASE_PROJECT_ID, and FIREBASE_SERVICE_ACCOUNT_JSON are configured; then create the Supabase Database Webhook on public.notifications.
- Deploy pearl-ai only after PEARL_AI_API_KEY is configured server-side.
- Enable leaked-password protection in Supabase Auth settings.
- Execute pgTAP, multi-account RLS tests, Storage access tests and mobile/browser runtime tests.
- Calls are history/request records, not live audio/video. WebRTC, TURN, signaling and safe call-state mutation are still required.
- Moments currently have text UI only; media handling, cleanup and moderation remain.
- Offline media cache is device-local after a successful download; background sync, resumable upload and offline opening of every file type remain incomplete.

## Current advisor findings

- Leaked-password protection disabled.
- Authenticated SECURITY DEFINER functions are flagged. Most are intentional guarded application RPCs; review function bodies, fixed search paths and execute grants individually.
- One duplicate index on messages.
- 18 foreign keys without covering indexes.
- Seven indexes currently reported unused; low-volume development data can make usage statistics misleading.
- pearl_ai_usage has RLS enabled and intentionally has no direct client policies or grants; the guarded quota RPC is the only client path.
