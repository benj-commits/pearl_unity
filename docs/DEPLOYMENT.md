# Deployment guide

Two things get deployed from this one repository:

1. **Flutter web app** → GitHub Pages (static files, automated by GitHub Actions)
2. **Admin website** → Vercel (Next.js needs a server runtime for its login middleware and server actions, so it **cannot** run on GitHub Pages)

Both read the same Supabase project. Use a development project first.

---

## 0. Push the code to GitHub

```bash
cd pearl-unity
git init
git add .
git commit -m "Pearl Unity: clean monorepo (M1-M13 consolidated)"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/pearl-unity.git
git push -u origin main
```

Tip: run `npm install` once inside `apps/pearl_admin` and commit the generated `package-lock.json`, and run `flutter pub get` inside `apps/pearl_mobile` and commit `pubspec.lock`, so builds are repeatable.

## 1. Supabase (backend)

1. Create a Supabase project.
2. Apply migrations 0001 through 0017 in order on a new development project. The existing Pearl Unity project has a manually reconciled live schema and no migration-history baseline; do not run a blind supabase db push against it. See the Live Supabase reconciliation section in PROJECT_STATUS.md.
3. Grant yourself admin access (SQL editor, as project owner):
   ```sql
   insert into public.admin_roles (user_id, role)
   values ('YOUR_AUTH_USER_UUID', 'owner');
   ```
4. Authentication → URL Configuration:
   - Site URL: your Flutter web URL (step 2).
   - Redirect URLs: add the Flutter web URL and your Vercel admin URL (step 3).
5. Copy the **Project URL** and the **anon / publishable key**. Do **not** use the service-role key anywhere below.

## 2. Flutter web → GitHub Pages

1. GitHub repo → **Settings → Secrets and variables → Actions → New repository secret**:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
2. **Settings → Pages → Build and deployment → Source: GitHub Actions**.
3. Push to `main` (or run **Actions → Deploy Flutter web to GitHub Pages → Run workflow**).
4. Your app appears at `https://YOUR_USERNAME.github.io/pearl-unity/`.

The workflow generates the web runner with `flutter create --platforms=web .` (it never overwrites `lib/` or `pubspec.yaml`), builds with `--base-href /<repo-name>/`, and adds a `404.html` fallback.

Run it locally instead:
```bash
cd apps/pearl_mobile
flutter create --platforms=web .
flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

**Web limitations to expect**
- Push notifications (Firebase) are skipped on web by design.
- The code was written mobile-first and has never been compiled. Voice-note recording, file picking and secure storage may need web-specific fixes on first build. Run `flutter analyze` and `flutter build web` and fix what they report.

## 3. Admin website → Vercel

1. Go to vercel.com → **Add New → Project** → import the GitHub repo.
2. **Root Directory:** `apps/pearl_admin` (Framework preset: Next.js is auto-detected).
3. Environment variables:
   - `NEXT_PUBLIC_SUPABASE_URL`
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY`
4. Deploy. Add the resulting `https://….vercel.app` URL to Supabase redirect URLs (step 1.4).
5. Sign in with the user you added to `admin_roles`.

## 4. Android / iOS app

### Download an Android APK with GitHub Actions

1. In GitHub, open **Settings → Secrets and variables → Actions** and add repository secrets:
   - `SUPABASE_URL`: your Supabase project URL (for example, `https://YOUR_PROJECT.supabase.co`).
   - `SUPABASE_ANON_KEY`: your project's public anon/publishable key.
2. Push a change under `apps/pearl_mobile/` to `main`, or run **Actions → Build Android APK → Run workflow**.
3. Open the completed workflow run, then download the `pearl-unity-android-apk` artifact.

The workflow generates the Android runner and embeds these values with Flutter `--dart-define`; the app reads them through `AppConfig`. The generated Android application ID is `com.pearlunity.pearl_mobile`. Choose an application ID you control before distributing store releases.

The anon/publishable key is public client configuration and can be extracted from the APK. Protect data with Supabase RLS and never use a service-role key in the mobile app or workflow. The app can connect only if the project URL/key are valid and the required migrations have been applied. Firebase push notifications require separate Firebase Android configuration; Supabase secrets alone do not enable push. See the "Background push notifications" section in [SETUP.md](SETUP.md).

For a local release build:
```bash
cd apps/pearl_mobile
flutter create --platforms=android --project-name pearl_mobile --org com.pearlunity .
flutter build apk --release --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```

Push notifications additionally need Firebase configuration and the Edge Function. See the "Background push notifications" section in [SETUP.md](SETUP.md).

## Checklist before real users

- [ ] `flutter analyze` and `flutter test` pass
- [ ] `npm run lint`, `npm run typecheck`, `npm test`, `npm run build` pass in `apps/pearl_admin`
- [ ] `supabase test db` passes on a disposable project
- [ ] Email confirmation + SMTP configured in Supabase Auth
- [ ] Admin MFA plan in place (not yet implemented)


## Live project reconciliation note (2026-12-11)

The connected Pearl Unity Supabase project was inspected and repository migrations 0013–0017 were reviewed and applied in order. The live database now has Connect discovery, Moments, Circles, call-history records, Vault files and Pearl AI quota foundations. All six new public tables have RLS enabled; the Vault bucket is private; call-session direct UPDATE is denied.

Additional hardening added restrictive active-Pearl-session policies to Moments, Circles, circle membership, call sessions and Vault files. Circle helpers and Pearl AI quota consumption check the active device session. The RLS auto-enable event trigger remains active, but direct function execution is revoked from API roles. Five notification/presence policies were optimized.

Important: the existing project had no Supabase migration-history table and returned no recorded migrations despite having a substantial live schema. These changes were applied directly after review and did not create migration-history entries. Do not run a blind supabase db push or replay migrations 0001–0012. Reconstruct a verified baseline from the actual live schema and test the full migration chain on a disposable project first.

The push-notification and pearl-ai Edge Functions are deployed and ACTIVE, but are not operational until their server-side secrets are configured. Push requires PEARL_PUSH_WEBHOOK_SECRET, FIREBASE_PROJECT_ID and FIREBASE_SERVICE_ACCOUNT_JSON plus a Database Webhook on public.notifications. Pearl AI requires PEARL_AI_API_KEY. Enable leaked-password protection in Supabase Auth settings. See PROJECT_STATUS.md for the full audit findings and outstanding verification.

## Latest verification (2026-12-11)

- Flutter CI (analyze and tests): passed.
- Admin CI (lint, typecheck, tests and production build): passed.
- Flutter Web build and GitHub Pages deployment: passed.
- Supabase disposable local migration and database regression tests: passed.
- Android APK build: blocked before compilation because the Supabase API probe returned HTTP 401. Both secrets are present but at least one value is not accepted. Update the GitHub Actions repository secrets SUPABASE_URL and SUPABASE_ANON_KEY to the current project URL and publishable/anon key, then rerun. Do not expose secret values in logs or source.

The live database now has zero unindexed single-column foreign keys after adding covering indexes. The duplicate messages conversation/created index was removed. The advisor reports 27 currently unused indexes; these statistics are expected to be noisy in a very low-volume development project, so do not remove indexes solely on that basis.
