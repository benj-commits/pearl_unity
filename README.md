# Pearl Unity

> Bringing hearts closer, one connection at a time.

Pearl Unity is a free, Ugandan-inspired messaging and communities platform. This monorepo holds everything in one place.

| Part | Folder | Tech | Where it is deployed |
|---|---|---|---|
| Mobile app (Android / iOS) | [`apps/pearl_mobile`](apps/pearl_mobile) | Flutter, Dart, Riverpod | Build locally (APK / store) |
| Flutter web app | [`apps/pearl_mobile`](apps/pearl_mobile) (same code, web target) | Flutter Web | **GitHub Pages** (automatic) |
| Admin website | [`apps/pearl_admin`](apps/pearl_admin) | Next.js 15, TypeScript | **Vercel** (free) |
| Backend | [`supabase`](supabase) | Postgres, Auth, Realtime, Storage, Edge Functions, RLS | Supabase project |

```
pearl-unity/
├── .github/workflows/     CI + GitHub Pages deploy for Flutter web
├── apps/
│   ├── pearl_mobile/      Flutter app (mobile + web)
│   └── pearl_admin/       Next.js admin console
├── packages/              Reserved shared Dart packages
├── supabase/
│   ├── migrations/        0001 … 0012 (apply in order)
│   ├── functions/         push-notification Edge Function
│   └── tests/             pgTAP + session-binding tests
└── docs/                  Setup, deployment, architecture, security, status
```

## Quick start

```bash
# 1. Backend: apply supabase/migrations/0001 … 0012 in order to a development Supabase project

# 2. Flutter app / web
cd apps/pearl_mobile
flutter create --platforms=android,ios,web .     # one-time: generates runner folders
flutter pub get
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY

# 3. Admin website
cd apps/pearl_admin
cp .env.local.example .env.local                 # fill in URL + anon key
npm install
npm run dev
```

Never put a Supabase **service-role** key in the Flutter app, the admin browser bundle, or Git.

## Deploying

Full step-by-step guide: **[docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)**

- Flutter web → GitHub Pages: push to `main`; the workflow in `.github/workflows/deploy-flutter-web.yml` builds and publishes it.
- Admin website → Vercel: import the repo, set Root Directory to `apps/pearl_admin`.

## Honest status

This is a source-complete **foundation**, not a verified production release. Nothing here has been compiled, analysed or run against a live Supabase project yet. Read [docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md) for what is implemented and what is still open (E2EE, calls, guaranteed push delivery, server-side token revocation, etc.).

## Documentation

- [Deployment guide](docs/DEPLOYMENT.md)
- [Local setup](docs/SETUP.md)
- [Project overview](docs/OVERVIEW.md) · [Architecture](docs/ARCHITECTURE.md) · [Security](docs/SECURITY.md)
- [Messaging](docs/MESSAGING.md) · [Phone identity & sessions](docs/PHONE_IDENTITY_AND_SESSIONS.md)
- [Project status](docs/PROJECT_STATUS.md) · [Milestone notes](docs/milestones/) · [Roadmap PDF](docs/reference/)

Created by Benjamin Kizito.
