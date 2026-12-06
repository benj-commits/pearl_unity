# Pearl Unity — Milestone 13 P0 session-binding patch

**Artifact status:** reviewable local patch draft based on the M12 archive; 9 new files and 16 modified files. Not applied to any database. Not compiled. Not integration-tested. Not production-ready.

## Scope

This patch addresses the M12 mismatch between installation identity and Auth-session identity. The client continues to send an installation identifier as display/grouping metadata. PostgreSQL derives `auth_session_id` from the signed request JWT and binds one `device_sessions` row to each `(user_id, auth_session_id)` pair.

The database requires both a matching row in Supabase `auth.sessions` for the authenticated user and a non-revoked Pearl Unity `device_sessions` row for protected operations. A JWT's `session_id` claim is an identifier, not proof of current validity: the server-side row lookup is part of the check.

## File-level change inventory

### New files

- `supabase/migrations/0012_session_binding_and_enforcement.sql` — adds Auth-session registry binding; changes the uniqueness model; prevents reactivation of a revoked Auth session; gates existing direct table RLS, authenticated SECURITY DEFINER RPCs, Storage and typing Broadcast; binds push tokens to Auth sessions; adds a service-role-only active-token listing RPC.
- `supabase/tests/session_binding.test.sql` — 42 planned pgTAP assertions for schema/grants and fail-closed behaviour with a fabricated session claim but no live Auth session; it asserts denial across wrapped authenticated SECURITY DEFINER RPCs and fail-closed helper results. The count was statically checked against `plan(42)`; SQL was not executed.
- `supabase/tests/session_binding.local.mjs` — loopback-only Auth REST integration script for sign-up, two password sign-ins on one installation key, revoke-other, refresh-after-registry-revocation, fresh sign-in, sign-out stale JWT, Storage denial and account isolation. It refuses non-loopback URLs and uses only the public anon key.
- `apps/pearl_mobile/lib/core/session/auth_session_claim.dart` — extracts `session_id` locally only to key local router state and detect Auth-session swaps. The value is never sent to the server and is never treated as authorization proof.
- `apps/pearl_mobile/lib/core/session/session_registration_state.dart` — keeps local registration readiness keyed by `(user_id, session_id)` and prevents cross-session readiness reuse.
- `apps/pearl_mobile/lib/features/auth/presentation/session_setup_screen.dart` — retry/sign-out UI when session registration cannot complete.
- `apps/pearl_mobile/lib/features/messaging/data/account_scoped_outbox_store.dart` — testable account-keyed outbox storage adapter.
- `apps/pearl_mobile/test/features/messaging/account_scoped_outbox_store_test.dart` — tests account namespace isolation and write-back to the captured account key.
- `docs/MILESTONE_13_P0_SESSION_BINDING_PATCH.md` — this implementation and verification note.

### Modified files

- `apps/pearl_mobile/lib/features/auth/data/auth_repository.dart` — registers sign-up sessions when Auth returns one; makes password/OTP registration errors visible to the caller; checks that the same user and Auth session remain active before local registration is marked ready; treats device key as installation metadata.
- `apps/pearl_mobile/lib/main.dart` — retries registration for a restored Auth session and keeps the router in setup state on failure.
- `apps/pearl_mobile/lib/core/routing/app_router.dart` — gates local protected navigation on the current `(user_id, session_id)` local registration state. This is UX only; database enforcement remains authoritative.
- `apps/pearl_mobile/lib/features/auth/presentation/register_screen.dart` — waits for repository registration when sign-up immediately returns a session.
- `apps/pearl_mobile/lib/features/auth/presentation/phone_auth_screen.dart` — reports verification/session-setup failure instead of routing onward.
- `apps/pearl_mobile/lib/features/auth/presentation/device_sessions_screen.dart` — describes individual Auth sessions, including multiple sessions on one installation, and updates migration guidance.
- `apps/pearl_mobile/lib/core/notifications/push_notification_service.dart` — exposes a post-registration token-registration retry and ignores the early Auth event until the matching `(user_id, session_id)` has been registered.
- `apps/pearl_mobile/lib/features/messaging/data/messaging_repository.dart` — uses the account-scoped outbox adapter; captures both user ID and local Auth session ID for queue reads/sends/flushes; keeps remaining items under the original account after Auth changes; pins attachment object path and sender ID to the captured account and aborts message creation if identity changes during upload; uses a private Realtime typing channel; reduces new signed-media-link lifetime from one hour to five minutes.
- `apps/pearl_mobile/lib/features/messaging/presentation/chat_screen.dart` — surfaces corrupt outbox data as a recoverable warning instead of leaving pending-count errors unhandled.
- `supabase/functions/push-notification/index.ts` — replaces direct service-role token-table enumeration with the session-aware `list_active_push_tokens` RPC.
- `supabase/tests/messaging_security.test.sql`, `group_invitations_ownership.test.sql`, `message_controls.test.sql`, `notifications_presence.test.sql`, `user_safety.test.sql`, `push_notifications.test.sql` — updates the old hand-crafted JWT fixtures to verify fail-closed behaviour where no real Auth session/registry row exists. Positive live-session behaviour is moved to the local Auth integration script rather than faking `auth.sessions` rows.

