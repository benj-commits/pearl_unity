# Architecture

## Applications
1. `apps/pearl_mobile`: Flutter client for end users.
2. `apps/pearl_admin`: Next.js App Router administration site.

## Shared services
Supabase provides PostgreSQL, Auth, Realtime, Storage and Edge Functions. Both clients use the same project, but each receives only the public client key. PostgreSQL RLS remains the authority for user data access.

## Dependency direction
Presentation -> feature repository -> Supabase client / typed models. Keep direct database calls out of UI widgets. Admin privileged mutations must go through server-side handlers that authenticate the user, check role, validate input, write an audit event and then perform the operation.

## Trust boundaries
- Flutter app: untrusted client.
- Admin browser: untrusted client.
- Next.js server: trusted only after validating Supabase session and role.
- Supabase database: enforce RLS even if clients are modified.
- Service-role credentials: server-only, never shipped to either app.

## Feature boundaries
Each Flutter feature owns `data`, `domain` (when useful), and `presentation`. Shared UI and shared contracts live in packages only when genuinely reused.
