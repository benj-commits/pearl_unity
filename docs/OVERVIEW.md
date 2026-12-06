# Pearl Unity

A clean monorepo foundation for Pearl Unity: a Flutter mobile application, a separate Next.js administration website, and one shared Supabase backend.

## Product decisions
- Scope: a broad communication ecosystem.
- Audience: Uganda and global users from day one.
- Identity: Ugandan-inspired visual identity; do not make the product Uganda-only.
- Business model: free. Do not add subscriptions, paid tiers, or paid business tools.
- Suggested palette: black `#111111`, yellow `#F9D21B`, red `#D92332`, white `#FFFFFF`. Use the colors with restraint and accessible contrast.

## Repository layout
- `apps/pearl_mobile`: Flutter Android/iOS client.
- `apps/pearl_admin`: Next.js admin website.
- `packages/shared_models`: reserved for shared Dart contracts.
- `packages/ui_kit`: reserved for shared Flutter UI.
- `supabase`: database migrations, Edge Functions and tests.
- `docs`: architecture, security, setup and Qwen-reference audit.

## Current implementation status
This repository is a reviewed **foundation scaffold**, not a finished production communication platform. It includes:
- working app entry points and initial navigation structure;
- Supabase client configuration patterns;
- starter authentication and profile flows;
- an admin sign-in gate and server-side role check pattern;
- initial database tables and RLS policies for the foundation;
- documentation and test placeholders.

Messaging now includes direct and group conversations, group/member management, realtime text messaging, private image/document attachments, voice-note recording/playback, and read receipts. These are implemented in source but still require Flutter builds and live Supabase/RLS/Storage verification. E2EE, calls, push notifications, translation, AI, vault recovery, and full production moderation remain future work. User safety now includes block/report controls and database-enforced starter rate limits, pending live verification. The UI must not claim unverified functionality is production-ready.

## Prerequisites
- Flutter stable and Dart SDK compatible with the installed Flutter version.
- Node.js 20.9+ and npm.
- A Supabase project (do not commit credentials).
- Git.

## Configure environment
1. Copy `.env.example` to `.env` for local reference. Flutter's public Supabase URL and anon/publishable key are supplied at build/run time with `--dart-define`.
2. Copy `apps/pearl_admin/.env.local.example` to `apps/pearl_admin/.env.local`.
3. Put only the Supabase project URL and anon/publishable key in client environments.
4. The Supabase service-role key is server-only. Never put it in Flutter, browser code, source control, screenshots or shared prompts.

## Run the Flutter app
```bash
cd apps/pearl_mobile
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_OR_PUBLISHABLE_KEY
```

Without the defines, the app starts in a local configuration-error state rather than crashing.

## Run the admin website
```bash
cd apps/pearl_admin
cp .env.local.example .env.local
npm install
npm run dev
```
Open `http://localhost:3000`.

## Database
Review the SQL in `supabase/migrations` before applying it. For a new empty Supabase project, apply `0001_core.sql`, `0002_messaging.sql`, then `0003_group_messaging.sql`, `0004_media_and_read_receipts.sql`, `0005_attachment_integrity.sql`, `0006_user_safety.sql`, and `0007_notifications_presence.sql`, then `0008_message_controls.sql` in numeric order using the Supabase CLI or SQL editor. The third migration adds group metadata, roles, trusted membership RPCs, and group permission enforcement. The fourth adds private message media storage, voice-note metadata and read receipts. Do not run unreviewed Qwen SQL snippets.

## Quality checks
```bash
# Flutter
cd apps/pearl_mobile
flutter analyze
flutter test

# Admin
cd apps/pearl_admin
npm run lint
npm run typecheck
npm test
```

## Security notes
- RLS is enabled on user-facing tables in the starter migration.
- Admin membership is checked on the server using the authenticated user's ID.
- No service-role key is used in browser code.
- Admin actions that mutate sensitive data must be implemented as audited server-side operations.
- The starter does not implement E2EE. Do not describe messages or media as end-to-end encrypted.
- Message attachments are stored in a private Supabase Storage bucket with membership-scoped policies and expiring signed URLs.
- Voice notes require microphone permission on Android/iOS; see `docs/MESSAGING.md` for native permission declarations and tests.
- Read receipts update when a member opens the active conversation; group `Seen` means at least one other member has read the message.
- Do not store call-provider secrets or AI/translation provider keys in client applications.


### Latest security milestone

Migration `0005_attachment_integrity.sql` enforces attachment path ownership and metadata integrity. Supabase pgTAP regression tests are in `supabase/tests/messaging_security.test.sql`; run them locally with `supabase test db` after starting the local Supabase stack.


## Account security progress

The mobile app now includes email/password signup validation, password-reset email requests, email-confirmation resend, authenticated password changes, and device sign-out. See `docs/SETUP.md` for required Supabase Auth configuration and important limitations. Phone OTP, MFA, device/session management, and native password-reset deep-link completion remain future work.


### User safety milestone

Migration `0006_user_safety.sql` adds blocking, unblocking, private blocked-user listing, direct-chat send/upload enforcement, message velocity limits (6 per 10 seconds and 40 per minute), and a report limit (5 per hour). Flutter adds block/report actions in direct chats, long-press message reporting, and blocked-user management under Account & security. Run `supabase test db` after applying all eight migrations.


Migration `0007_notifications_presence.sql` adds private in-app message notifications, notification preferences, and app-lifecycle online/last-seen presence. The Flutter Chats screen shows an unread badge and opens a notification center. Operating-system push delivery is not part of this milestone. Typing indicators use ephemeral Realtime broadcasts and are not stored in the database.


Migration `0008_message_controls.sql` adds author-checked edit and soft-delete RPCs. Text messages can be edited for 15 minutes; messages can be soft-deleted for 24 hours. Clients cannot directly update message rows. Long-press your own message to edit or delete it; long-press another participant's message to report it. Deleted messages remain as tombstones. Attachment object cleanup is not yet automated.

## Push notification setup
See `docs/SETUP.md` → **Background push notifications (Milestone 11)** for native Firebase configuration, APNs setup, Supabase migration/function deployment, webhook configuration, privacy boundaries and device test checklist. Push delivery is best-effort and requires external Firebase/APNs configuration.


## Milestone 12 — Phone identity and device sessions
See `docs/PHONE_IDENTITY_AND_SESSIONS.md` for Supabase SMS provider setup, migration 0011, limitations and verification commands.
