# Pearl Unity Admin

Next.js administration website. It shares the Pearl Unity Supabase project with the Flutter app.

## Supabase configuration

Create `.env.local` in `apps/pearl_admin/` (copy `.env.local.example`) and set:

- `NEXT_PUBLIC_SUPABASE_URL=https://hrdqyjwfeleymqnlthpp.supabase.co`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` to the **publishable** key from the Pearl Unity Supabase project's API Keys page.

For older projects, `NEXT_PUBLIC_SUPABASE_ANON_KEY` is accepted as a fallback. If both are set, the publishable key takes precedence.

Restart the Next.js dev server after changing environment variables. For a hosted deployment, add the same two variables to the hosting provider's environment settings and trigger a new deployment.

**Never put a Supabase `service_role` or secret key in a `NEXT_PUBLIC_` variable, source file, or browser bundle.** The admin website uses the publishable key with the signed-in user's session and database row-level security.

## Access control

The website requires a valid Supabase Auth session and a matching row in `public.admin_roles` for the signed-in user's auth ID. Signing in alone does not grant admin access. Add an admin role only through the reviewed, authorized server-side process; do not disable RLS to make the dashboard load.

This foundation provides sign-in, server-side admin-role gating and read-only dashboard lists. It intentionally does not expose suspend/delete or other sensitive mutations until server-side audit logging, MFA and integration tests are implemented.

See root README and `docs/SECURITY.md`.
