# Pearl Unity — implementation status

Last updated: 2026-11-14

## Decisions
- Full communication ecosystem ambition.
- Uganda + global audience from day one.
- Free business model; no subscriptions or paid premium/business features.
- Separate Flutter app and admin website; shared Supabase backend.
- Ugandan-inspired palette: black, yellow, red and white.

## Delivered in this scaffold
- [x] Monorepo directory layout.
- [x] Flutter application bootstrap and feature navigation shell.
- [x] Supabase client configuration via build-time defines.
- [x] Starter email/password authentication repository and screens.
- [x] Messaging foundation: direct chats, group creation, discoverable-member selection, group details, member management, role controls, chat list/thread/composer and Realtime publication.
- [x] Admin messaging oversight page with reports-led privacy boundaries.
- [x] Next.js admin bootstrap, sign-in and server-side admin membership guard.
- [x] Initial SQL schema and RLS policies for profiles, conversations, messages, communities, reports and admin audit records.
- [x] Architecture and security documentation.
- [x] Qwen reference audit notes.

## Not yet implemented / not production-ready
- [ ] Phone OTP and email verification UX.
- [ ] Production admin MFA enforcement and recovery procedures.
- [x] Private image/document attachments, voice-note recording/playback, and conversation read receipts (migration 0004; runtime verification pending).
- [ ] Background delivery receipts and guaranteed background push delivery.
- [ ] Independently reviewed end-to-end encryption protocol.
- [ ] Voice/video calling and provider integration.
- [ ] Moments, communities moderation workflows and notifications.
- [ ] AI, translation, Vault, Circles, Connect and offline sync.
- [ ] Full admin CRUD, reporting exports and audited moderation actions.
- [ ] Device/session management, rate limiting, abuse prevention and observability.
- [ ] Full automated test suite, penetration test and deployment verification.

## Verification
The ZIP archive integrity was checked. Flutter/Dart SDK is not available in the build environment, and no live Supabase project was connected; therefore Flutter compilation, npm build, SQL execution, realtime delivery and RLS behavior remain unverified. Run the documented checks and apply migrations only to a disposable development project first.


## Group messaging milestone

Implemented group creation UI, discoverable-member selection, group details, member listing, group metadata editing, adding/removing members, owner-controlled admin roles, and leave-group behavior. Added migration `0003_group_messaging.sql` with trusted RPCs and revoked direct client writes to group membership and metadata. Added group test checklist to `docs/MESSAGING.md`. The admin messaging page remains reports-led and does not expose private message bodies.

Verification is limited to source inspection and archive checks. Flutter/Dart SDK, PostgreSQL client, admin dependencies, and a configured Supabase project are not available here; Flutter analysis/build, npm build, migration execution, realtime delivery, and adversarial RLS tests remain unverified. Message bodies are still plaintext; no E2EE claim is made. Ownership transfer, invitation acceptance, group attachments, receipts, and group avatar upload remain future work.


## Media, voice notes and read-receipts milestone

Implemented migration `0004_media_and_read_receipts.sql`, private Storage bucket `pearl-message-media`, conversation-member read/upload policies, message attachment metadata, receipt table and `mark_conversation_read` RPC. Flutter messaging now supports image/document uploads (15 MB maximum), image preview, signed-link opening for other files, AAC voice-note capture/playback, and realtime read-receipt indicators. Receipt rows are readable only by the recipient and the original sender. Admin messaging oversight remains reports-led and does not expose message bodies or attachment objects.

The migration must be applied after 0001–0003. Android `RECORD_AUDIO` and iOS `NSMicrophoneUsageDescription` declarations must be added when native runner projects are generated. The working scaffold currently contains Dart source but no Android/iOS runner directories. Flutter/Dart and PostgreSQL/Supabase CLI are unavailable, and the admin dependencies are not installed (`npm run lint` stops because `eslint` is missing). No Flutter compile, dependency resolution, SQL execution, Storage/RLS test, realtime test, or admin build is claimed. Message bodies and uploaded media are not E2EE. Read receipts are generated when a conversation is opened; group `Seen` means at least one other member has read the message.


