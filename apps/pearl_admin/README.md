# Pearl Unity Admin

Next.js administration website. It shares the Supabase project with Flutter.

This foundation provides password sign-in, registered web sessions, server-side admin-role gating, and TOTP MFA. Admin routes require Supabase Auth AAL2 before the admin role is queried. First-time sign-in requires authenticator enrollment; later sign-ins require a code from a verified factor. The app does not provide recovery codes or self-service factor reset: keep a separately registered authenticator as backup, and use the project owner's account-recovery process if all factors are lost.

The console remains read-only; it intentionally does not expose suspend/delete or other sensitive mutations until server-side audit logging and integration tests are implemented. The enrollment QR is returned only to the authenticated setup screen; raw TOTP seed material is not rendered as text or logged.

See root README and `docs/SECURITY.md`.# Pearl Unity Admin

Next.js administration website. It shares the Supabase project with Flutter.

This foundation provides sign-in, server-side admin-role gating and read-only dashboard lists. It intentionally does not expose suspend/delete or other sensitive mutations until server-side audit logging, MFA and integration tests are implemented.

See root README and `docs/SECURITY.md`.
