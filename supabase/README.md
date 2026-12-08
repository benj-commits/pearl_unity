# Supabase backend
Apply reviewed migrations in order to a new development project. Do not apply the quarantined Qwen reference SQL. Keep Edge Function secrets in Supabase project secrets, not source files.


## Migration order
1. `migrations/0001_core.sql`
2. `migrations/0002_messaging.sql`
3. `migrations/0003_group_messaging.sql`
4. `migrations/0004_media_and_read_receipts.sql`
5. `migrations/0005_attachment_integrity.sql`
6. `migrations/0006_user_safety.sql`
7. `migrations/0007_notifications_presence.sql`
8. `migrations/0008_message_controls.sql`

Apply to a disposable development project first. Migration 0004 creates a private Storage bucket and policies; test both membership and non-membership access before uploading real user files.


## Security regression tests

Run `supabase test db` against the local disposable Supabase database after applying all migrations. The pgTAP suites `tests/messaging_security.test.sql` and `tests/user_safety.test.sql`, and `tests/notifications_presence.test.sql` check non-member isolation, protected receipt writes, membership write restrictions, Storage upload restrictions, receipt visibility, attachment path ownership, blocking, message throttling and audited report review. These tests are regression coverage, not a substitute for a live review of every RLS policy and Storage operation.

Migration `0013_admin_aal2_enforcement.sql` requires the signed Supabase Auth `aal=aal2` claim for staff authorization, in addition to the existing live Pearl Unity device-session requirement. It adds no AAL2 gate to ordinary-user helpers. Run `tests/admin_aal2.test.sql` with `supabase test db` after migrations `0001-0013`. Do not apply this migration to a live project until the admin app supports MFA enrollment/challenge and rollout is coordinated; database enforcement intentionally fails closed for staff sessions without AAL2.


## User safety

Migration 0006 adds private block relationships, block/unblock/list RPCs, direct-chat enforcement, blocked-pair media upload restrictions, message velocity limits and report rate limits. The pgTAP suite `tests/user_safety.test.sql` covers blocking and unblock behavior. Review the starter thresholds and add edge/network-level abuse controls before production.


## Notifications and presence

Migration 0007 adds private in-app message notifications, per-user direct/group notification preferences, and last-seen/online presence. Notifications intentionally contain a generic message preview rather than message text. Presence is refreshed when the app enters/leaves the foreground and is considered stale after two minutes. The mobile notification screen supports read state and preferences. This milestone does not include operating-system push notifications, background delivery guarantees, or typing indicators.

Migration 0009 adds group invitations and ownership transfer. Apply it after `0008_message_controls.sql`. Run `supabase test db` to include the group invitation/ownership pgTAP suite.# Supabase backend
Apply reviewed migrations in order to a new development project. Do not apply the quarantined Qwen reference SQL. Keep Edge Function secrets in Supabase project secrets, not source files.


## Migration order
1. `migrations/0001_core.sql`
2. `migrations/0002_messaging.sql`
3. `migrations/0003_group_messaging.sql`
4. `migrations/0004_media_and_read_receipts.sql`
5. `migrations/0005_attachment_integrity.sql`
6. `migrations/0006_user_safety.sql`
7. `migrations/0007_notifications_presence.sql`
8. `migrations/0008_message_controls.sql`

Apply to a disposable development project first. Migration 0004 creates a private Storage bucket and policies; test both membership and non-membership access before uploading real user files.


## Security regression tests

Run `supabase test db` against the local disposable Supabase database after applying all migrations. The pgTAP suites `tests/messaging_security.test.sql` and `tests/user_safety.test.sql`, and `tests/notifications_presence.test.sql` check non-member isolation, protected receipt writes, membership write restrictions, Storage upload restrictions, receipt visibility, attachment path ownership, blocking, message throttling and audited report review. These tests are regression coverage, not a substitute for a live review of every RLS policy and Storage operation.


## User safety

Migration 0006 adds private block relationships, block/unblock/list RPCs, direct-chat enforcement, blocked-pair media upload restrictions, message velocity limits and report rate limits. The pgTAP suite `tests/user_safety.test.sql` covers blocking and unblock behavior. Review the starter thresholds and add edge/network-level abuse controls before production.


## Notifications and presence

Migration 0007 adds private in-app message notifications, per-user direct/group notification preferences, and last-seen/online presence. Notifications intentionally contain a generic message preview rather than message text. Presence is refreshed when the app enters/leaves the foreground and is considered stale after two minutes. The mobile notification screen supports read state and preferences. This milestone does not include operating-system push notifications, background delivery guarantees, or typing indicators.

Migration 0009 adds group invitations and ownership transfer. Apply it after `0008_message_controls.sql`. Run `supabase test db` to include the group invitation/ownership pgTAP suite.