## Security hardening milestone (migration 0005)

- Added database constraints binding media object paths to the message conversation and sender, and enforcing coherent attachment metadata by message type.
- Added pgTAP regression tests for outsider conversation/message isolation, membership write restrictions, receipt write restrictions and visibility, read-receipt RPC authorization, Storage upload restrictions, and cross-member attachment path rejection.
- Run the suite with `supabase test db` after applying migrations 0001–0005 to a disposable local Supabase environment.
- Not executed in this environment: Supabase CLI/PostgreSQL runtime tests, live RLS/Storage integration tests, Flutter compilation, or admin dependency checks.


## Account security foundation (2026-11-14)

- [x] Added client-side email/password input validation and clearer email-confirmation messaging during registration.
- [x] Added password-reset email request UI with a generic response that does not disclose account existence.
- [x] Added signed-in account/security screen with email-confirmation status, resend-confirmation action, password update, and sign-out.
- [x] Added Supabase Auth configuration and deployment caveats to setup/security documentation.
- [ ] Native password-reset deep-link callback and recovery-password completion (runner projects and app identifiers are not yet configured).
- [ ] Phone OTP, TOTP MFA enrollment/challenge and recovery codes.
- [ ] Device/session management and trusted-device controls.
- [ ] Live verification of all Auth flows against a configured Supabase project.

Verification for this increment is source-level only. Flutter/Dart SDK and a configured Supabase project are unavailable in this environment, so `flutter analyze`, widget tests, email delivery, and mobile deep-link flows have not been run.


## User safety and abuse-prevention milestone (migration 0006)

- [x] Private `user_blocks` table with RLS and authenticated block/unblock/list RPCs.
- [x] Direct-conversation creation and message insertion reject blocked pairs. Existing chat history remains visible; group conversations are not affected by direct-block enforcement.
- [x] Private media uploads to blocked direct conversations are rejected by Storage policy.
- [x] Database-level message rate limits: 6 per 10 seconds and 40 per minute per account.
- [x] Database-level report rate limit: 5 per hour per account.
- [x] Flutter direct-chat menu supports reporting a profile and blocking a user; long-pressing another participant's message opens report flow.
- [x] Added blocked-user management screen under Account & security.
- [x] Added pgTAP test file `supabase/tests/user_safety.test.sql`.
- [ ] Run database tests, Flutter analyzer/widget tests, Storage policy tests and full live integration checks in a configured Supabase environment.

Rate limits are starter account-level thresholds, not complete anti-spam protection. Production needs edge/IP-level controls, observability, moderation operations and an appeal process.
- [x] Admin reports queue now supports review, resolve and dismiss actions through a server-authorized, audited database RPC. Report rows expose report reason and metadata only, not private message bodies or attachments.


## Notifications and presence milestone (migration 0007)

- [x] Private per-user in-app notifications created for new direct/group messages, excluding the sender and respecting notification preferences.
- [x] Notification list, read-one/read-all actions, unread count provider, and direct/group notification preference controls in Flutter.
- [x] Presence heartbeat RPC, online/last-seen table and status view; app lifecycle updates online state and stale status expires after two minutes.
- [x] Added pgTAP coverage in `supabase/tests/notifications_presence.test.sql`.
- [ ] Apply migration 0007 and execute pgTAP, Flutter analysis/widget tests, realtime tests, and device lifecycle verification in a configured development environment.

## Typing indicators milestone

- [x] Added ephemeral Supabase Realtime broadcast typing events scoped to each conversation channel; no message text is transmitted.
- [x] Chat composer broadcasts typing state while text is entered and sends a stop event after inactivity, message send, or screen disposal.
- [x] Incoming typing state is displayed in the conversation header for direct and group chats.
- [ ] Verify Supabase Realtime channel behavior and Flutter compilation on a configured device.

