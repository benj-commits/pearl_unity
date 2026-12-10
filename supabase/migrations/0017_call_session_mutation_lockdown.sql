drop policy if exists call_sessions_update_participant on public.call_sessions;
revoke update on table public.call_sessions from public, anon, authenticated;
-- Call sessions currently support authenticated requests and read-only history.
-- Do not let either participant rewrite the other participant call record.
