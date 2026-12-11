# Messaging module — foundation release

## Included
- Direct conversation creation through a server-side PostgreSQL RPC.
- Group creation, details, participant selection, member management and role controls through trusted backend RPCs.
- Conversation membership checks.
- Message insert/read policies.
- Supabase Realtime publication for messages.
- Flutter conversation list, discoverable-user search, direct chat and message composer.
- Admin messaging oversight page with a reports-led privacy boundary.

## Important limitations
- Message bodies are stored as plaintext in the database in this release.
- This is not end-to-end encrypted. Do not describe it as E2EE.
- Typing indicators, push notifications, message editing/deletion, and blocking are not included yet. Private media attachments, voice notes and read receipts are implemented in migration 0004; their live behavior still requires verification.
- Direct-chat creation only accepts recipients who opted into discoverability; search matches display name. Group invitations currently apply the same discoverability requirement.
- The admin interface does not provide an unrestricted private-message viewer.
- Realtime and RLS behavior must be tested on the actual Supabase project.

## Apply
Apply `0001_core.sql`, then `0002_messaging.sql`, then `0003_group_messaging.sql` to a new development Supabase project. Enable Realtime for the `messages` table if the publication is not already available in the project.

## Test with two accounts
1. Register two test users.
2. Set `profiles.is_discoverable = true` for the recipient using the SQL editor for test setup.
3. Sign in as user A, open Chats and search for user B.
4. Start the conversation and send a message.
5. Sign in as user B on a second device/session and verify the conversation appears and the message arrives.
6. Attempt to query messages as a third non-member account; RLS must return no rows.
7. Verify that a user cannot create a conversation membership for another user through direct client table inserts.
8. Sign in as an authorised admin and verify the website shows the messaging oversight page but does not expose private message bodies.

## Before public launch
Implement independent security review, spam/rate limiting, block/report flows, privacy policy, retention/deletion controls, and a reviewed E2EE design if end-to-end encryption is a product requirement.

## Group messaging module (migration 0003)

Apply `supabase/migrations/0003_group_messaging.sql` after `0001_core.sql` and `0002_messaging.sql`.
The mobile Chats screen now includes a group-create action. Group creation supports a 2–80 character name,
optional description (up to 500 characters), and 1–99 selected additional users (100 members including
its creator). People must have opted into profile discovery before they can be selected.

Group details show the description, member count, each member's role, and management actions. The creator
is the owner. Owners can edit group details, add members, promote members to admin, remove admin status,
and remove non-owner members. Admins can edit details, add members, and remove regular members; they cannot
remove the owner or another admin. Members can leave; the owner must transfer ownership before leaving.
All group mutations are enforced by SECURITY DEFINER RPCs and direct client writes to conversation membership
and conversation metadata are revoked. Message visibility remains governed by conversation membership RLS.

### Group verification checklist

1. Apply migrations in order: `0001_core.sql`, `0002_messaging.sql`, `0003_group_messaging.sql`.
2. Create at least three test accounts. Set `profiles.is_discoverable = true` for the users who should appear in search.
3. Sign in as account A, create a group with B and C, and verify all three accounts can open the group and exchange realtime text messages.
4. As the owner, rename the group, update its description, add a fourth discoverable account, promote B to admin, then demote B.
5. As an admin, verify group details and adding/removing regular members work; verify admin cannot remove the owner or another admin.
6. As a regular member, verify admin controls are absent and the member can leave.
7. Attempt RPC calls as a non-member and direct inserts/updates/deletes against membership and conversation metadata; they must be rejected.
8. Verify a user who is not a member cannot read the conversation or its messages, including through Realtime.
9. Verify the group owner cannot leave until an ownership-transfer workflow exists. Ownership transfer is intentionally not implemented in this milestone.

The current messaging implementation still stores message bodies as ordinary text and is **not end-to-end encrypted**.
This group module does not implement group key management, invitations/acceptance, or ownership transfer. Private
attachments, voice notes and read receipts are added by migration 0004. Do not treat the combined milestones as
production-ready until migrations and cross-user RLS/Storage tests pass in a configured Supabase project.

## Media sharing, voice notes and read receipts (migration 0004)

Apply `supabase/migrations/0004_media_and_read_receipts.sql` after migrations 0001–0003.

Included in the Flutter client:
- Upload a single image or supported document/audio/video file up to 15 MB.
- Private Supabase Storage bucket `pearl-message-media`; object paths are scoped to the conversation and uploader.
- Short-lived signed URLs (one hour) are created only when a member opens an attachment. Images render in the chat; other files open through the device's external handler.
- Record an AAC voice note from the microphone, send it to the private bucket, and play it through an expiring signed URL. Voice notes are limited to five minutes and 15 MB.
- Mark incoming messages as read when the conversation is opened/received in the active chat. Senders see `Seen` when another member has read a message; group receipts indicate that at least one other member has read it.
- Receipt rows are visible only to the recipient and the sender of the related message. The admin portal does not expose message bodies or attachment content.

Supported file formats are JPEG, PNG, WebP, GIF, PDF, TXT, CSV, ZIP, DOC, DOCX, XLSX, PPTX, MP3, M4A, OGG, WebM and MP4. Unsupported formats are rejected by the client; the bucket also enforces its MIME allowlist and 15 MB limit.