Typing events are transient and are not stored in the database. This is an activity hint, not a delivery/read receipt.

Operating-system push notifications, background delivery guarantees, and per-device presence aggregation are not included in this milestone. Presence may show offline if a client is killed without sending its final lifecycle update; the two-minute stale cutoff prevents indefinite online status.


## Message controls milestone (migration 0008)

- [x] Text messages can be edited by their author within 15 minutes through a SECURITY DEFINER RPC.
- [x] Messages can be soft-deleted by their author within 24 hours; the timeline retains a tombstone.
- [x] Direct client UPDATE access to messages is revoked; mutation goes through ownership-checked RPCs.
- [x] Flutter long-press actions expose edit/delete for own messages and report for other users' messages; edited/deleted labels appear in chat.
- [x] Added pgTAP coverage in `supabase/tests/message_controls.test.sql`.
- [ ] Execute migrations and pgTAP, Flutter analyzer/widget tests, and live realtime checks in a configured development environment.

Soft deletion clears attachment metadata from the message row but does not physically remove the private Storage object. A trusted server-side cleanup job is still needed for orphaned/deleted media.


## Group invitations and ownership transfer milestone (migration 0009)

- [x] Added private pending group invitations with seven-day expiry and one-pending-invite uniqueness per group/user.
- [x] Added trusted RPCs to invite discoverable users, accept/decline invitations, revoke pending invitations, and transfer group ownership.
- [x] Ownership transfer is atomic: the new owner must already be a member; the previous owner becomes an admin; the conversation creator field is updated.
- [x] Flutter group details now sends invitations instead of silently adding searched users, and the owner can transfer ownership to an existing member.
- [x] Flutter notifications screen includes an incoming group-invitations section with accept/decline actions.
- [x] Added pgTAP regression coverage in `supabase/tests/group_invitations_ownership.test.sql`.
- [ ] Apply migration 0009 and execute pgTAP, Flutter analysis/widget tests, and live multi-account invitation/ownership checks in a disposable Supabase project.

Invitations are in-app only in this milestone; background push delivery is not included. Expired invitations are hidden from the mobile inbox and cannot be accepted.

## Offline text-message outbox milestone

- [x] Text messages that fail because of socket, HTTP-client or timeout connectivity errors are saved in per-account OS-backed secure storage; authorization, validation and server-side policy errors are not silently queued.
- [x] Each queued message receives a client-generated UUID used as the database message ID, allowing a retry to detect a previously committed message after a lost response without creating a second copy.
- [x] The outbox is isolated by authenticated user, capped at 500 queued text messages, and retained until successful server acknowledgement.
- [x] Chat screens retry the current conversation's outbox when opened, when connectivity returns, and when the user taps Retry; a visible banner reports pending count.
- [ ] Generate native Android/iOS runner projects and validate secure-storage plugin configuration, then run Flutter analyze/widget tests and multi-device offline/online tests against a disposable Supabase project.

Scope: this increment queues text messages only. Attachments and voice notes still require an active connection and must be retried manually. Messages are stored using the platform secure-storage plugin while queued; message content in the Supabase database is still not end-to-end encrypted. Automatic retries occur while a chat is open; guaranteed background sync and push delivery are not included. Queue persistence can be lost if app data is cleared or the app is uninstalled.

## Background push notification foundation (migration 0010)

- [x] Added per-installation Android/iOS FCM token registry with RLS enabled and direct client table access revoked.
- [x] Added authenticated registration and device-revocation RPCs; token rotation refreshes the registered token and sign-out disables the current installation token.
- [x] Added Flutter Firebase Messaging initialization, permission request, token refresh listener, foreground local notifications, background handler registration, terminated-app initial-message handling and notification-tap routing.
- [x] Added Supabase Edge Function webhook consumer that authenticates a dedicated secret, loads only active recipient tokens with the service role, obtains a short-lived Google OAuth token from a server-only Firebase service account, and sends generic content-free FCM messages.
- [x] Added invalid/unregistered token cleanup and pgTAP privilege/RLS assertions.
- [x] Added setup instructions for native runner generation, Android Firebase config, iOS APNs, Edge Function secrets and Supabase Database Webhook setup.
- [ ] Generate native Android/iOS runners and install Firebase app configuration; apply migrations 0001–0010; deploy/configure the Edge Function and Database Webhook.
- [ ] Run Flutter dependency resolution, analyzer, widget tests, Supabase pgTAP, and real Android/iOS foreground/background/terminated delivery tests.

