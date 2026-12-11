# Pearl Unity — Full Ecosystem Delivery Roadmap

This roadmap turns the full Pearl Unity product ambition into implementation tracks with testable acceptance criteria. It is deliberately staged: features that affect identity, privacy, message integrity, money, or encryption must not be represented as complete until their backend, client, operational controls, and tests are complete.

## Product principles

- One Pearl Unity identity across Flutter mobile/web and the Next.js admin portal.
- Supabase is the shared source of truth; PostgreSQL RLS is the authorization boundary.
- Offline-first reads and queued writes must reconcile safely when connectivity returns.
- Private message content is not exposed to administrators by default.
- Low-data behavior, accessibility, localization, and Android-first device constraints are first-class requirements.
- No feature is production-ready based on UI alone; require automated tests, security checks, and device/runtime verification.

## Track 0 — Release foundations (P0)

- [ ] Reconcile the live Supabase schema with checked-in migrations and establish a verified baseline. Do not replay historical migrations blindly.
- [ ] Fix Android workflow's Supabase API probe by updating repository Actions secrets outside chat, then rerun the APK workflow.
- [ ] Complete phone OTP/email verification, password recovery deep links, session/device management, and admin MFA/recovery.
- [ ] Configure and test push delivery secrets and the notifications database webhook.
- [ ] Add structured error reporting, uptime checks, privacy-safe operational metrics, backup/restore drills, and incident runbooks.
- [ ] Add end-to-end tests for sign-up, two-user messaging, group roles, attachments, offline reopen, report handling, and account/session revocation.
- [ ] Resolve dependency/security advisories and enable leaked-password protection after reviewing Auth impact.

Acceptance: clean CI, successful Android and Flutter Web builds, verified admin deployment, tested RLS on disposable environments, and documented recovery procedures.

## Track 1 — Reliable messaging and offline sync (P0)

- [ ] Durable outbox for text, media, and voice messages with idempotency keys, retry/backoff, upload progress, and cancellation.
- [ ] Reconcile pending/sent/delivered/read/failed states across devices.
- [ ] Resumable media upload/download, configurable cache limits, cache eviction, and storage usage controls.
- [ ] Conflict-safe message edits/deletes, retry after account switching, and explicit sync status.
- [ ] Canonical phone normalization (E.164) so Uganda local 07… and +2567… forms resolve consistently without exposing phone numbers.
- [ ] Advanced search for conversations, messages, attachments, names, and phone numbers, with privacy-respecting server-side filtering.
- [ ] Message scheduling, pinning, replies, forwarding, reactions, polls, drafts, folders, and disappearing-message policies.
- [ ] Multi-device sync and session/device revocation UX.

Acceptance: airplane-mode tests, process-kill/restart tests, duplicate-submit tests, account-switch tests, storage-pressure tests, and cross-device consistency tests pass.

## Track 2 — Security and trust (P0)

- [ ] Select and independently review a proven end-to-end encryption protocol and audited implementation; do not invent cryptography.
- [ ] Key lifecycle, device verification, identity changes, group membership changes, multi-device key management, and encrypted backup/recovery.
- [ ] Two-step verification, passkeys where supported, secure account recovery, and session alerts.
- [ ] Abuse controls: IP/edge rate limits, spam detection, scam reporting, appeals, moderator queues, and evidence retention policy.
- [ ] Privacy controls for discoverability, last seen, presence, read receipts, profile fields, and blocking.
- [ ] Data export, account deletion, retention schedules, and privacy policy.

Acceptance: independent threat model and security review, adversarial RLS tests, key lifecycle tests, and documented user-facing security guarantees. Do not claim E2EE until this track is independently verified.

## Track 3 — Calls and live communication (P1)

- [ ] Select a supported WebRTC/calling provider and evaluate Uganda connectivity, cost, TURN availability, privacy, and regional reliability.
- [ ] One-to-one audio/video calls, ringing, accept/decline, busy/missed states, call history, and push wake-up.
- [ ] Group calls, participant controls, mute/camera switching, reconnect handling, and network-quality adaptation.
- [ ] Screen sharing where supported, permission flows, and data-saving audio-only mode.

Acceptance: real device-to-device calls over Wi-Fi and mobile data, weak-network recovery, background/foreground transitions, and provider outage handling tested. Existing call-session records/actions are signaling foundations only, not live media.

## Track 4 — Social and community (P1)