### Device permissions
- Android: add `android.permission.RECORD_AUDIO` to the app manifest. File selection uses the platform picker and does not require broad storage access.
- iOS: add `NSMicrophoneUsageDescription` to `Info.plist` with a clear reason such as `Pearl Unity uses the microphone to record voice messages.`
- The Flutter starter directory currently contains Dart source only; add these platform declarations when generating/adding the Android and iOS runner projects.

### Media and receipt verification checklist
1. Apply all four migrations to a disposable Supabase development project.
2. Confirm `pearl-message-media` exists and is private. Confirm an unauthenticated request and a non-member cannot read an object.
3. As a conversation member, upload an image and PDF; confirm the message appears and both open with signed URLs.
4. Try an unsupported extension and a file larger than 15 MB; the client should reject them. Also verify the Storage bucket independently rejects disallowed MIME types and oversize uploads.
5. Record a short voice note, send it, and play it from the receiving account. Verify microphone permission denial is handled gracefully.
6. Open the conversation from a second member account. Confirm the sender's receipt stream updates to `Seen`.
7. Confirm a third, non-member account cannot query messages, receipts or Storage objects for the conversation.
8. Confirm an admin account cannot browse message bodies or attachment objects merely by having an admin role.

### Known limitations
- Message bodies and uploaded media are stored without end-to-end encryption. Private Storage access controls and signed URLs are not a substitute for E2EE.
- Read receipts are updated when a user opens the active conversation; this milestone does not yet provide a separate background delivery service or push delivery guarantees.
- In groups, `Seen` means at least one other member has read the message; per-member read lists are not yet shown.
- Media upload progress, resumable uploads, image compression, video playback inside the app, attachment deletion/retention controls, orphan-object cleanup after a failed message insert, and background voice recording are not included. Clients intentionally have no Storage delete policy; orphan cleanup must be performed by a trusted server-side retention job.
- The mobile project has not been compiled in this environment. Confirm plugin compatibility, native permission declarations and runtime behavior on physical Android/iOS devices before release.


## Typing indicators

Typing indicators use ephemeral Supabase Realtime broadcast events on a conversation-specific channel. The payload contains only the sender user ID and a boolean typing state; message text is never broadcast and typing state is not persisted. The client sends a stop event after a short idle period, when a message is sent, and when the chat screen is disposed. Realtime availability and authorization behavior must be verified in the target Supabase project before production use.


## Group invitations and ownership

Group admins can invite discoverable users. Invitations are private to the inviter and invitee, expire after seven days, and can be accepted or declined by the invitee; admins can revoke pending invitations through the database RPC. Acceptance inserts membership through a SECURITY DEFINER function and checks the group capacity. The group owner can transfer ownership only to an existing member; the previous owner becomes an admin in the same transaction. Apply migration `0009_group_invitations_ownership.sql`. These are in-app invitations; push delivery is a later milestone.

## Offline text outbox

Text messages that fail due to connectivity exceptions are retained in account-scoped platform secure storage. The chat retries that conversation's queue on entry and when the connectivity plugin reports a restored network, and users can manually retry from the pending-message banner. Client-generated UUIDs are used as message primary keys so a retry after an ambiguous network timeout can confirm whether the original insert committed. The queue is limited to 500 messages per account. Server authorization, RLS, blocked-user and rate-limit errors are not treated as offline failures.

Only text messages are queued. Media/voice uploads need a live connection. This is not background delivery, and queued plaintext is protected by platform secure storage but is not E2EE. Native Android/iOS runner generation and device-level plugin verification remain required.

## Offline archive and media cache

The Flutter client now has an encrypted, account-scoped local cache backed by Hive CE. Native Flutter targets use local app storage and Flutter Web uses browser IndexedDB. The per-account AES key is stored separately through Flutter Secure Storage.

- The conversation list and each opened conversation's message history are cached after successful Supabase reads. The app can return those saved records when a read fails because of a socket, HTTP client, or timeout connectivity error.
- The message stream emits the last saved conversation history before listening for live Supabase updates. New live snapshots replace the local cached snapshot.
- Images and voice notes are fetched through a Supabase signed URL the first time they are opened/played and then stored in the encrypted account cache. Subsequent image rendering and voice playback can use the local bytes without a network request.
- Attachment metadata remains in the message record; cached bytes are keyed by the private Storage object path and scoped to the signed-in account. A metadata index also records the filename, MIME type, source conversation, byte size and local download time.
- The existing text outbox remains separate in platform secure storage and retries pending text when connectivity returns.

### Offline media library and remaining work

- The Chats screen links to an Offline media library that lists locally cached attachments, shows their type, size and saved time, and calculates total local storage used.
- Users can remove one local copy or clear all local media. These actions never delete the original message or cloud object.
- Cached images can be previewed in-app, voice/audio files can be played from local bytes, and text files can be read offline. Other formats remain encrypted and retained locally; their normal external viewer still requires a signed URL and a connection.
- The first-time fetch of a conversation or media item still requires connectivity. A new device cannot show content it has never synchronised or downloaded.
- This milestone does not yet provide a full background sync worker, resumable/offline media upload queue, conflict resolution for concurrent edits, or guaranteed cross-device push delivery. PDF and office-document in-app preview, configurable storage quotas/retention, and automatic cleanup policies also remain future work.
- Local cache encryption protects data at rest on supported platforms but is not end-to-end encryption. Supabase remains the server source of truth; RLS still controls online reads.
- Verify offline behaviour on physical Android/iOS devices and supported browsers, including account switching, logout, storage pressure, and loss of group membership, before public release.