Security and delivery notes: push payloads contain only notification ID, conversation ID and notification type; visible notification copy is generic and contains no private message text. Push tokens are not readable through client table grants. The Edge Function requires a dedicated webhook secret and a Firebase service account stored only as server secrets. FCM/APNs are best-effort; there is no guaranteed delivery, durable retry/outbox, or delivery receipt. Group invitations remain in-app only. No Flutter, Supabase, FCM, APNs, or physical-device tests were executed in this build environment.


## Milestone 12 — Phone identity, recovery and session registry (source implemented; runtime verification pending)
- E.164 phone input validation and Supabase SMS OTP sign-up/sign-in flow.
- SMS OTP recovery flow for existing phone-linked accounts, then password update.
- Secure random per-installation session key stored in flutter_secure_storage.
- Migration 0011 adds RLS-protected device session registry and authenticated register/list/revoke RPCs.
- Device session review UI and revoke-other-session marker action.
- Added Dart unit tests and pgTAP schema/privilege assertions.
- Important: registry revocation is not Supabase Auth token revocation; production remote logout requires trusted server-side Auth Admin integration and request enforcement.
- No SMS provider, Supabase project, production database, deployment or Graphens files were touched.
- Flutter/Dart/pgTAP/live OTP/device tests were not run in this environment.


## Live Supabase reconciliation — 2026-12-11

- [x] Connected project inspected before changes; existing account, conversation, message and media records were preserved.
- [x] Applied repository migrations 0013–0017 in order: Connect discovery, server-owned message/report timestamps, Moments/Circles/call-record/Vault/Pearl AI schema, circle RLS helper correction, and call-session mutation lockdown.
- [x] Verified all six new public tables exist with RLS enabled; Vault storage is private; Connect and Pearl AI quota RPCs exist; message/report insert grants are restricted to payload columns; call-session UPDATE is denied.
- [x] Restricted EXECUTE on the RLS auto-enable event-trigger function to its owner; the event trigger remains enabled.
- [x] Added restrictive active-Pearl-session policies to Moments, Circles, Circle members, call sessions and Vault files. Added active-session checks to circle helpers and Pearl AI quota consumption.
- [x] Optimized five notification/presence RLS policies to evaluate auth.uid() once per statement.
- [ ] Supabase migration history is not initialized in this project: list_migrations returned no entries and supabase_migrations.schema_migrations was absent. These changes were applied directly with SQL after review; do not run a blind db push. Reconstruct and baseline the existing schema before enabling automated migration deployment.
- [x] Deployed Supabase Edge Functions push-notification and pearl-ai; both report ACTIVE. Runtime configuration is still pending: push-notification requires PEARL_PUSH_WEBHOOK_SECRET, FIREBASE_PROJECT_ID and FIREBASE_SERVICE_ACCOUNT_JSON plus a Database Webhook on public.notifications; pearl-ai requires PEARL_AI_API_KEY.
- [ ] Enable leaked-password protection in Supabase Auth settings.
- [ ] Run pgTAP and authenticated multi-user RLS tests, plus mobile/browser tests. Schema inspection is not runtime verification.
- [ ] Calls currently store request/history records only; live audio/video needs WebRTC signaling, TURN credentials and trusted call-state mutation.
- [ ] Moments currently support text posts in the client; media upload, expiry cleanup and moderation remain.
- [ ] Vault files are stored privately in cloud storage; client offline retention and preview support need a separate pass.