## Important implementation semantics

### Auth sessions

- `device_sessions.auth_session_id` is derived server-side from `auth.jwt()->>'session_id'`.
- `device_key` remains an installation identifier and is not used to decide which Auth session is current.
- A partial unique index permits multiple sessions for one user and one installation key.
- Legacy registry rows have `auth_session_id IS NULL`; they are not backfilled by guesswork and do not authorize protected operations.
- Re-registering the same revoked Auth session fails; a fresh sign-in can create a distinct session row on the same installation.
- `revoke_my_other_device_sessions` marks other Pearl Unity registry rows revoked. It does not, by itself, revoke GoTrue refresh tokens. The device-session UI now says so explicitly. Requests from those still-refreshable sessions must still fail the database session gate.

### Protected paths

- A restrictive RLS policy is added to the M12 application tables and `storage.objects`. The session helper is wrapped in a scalar subquery in these policies to encourage statement-level evaluation rather than per-row repeated Auth-table lookups. The policy is restrictive so it composes with the existing permissive membership/ownership policies instead of replacing them.
- Existing authenticated SECURITY DEFINER RPC bodies are moved to `pearl_private` under `_m12` names and wrapped by same-signature public SECURITY DEFINER functions that assert an active session first. Migration 0003 already removes the obsolete two-argument group-creation overload; a regression assertion confirms it remains absent, while the surviving three-argument function is wrapped. Wrapper grants are explicitly revoked from `PUBLIC`/`anon` and granted only to `authenticated`. The pair-block helper remains callable by authenticated RLS expressions but not by anon/PUBLIC. Trigger-only functions have their default direct EXECUTE grants removed.
- `has_admin_role`, `is_conversation_member`, `is_community_member` and `pearl_private.is_blocked_pair` now return false if the session gate fails.
- Typing Broadcast is private and has one permissive membership policy plus a restrictive active-session policy. Realtime authorization may be cached by an already joined connection; this patch does not promise instantaneous socket revocation.
- Fresh Storage requests are gated by RLS. Previously issued signed URLs remain bearer URLs until their own expiry; shortening newly issued link TTL does not invalidate existing links.
- Push dispatch runs with service-role privileges and bypasses ordinary RLS. The Edge Function now calls an explicit server-side function that returns only tokens associated with a live Auth session and unrevoked Pearl Unity registry row.

### Outbox/account switching

- Every queue read/write resolves its storage key from the user ID captured at operation start.
- The flush captures `(user_id, session_id)`, checks both before each message operation and before retry lookup; sender ID comes from the captured user ID. Queue state always writes to the captured account namespace.
- If user or Auth session changes during a flush, remaining items are written back to the original user's key. They are not moved to the newly active user's queue. A switch before an attachment message insert aborts that insert; the already-uploaded object may remain orphaned and requires the existing trusted cleanup process.
- A queue parse failure is surfaced to the UI and is not treated as an empty queue.
- The unit test validates account-key isolation and write-back to the captured namespace after a simulated account switch. The repository also avoids allowing a stale registration response to overwrite a newer session state. The async repository/outbox race still requires a Flutter integration test with a delayed local PostgREST response; no such run has been performed here.

## Local-only verification sequence

1. Check prerequisites: Supabase CLI, Docker, Node 20+ (for the `.mjs` script), Flutter/Dart and a disposable local Supabase project. No production keys or service-role key should be used.
2. Start local Supabase and inspect the actual Auth schema/version: `supabase start` then `supabase status`. Independently verify `auth.sessions.id` and `auth.sessions.user_id`, the Auth session row lifecycle on sign-out, and function-owner access to the table. Do not alter the managed `auth` schema.
3. Apply all project migrations to local DB: `supabase db reset`. Confirm the migration catalog shows the migration-0003 legacy two-argument `public.create_group_conversation(text,uuid[])` overload is absent and the guarded three-argument overload remains callable with its default description.
4. Run SQL-only regression suites: `supabase test db`.
5. Enable local Auth email auto-confirm for the isolated test project. Set `SUPABASE_URL=http://127.0.0.1:54321` and `SUPABASE_ANON_KEY` from local Supabase status in the shell only, then run `node supabase/tests/session_binding.local.mjs`. The script generates ephemeral test accounts/passwords in memory; it does not print them or write secrets into source files.
6. In a second local integration pass, enable local phone OTP test configuration and verify OTP registration; test Storage upload and retrieval with an active session, then repeat fresh Storage operations with a revoked session. Test existing signed URL use separately after registry revocation.
7. Test Realtime with two clients: join `typing:<conversation UUID>` privately as a conversation member; reject non-member and revoked sessions; retain the same socket after revocation to observe the local Realtime authorization-cache behaviour; reconnect and verify denial. Do not infer immediate socket termination from the RLS policy alone.
8. Flutter: run `flutter pub get`, `flutter analyze`, `flutter test`; manually introduce a delayed local PostgREST response during `flushPendingMessages`, switch from account A to B, then confirm A's remaining queue stays at A's Secure Storage key and B never sends A's message.
9. Inspect all local policy catalog rows, RPC grants, Storage policies, function `search_path`, and the service-role push RPC. Confirm no public/anon execution remains on wrappers or original private functions.