- [ ] Pearl Moments: photo/video/text stories, 24-hour expiry, audience lists, replies, reactions, and reporting.
- [ ] Communities and channels: discovery, private/public access, announcements, roles, moderation, events, pinned resources, polls, and notifications.
- [ ] Circles: finish member UX, invitations, ownership, privacy, and notification workflows.
- [ ] Rich profile controls, content moderation, and accessible feed experience.

Acceptance: role matrix and visibility tests, expiry/retention jobs, abuse/report flows, notification preferences, and load tests.

## Track 5 — Pearl AI and language (P1/P2)

- [ ] AI assistant with explicit opt-in, clear data handling, usage limits, safety controls, and per-feature privacy settings.
- [ ] Conversation summaries, voice-note transcription, message drafting, and chat-history search.
- [ ] Translation for English, Luganda, Swahili, Runyankole, Acholi and other languages based on quality validation.
- [ ] On-device/low-bandwidth options where feasible; show uncertainty and allow correction.

Acceptance: evaluation datasets reviewed by fluent speakers, consent controls, prompt/data retention policy, abuse testing, and cost monitoring. Never send private chat content to AI without clear user action and disclosure.

## Track 6 — Pearl Vault (P1)

- [ ] Private file library with folders, tags, previews, search, and offline pinning.
- [ ] Client-side encryption and recovery-key design, file integrity checks, quotas, and retention controls.
- [ ] Secure sharing with expiry/revocation and explicit recipient permissions.
- [ ] Export, deletion, and account recovery workflows.

Acceptance: object access/RLS tests, encryption/key recovery tests, large-file/resume tests, and deletion verification.

## Track 7 — Pearl Business and Wallet (P2)

- [ ] Business profiles, catalogues, product/service listings, customer support inbox, quick replies, and order enquiries.
- [ ] Merchant onboarding, business verification, role delegation, and audit logs.
- [ ] Wallet is a separate regulated integration track: first support payment requests and transaction references through licensed providers; no stored-value wallet or custody without legal/compliance review.
- [ ] Mobile-money integrations (provider-dependent), reconciliation, refunds/disputes, fraud controls, receipts, and clear fees.

Acceptance: provider sandbox certification, security review, legal/compliance approval for each market, reconciliation tests, and operational support process. Do not store payment credentials or claim payments work before provider certification.

## Track 8 — Admin and operations (P0/P1)

- [ ] Live dashboard metrics for registrations, active users, communities, reports, delivery health, storage, and function errors.
- [ ] User verification/suspension/appeals with reason codes and audited actions.
- [ ] Reports triage, moderator assignment, evidence access under least privilege, retention, and export.
- [ ] Community moderation, notification operations, feature flags, service health, and incident controls.
- [ ] RBAC, enforced MFA, admin session management, immutable audit history, and break-glass procedures.
- [ ] Privacy-safe analytics and operational dashboards; no general admin access to private message bodies.

Acceptance: role-based admin tests, audit completeness, export controls, alert tests, and privacy review.

## Track 9 — Quality, accessibility, and growth (continuous)

- [ ] Localization framework, language selection, pluralization, date/number formatting, and right-to-left readiness.
- [ ] Low-data mode, image/video compression, adaptive media download, and battery/network profiling.
- [ ] Screen-reader semantics, text scaling, contrast, keyboard navigation, and reduced motion.
- [ ] Performance budgets, load tests, database indexing review, CDN/media strategy, and capacity planning.
- [ ] Public documentation, support workflows, status page, privacy/terms, and launch checklist.

## External prerequisites and owner actions

These cannot safely be completed by writing code alone:
- Configure GitHub Actions `SUPABASE_URL` and `SUPABASE_ANON_KEY` repository secrets with the current project's public URL/key; never paste secrets into chat.
- Set Supabase Edge Function secrets for push and AI, and configure the notifications database webhook.
- Supply Firebase project/service-account configuration if Firebase push delivery is selected.
- Choose/approve a calling provider and any payment/mobile-money providers; provider accounts, pricing, and legal approvals are required.
- Arrange independent E2EE and security review before making security claims.

## Definition of done for every feature

1. UX exists in Flutter and/or admin where relevant.
2. Database migrations and RLS/storage policies are reviewed and tested.
3. Realtime, offline, retry, and failure behavior are handled.
4. Unit, integration, and authorization tests pass.
5. CI and platform builds pass.
6. Device/runtime verification is recorded.
7. Documentation, privacy disclosures, and operational monitoring are updated.

## Current delivery rule

Deliver one coherent, testable slice at a time. Keep unfinished work explicitly marked. Do not ship placeholder controls, fake dashboard metrics, silent data loss, or claims of encryption/calling/payment capability that the running system does not provide.
