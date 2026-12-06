# Local setup

## 1. Install tools
Install Flutter stable, Android SDK (for Android builds), Node.js 20.9+, npm, Git and Supabase CLI.

## 2. Configure Supabase
Create a development project. Copy its project URL and public anon/publishable key into local environment configuration. Keep the service-role key out of all client builds.

Review and apply `supabase/migrations/0001_core.sql` to a new development database. Then create one test user using Supabase Auth. To grant that user admin access for local testing, use the SQL editor as the project owner:
```sql
insert into public.admin_roles (user_id, role)
values ('YOUR_AUTH_USER_UUID', 'owner');
```
Do not expose this operation in the public website. Remove test admin access after testing.

## 3. Flutter
See root README. Flutter reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` through `--dart-define`.

## 4. Admin
Copy `.env.local.example` to `.env.local`, set the project URL and public key, then install and run npm scripts.

## 5. Verify
Run Flutter analyze/tests and admin lint/typecheck/tests. Validate RLS with at least two ordinary users and one admin in a non-production project.


## Account security configuration

The mobile client includes email/password registration, a password-reset request screen, email-confirmation resend, password changes for an authenticated session, and sign-out. These flows depend on Supabase Auth settings and email delivery; the app cannot make email verification or password recovery reliable by itself.

In the Supabase Dashboard for the development project:
1. Enable Email as an authentication provider.
2. Enable email confirmations before allowing real users to register.
3. Configure the Site URL and allowed redirect URLs to match the eventual mobile deep-link scheme and web fallback.
4. Configure SMTP for dependable delivery before production; default provider limits are not a production mail service.
5. Set password policy and Auth rate limits appropriate to the deployment.
6. Test signup, confirmation, resend, password recovery, recovery callback, password change, and sign-out with a fresh test account.

The current scaffold has no generated Android/iOS runner projects or configured mobile deep-link scheme. Consequently, the password-reset email request is implemented, but the full native reset-link callback must be completed when the runner projects and final application identifiers are created. Do not mark password recovery production-ready until that callback has been tested on a physical device.

Phone OTP, TOTP MFA enrollment/challenge, trusted-device/session management, and recovery-code handling are not implemented by this milestone. Never put a Supabase service-role key in the Flutter app or Next.js browser bundle.

## Background push notifications (Milestone 11)

This is an FCM/APNs integration foundation, not a delivery guarantee. It sends generic alerts only; no message text, attachment URL, sender name, or credentials are included in push payloads. Tapping a notification opens the relevant conversation when the signed-in session and membership allow it; otherwise it opens Notifications. Foreground alerts use a local notification. Background/terminated display is handled by the operating system from the FCM notification payload.

### Mobile prerequisites

1. Create Android and iOS runner projects from `apps/pearl_mobile` with Flutter (`flutter create --platforms=android,ios .`) using final, stable application identifiers.
2. Create Android and iOS apps in Firebase Console. Add `google-services.json` under `android/app/` and `GoogleService-Info.plist` to the iOS Runner target. Configure the Google Services Gradle plugin in the generated Android project and enable Push Notifications / Background Modes (Remote notifications) for the iOS target.
3. In Firebase Console, upload an Apple APNs authentication key for the iOS app. Confirm the APNs bundle ID matches the iOS app identifier. FCM cannot deliver to iOS until APNs is configured.
4. Run `flutter pub get`, then build/run on physical Android and iOS devices. Android 13+ notification permission and iOS notification permission are requested by the app. Keep Firebase config files out of public source control where project policy requires it; they are app configuration, not service-account credentials.
5. The client creates a random installation identifier in OS-backed secure storage, registers the FCM token through authenticated RPC, and refreshes the server token when FCM rotates it. Sign-out disables this installation's token before destroying the Supabase session. Reinstall/app-data clearing creates a new installation ID; stale FCM tokens are disabled when FCM explicitly reports `UNREGISTERED`.

### Supabase and FCM server setup

1. Apply migrations `0001` through `0010` to a disposable development Supabase project. `device_push_tokens` has RLS enabled and no client table grants; app clients can only register/unregister their own device through authenticated SECURITY DEFINER RPCs.
2. Create a Firebase service account with only the Firebase Cloud Messaging send permission. Store its JSON privately as Supabase Edge Function secret `FIREBASE_SERVICE_ACCOUNT_JSON`; also set `FIREBASE_PROJECT_ID`, `PEARL_PUSH_WEBHOOK_SECRET` (a long random secret), and the standard `SUPABASE_URL` / `SUPABASE_SERVICE_ROLE_KEY` Edge Function secrets. Never place any of these secrets in Flutter, the admin browser bundle, Git, or app config files.
3. Deploy: `supabase functions deploy push-notification --no-verify-jwt` (the function independently checks `x-pearl-webhook-secret`).
4. In Supabase Database Webhooks, create an `INSERT` webhook on `public.notifications` targeting the deployed Edge Function URL. Send JSON payload in the standard Supabase Database Webhook shape (`type`, `table`, `schema`, `record`, `old_record`) and add header `x-pearl-webhook-secret: <same secret>`. Do not include the service-role key in webhook headers.
5. Send a test message between two test accounts with a registered device. Verify token row ownership, generic alert content, foreground local alert, background alert, tap navigation, sign-out revocation, token rotation and invalid-token cleanup. Test Android and iOS separately, including app force-quit and OS notification settings.

### Delivery and privacy limits

- FCM/APNs and device OS settings determine delivery; notifications can be delayed, collapsed, suppressed, or lost. There is no guaranteed delivery, durable push queue, retry scheduler, or delivery receipt in this increment.
- Android/iOS native runner projects and Firebase project credentials are not present in this source archive. Native builds and actual FCM/APNs delivery have not been run here.
- The webhook handles new rows in `public.notifications` (currently generated by the existing message notification trigger). Group invitations are currently shown in-app and do not yet create push notification rows.
- Data payloads contain notification ID, conversation ID and type only. The notification display text is generic. The app must still fetch authorised conversation data from Supabase after opening; a push payload is not proof of membership or authorization.
- The background handler intentionally does not fetch message data or perform Supabase writes. iOS background execution is best-effort and OS-controlled.
- Protect webhook endpoint rate/cost exposure, rotate secrets, monitor Edge Function errors and FCM responses, and add a durable outbox/retry worker before production.