The Supabase project was ACTIVE_HEALTHY during this check. The advisor still reports intentional authenticated SECURITY DEFINER RPCs (review each function rather than revoking them wholesale), one duplicate messages index, 18 unindexed foreign keys, seven currently unused indexes, and leaked-password protection disabled. The pearl_ai_usage table intentionally has no direct client policies or grants; quota changes go through its guarded RPC.


## Live Supabase reconciliation — 2026-12-11

- [x] Connected project inspected before changes; existing account, conversation, message and media records were preserved.
- [x] Applied repository migrations 0013–0017 in order: Connect discovery, server-owned message/report timestamps, Moments/Circles/call-record/Vault/Pearl AI schema, circle RLS helper correction, and call-session mutation lockdown.
- [x] Verified all six new public tables exist with RLS enabled; Vault storage is private; Connect and Pearl AI quota RPCs exist; message/report insert grants are restricted to payload columns; call-session UPDATE is denied.
- [x] Restricted EXECUTE on the RLS auto-enable event-trigger function to its owner; the event trigger remains enabled.
- [x] Added restrictive active-Pearl-session policies to Moments, Circles, Circle members, call sessions and Vault files. Added active-session checks to circle helpers and Pearl AI quota consumption.
- [x] Optimized five notification/presence RLS policies to evaluate auth.uid() once per statement.
- [ ] Supabase migration history is not initialized in this project: list_migrations returned no entries and supabase_migrations.schema_migrations was absent. These changes were applied directly with SQL after review; do not run a blind db push. Reconstruct and baseline the existing schema before enabling automated migration deployment.
- [ ] Edge Functions are still not deployed. push-notification requires PEARL_PUSH_WEBHOOK_SECRET, FIREBASE_PROJECT_ID and FIREBASE_SERVICE_ACCOUNT_JSON; pearl-ai requires PEARL_AI_API_KEY. Configure secrets server-side, then deploy and configure the notifications database webhook.
- [ ] Enable leaked-password protection in Supabase Auth settings.
- [ ] Run pgTAP and authenticated multi-user RLS tests, plus mobile/browser tests. Schema inspection is not runtime verification.
- [ ] Calls currently store request/history records only; live audio/video needs WebRTC signaling, TURN credentials and trusted call-state mutation.
- [ ] Moments currently support text posts in the client; media upload, expiry cleanup and moderation remain.
- [ ] Vault files are stored privately in cloud storage; client offline retention and preview support need a separate pass.

The Supabase project was ACTIVE_HEALTHY during this check. The advisor still reports intentional authenticated SECURITY DEFINER RPCs (review each function rather than revoking them wholesale), one duplicate messages index, 18 unindexed foreign keys, seven currently unused indexes, and leaked-password protection disabled. The pearl_ai_usage table intentionally has no direct client policies or grants; quota changes go through its guarded RPC.

- [x] Added participant-checked call request transitions (accept, decline, cancel, end) through a guarded RPC; direct client UPDATE remains revoked. Flutter Calls UI now exposes the allowed actions. This records call state only; WebRTC/TURN media is not implemented.
- [x] Added indexes for every previously unindexed single-column foreign key and removed the duplicate messages conversation/created index. A follow-up catalog check found zero unindexed foreign keys and one remaining messages index for that key.
- [x] GitHub CI passed for Flutter analyze/tests and the admin lint/typecheck/test/build pipeline; Flutter Web build and Pages deployment passed. Supabase disposable-database migration/regression tests passed.
- [ ] Android APK workflow still fails at Supabase API verification with HTTP 401. The workflow confirms both secrets are present, but the configured SUPABASE_URL and/or SUPABASE_ANON_KEY is not accepted by the project. Update those two GitHub Actions repository secrets with the current Pearl Unity project URL and its publishable/anon key, then rerun the workflow. Secret values were not read or changed.

- [x] Deployed push-notification and pearl-ai Edge Functions to Supabase; both report ACTIVE. Their server-side secrets and the notifications Database Webhook are still required before real delivery/AI requests can succeed.
