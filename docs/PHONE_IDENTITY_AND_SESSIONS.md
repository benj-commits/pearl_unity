# Phone identity, recovery and device sessions (Milestone 12)

## Included
- International E.164 phone-number validation in Flutter.
- Supabase SMS OTP send/verify flow for phone-based account creation or sign-in.
- SMS OTP recovery flow for an existing phone-linked account, followed by password update.
- Secure local random device key stored with `flutter_secure_storage`.
- Supabase device-session registry with authenticated RPCs to register, list and mark other sessions revoked.
- Account Security links for phone verification and session review.

## Supabase setup (development only)
1. Configure an SMS provider in Supabase Auth and set allowed countries, rate limits, OTP expiry and templates. SMS provider charges may apply to the operator; Pearl Unity remains free to users.
2. Apply migrations `0001` through `0011` to a disposable development project. Do not run against production without review and backup.
3. Configure Auth Site URL / redirect URLs and phone OTP policies for your own environments. No credentials are included here.

## Important boundaries
- Phone OTP uses Supabase Auth. Phone sign-up may create a passwordless account; users can set a password in Account & Security after authentication.
- The recovery screen uses `shouldCreateUser: false` and gives a generic send response to reduce account enumeration. Supabase provider configuration and rate limiting remain essential.
- `device_sessions` is an application-level registry, not the authoritative Supabase Auth refresh-token/session store. Marking another session revoked does **not** instantly invalidate an already-issued access token. A production-grade remote logout requires a trusted server-side Supabase Auth Admin integration, token/session revocation design, and enforcement for protected API requests. No service-role key belongs in the mobile app.
- Device labels are generic; no IMEI, advertising ID, precise location or hardware fingerprint is collected.
- Email sign-in remains supported. Existing email reset flow remains unchanged.
- Phone number changes, phone unlinking, MFA/TOTP, recovery codes, SIM-swap risk controls, device trust challenges and admin-assisted recovery are not implemented.

## Tests and verification
- Flutter unit tests are provided for E.164 validation. Run `cd apps/pearl_mobile && flutter pub get && flutter test`.
- SQL privilege/schema assertions are provided in `supabase/tests/phone_identity_sessions.test.sql`; run pgTAP after migrations on a disposable Supabase test database.
- This archive was source-inspected and ZIP-tested only. Flutter/Dart, Supabase CLI and PostgreSQL client were unavailable in the build environment, so no Dart analyzer, Flutter tests, migration execution, pgTAP, live SMS or device tests are claimed.
