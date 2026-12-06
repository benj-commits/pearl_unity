# Security baseline

## Non-negotiable rules
- Never commit `.env`, service-role keys, JWT secrets, private keys or provider credentials.
- Never place a Supabase service-role key in Flutter or browser JavaScript.
- Enable RLS on every table exposed through the Data API.
- Default new data to private; make discoverability opt-in.
- Validate authorization on the server/database, not by hiding UI controls.
- Rate-limit login, OTP, messaging, discovery, reports and administrative actions.
- Use short-lived signed URLs for private media; do not use public buckets for private messages or Vault content.
- Log sensitive admin actions without logging message bodies, passwords, tokens or private content.
- Provide account deletion, export, blocking, reporting and privacy controls.
- Do not claim E2EE until a standard, independently reviewed protocol is integrated and tested.

## Admin access
The starter uses an `admin_roles` table and a server-side role check. This is not a substitute for production MFA. Before production, require an MFA-enrolled session with an appropriate assurance level, enforce reauthentication for sensitive actions, establish break-glass recovery and monitor admin activity.

## Encryption
Use established, maintained cryptographic protocols and libraries. Do not invent a custom key exchange, ratchet, group encryption or multi-device recovery scheme. A transport-secure connection and database encryption at rest are not end-to-end encryption.

## Incident response
Document account compromise, abusive content, data exposure, key loss and provider outage procedures before public launch.

## Messaging media and receipts — migration 0004

- `pearl-message-media` is a private Storage bucket. Reads and uploads are scoped to authenticated conversation members; uploads are additionally restricted to a path containing the authenticated user's ID.
- Attachment paths are stored on messages, not public URLs. The client requests one-hour signed URLs after checking its membership through Storage RLS.
- The bucket enforces a 15 MB object limit and MIME allowlist. Client validation is only a usability layer; Storage policies and bucket configuration are the security boundary.
- `message_receipts` is protected by RLS. A user can read their own receipt rows; the original sender can read receipt rows for their own messages. Clients cannot directly insert/update/delete receipt records; `mark_conversation_read` validates membership and creates the records.
- Admin roles do not grant access to message bodies or private Storage objects. Report workflows should use user-submitted reports and limited metadata rather than unrestricted chat inspection.
- This does not provide E2EE. Database message text and uploaded media remain accessible to the database/storage service. Select and independently review a client-side encryption protocol before making E2EE claims.


## Attachment integrity — migration 0005

- The database now requires every attachment path to be shaped as `<conversation UUID>/<sender UUID>/<object name>` and to match the message's conversation and sender. This prevents a user from attaching another member's object path to a message they send.
- Text messages cannot carry attachment metadata. Image/file/voice messages require bounded name, MIME and size metadata; voice notes also require a bounded duration.
- Regression tests live in `supabase/tests/messaging_security.test.sql` and run with `supabase test db` on a disposable local project.


## Account security implementation status

The Flutter app now provides email/password registration with client-side input checks, a generic password-reset request response that avoids confirming whether an email exists, email-confirmation resend for the signed-in account, password updates for an authenticated session, and sign-out. These are client UX integrations with Supabase Auth, not proof of production configuration. Email confirmation, SMTP, password policy, allowed redirect URLs, and Auth rate limits must be configured and tested in the Supabase Dashboard.

Native password-recovery deep-link handling is pending because this scaffold does not yet contain generated Android/iOS runner projects or final application identifiers. Phone OTP, MFA enrollment/challenges, session/device management, and recovery procedures also remain outstanding.

## User safety and abuse prevention — migration 0006

- Users can block and unblock another account through authenticated RPCs. Block relationships are private to the blocker; clients cannot directly write the table.
- Blocking is enforced for direct conversations at the database message-insert boundary. Either side blocking the other prevents new direct messages and prevents creation of a new direct conversation. Existing history remains visible; blocking does not erase prior messages. Group conversations are not blocked by this rule.
- A helper in the `pearl_private` database schema lets Storage RLS detect reciprocal blocks without exposing another person’s block status as a public RPC. Keep the `pearl_private` schema out of Supabase Data API exposed schemas. Direct-chat media uploads are also rejected for blocked pairs. Group media uploads remain governed by group membership.
- The database limits an account to 6 messages per 10 seconds and 40 per minute, and limits report submissions to 5 per hour. These are starter thresholds and should be reviewed against real usage and abuse telemetry before launch.
- Users can report profiles from a direct chat and report another participant's message by long-pressing it. Reports are visible to the reporter and authorized moderation staff; the admin workflow should review report metadata without granting routine access to private message bodies.
- The mobile app includes a blocked-users management screen to unblock accounts.
- Rate limits are account-based, not device/IP-based. Add edge/network-level controls, anti-automation signals and alerting before a public launch. A report is a moderation signal, not an automatic finding of wrongdoing.
- Moderators, admins and owners can update report status through the audited `review_report` RPC. Direct client UPDATE privileges on reports are revoked so every status change must use this audited path. Each status change writes an audit-log event containing the report ID and new status, not private message content.
