# Pearl Unity module rollout

This branch adds first-pass implementations for the remaining home modules. It is not a claim that every external media service is already live.

## Mobile modules

- **Calls:** creates authenticated voice/video call requests and shows call history. Live audio/video media transport is not included yet; add a reviewed WebRTC client, call-state signalling, push-call handling, and production STUN/TURN credentials before advertising live calls.
- **Moments:** authenticated text posts, public/private visibility, 24-hour expiry, owner deletion. Image/video upload, viewer lists, reactions, and moderation are follow-up work.
- **Communities:** public community discovery, creation, and joining using the existing community schema. Community posts, moderator tools, invitations, and reporting UI remain follow-up work.
- **Circles:** private circle creation, owner-only membership additions by exact discoverable username, and member-only listing.
- **Translate:** text translation using the MyMemory endpoint. Text is sent to an external provider; do not submit confidential material. Add quotas/provider configuration and a privacy review before high-volume use.
- **Pearl AI:** authenticated mobile invocation of the `pearl-ai` Edge Function. The function checks the caller's Supabase session, validates prompt length, enforces a 20-request daily per-user quota, and keeps the AI provider key server-side.
- **Vault:** private Storage bucket, owner-scoped object paths, metadata records, signed file links, upload and deletion. The bucket and policies are created by migration 0015.
- **Pearl Lite:** securely stored per-device preferences for low-data mode, auto-download, and text-only previews. Individual media flows must read these settings before they reduce network usage.

## Supabase setup (not performed)

1. Verify the exact Pearl Unity Supabase project and current migration history.
2. Review the existing 0014 migration and confirm it is already applied; then apply `0013_connect_people_discovery.sql`, `0015_remaining_modules.sql`, and `0016_circle_rls_helper.sql` in the repository's intended order after 0001-0012.
3. Deploy `supabase/functions/pearl-ai`.
4. Configure Edge Function secrets `PEARL_AI_API_KEY` and optionally `PEARL_AI_MODEL`. Provider usage may incur API charges. Never put provider secrets in Flutter or public build variables.
5. Configure and test the production WebRTC provider and TURN service before enabling live calls.

## Not done

No Supabase migrations were applied, no Edge Function was deployed, no production credentials were added, and no deployment or merge was performed by this change.
