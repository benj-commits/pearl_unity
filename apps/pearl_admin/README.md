# Pearl Unity Admin

Next.js administration website. It shares the Supabase project with Flutter.

This foundation provides sign-in, server-side admin-role gating and read-only dashboard lists. Sensitive admin mutations must remain server-side and auditable.

## Admin invitations

Admin signup is invite-only. An existing owner/admin sends invitations from **Admin management**. New invitees receive the unified `admin` role and an invitation email.

Configure these server environment variables in the admin app:

- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_ANON_KEY`
- `NEXT_PUBLIC_SITE_URL`
- `SUPABASE_SECRET_KEY` (preferred) or the legacy `SUPABASE_SERVICE_ROLE_KEY`

Never expose the secret/service-role key through a `NEXT_PUBLIC_` variable.

In Supabase **Authentication → URL Configuration**, set the Site URL to the admin website and allow the exact callback URL `https://YOUR_ADMIN_DOMAIN/auth/confirm` (also add `http://localhost:3000/auth/confirm` for local development).

In **Authentication → Email Templates → Invite user**, use a token-hash link so the server can verify the invitation and set SSR session cookies:

```html
<h2>You've been invited to Pearl Unity Admin</h2>
<p>An existing administrator invited you to manage Pearl Unity.</p>
<p><a href="{{ .SiteURL }}/auth/confirm?token_hash={{ .TokenHash }}&type=invite&next=/dashboard">Accept invitation</a></p>
```

The first owner account must be provisioned securely once before invitations can be sent. Do not enable public admin self-registration.