### Expected local regression outcomes

- Two Auth sign-ins using the same installation key produce two registry rows with distinct `auth_session_id` values; trying to re-register the revoked second session fails without clearing `revoked_at`.
- Revoking session A2 leaves A1 active and denies direct RLS reads, writes, protected SECURITY DEFINER RPCs and fresh Storage calls using A2, including after A2 refreshes its JWT.
- A fresh password sign-in on the same installation creates a new session row and succeeds after registration.
- Sign-up with an immediate Auth session registers before protected routing; sign-up requiring confirmation waits for a later successful sign-in; OTP verification follows the same registration gate.
- A stale JWT after explicit Auth sign-out is rejected by protected DB operations once the Auth session row is absent.
- Account B cannot list or use account A's registry rows even when both share installation metadata.
- New Storage requests are denied after revocation, but an already-issued signed URL may remain usable until expiry.
- An already joined Realtime connection may continue until its authorization is re-evaluated; test actual local behaviour.
- An outbox flush interrupted by account switching writes remaining messages only to the captured account's key and does not send the old account's payload under the new user's identity.

## Fail-closed rollout and rollback risks

- Migration 0012 intentionally denies legacy, unbound sessions. If applied before clients can successfully register, legitimate users will be blocked from protected features until they re-authenticate/register. This is an intentional security posture but can create an outage.
- The migration moves the M12 SECURITY DEFINER RPC implementations to `pearl_private`. A failure in any exact function signature, owner/ACL assumption, or downstream call can break that RPC. Apply to a clean local reset first and test every wrapper.
- A migration failure midway is expected to roll back if applied as one transaction; confirm Supabase migration transaction behaviour in the local CLI version. Do not manually run statements piecemeal.
- Do not restore installation-key authorization or the old permissive policy set as an emergency rollback. That would reopen access to revoked/unbound sessions. Use a forward fix or roll back the entire unshipped local migration in a disposable environment.
- Realtime existing connections, signed media URLs, push tokens and service-role operations have separate lifecycles. The DB session gate alone does not instantly revoke existing channel authorizations or signed URLs, nor does it automatically remove remote push tokens.

## Unresolved assumptions and independent verification gates

1. Supabase Auth's `auth.sessions` table in the exact local Supabase version must expose `id` and `user_id` with the documented semantics; migration 0012 deliberately does not alter that managed table.
2. The migration runner's owner must be able to read `auth.sessions` inside the fixed-search-path SECURITY DEFINER helpers. Verify grants/ownership locally.
3. The `session_id` JWT claim is assumed to be signed/validated by Supabase API before PostgreSQL receives it. PostgreSQL's additional row lookup is still required; a claim alone is not considered live-session proof.
4. Auth session expiry/inactivity cleanup may not be immediate. JWT expiry validation, `auth.sessions` cleanup and the explicit Pearl registry revocation are different checks and need version-specific tests.
5. Check all migrations' exact RPC signatures and grants against the actual local catalog after reset. The wrapper set is based on M12 source inspection and is not proven against an executed schema.
6. Validate `RealtimeChannelConfig(private: true)` against the resolved Dart dependency version; no `pubspec.lock` was included in the source archive.
7. Verify local Realtime private Broadcast policies and the local Storage service's interpretation of the restrictive Storage policy.
8. Existing signed URLs remain valid until expiration. The new five-minute setting only affects future signed links.
9. Push registration on one installation/session switch moves a token to the latest Auth session row. Confirm desired product behaviour when multiple active sessions share one physical FCM token. Registry revocation blocks new pushes but does not delete the underlying Auth refresh session.
10. Full client compile/analyze, SQL execution, integration testing, migration performance and security review remain outstanding.

## Explicit status

- Source patch drafted against the 148-entry M12 archive.
- No database was started or migrated.
- No SQL or pgTAP was executed.
- No Flutter/Dart compile or test was run.
- Node script is loopback-restricted and a test artifact only; it was syntax-checked but not run against Supabase.
- No GitHub, live Supabase, Graphens, external credentials or deployment was used.
- This patch does not implement or verify E2EE and does not establish production readiness.
