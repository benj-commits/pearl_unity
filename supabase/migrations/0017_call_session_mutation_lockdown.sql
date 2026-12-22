drop policy if exists call_sessions_update_participant on public.call_sessions;
revoke update on table public.call_sessions from public, anon, authenticated;
-- Call sessions currently support authenticated requests and read-only history.
-- Do not let either participant rewrite the other participant call record.


-- Participant-only call state transitions. Direct table UPDATE remains revoked.
create or replace function public.respond_to_call(
  target_call_id uuid,
  requested_action text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  call_row public.call_sessions%rowtype;
  next_status text;
begin
  perform pearl_private.assert_current_pearl_session();
  if actor_id is null then
    raise exception using errcode = '42501', message = 'Authentication required';
  end if;
  if requested_action not in ('accept', 'decline', 'cancel', 'end') then
    raise exception 'Invalid call action';
  end if;

  select * into call_row
  from public.call_sessions
  where id = target_call_id
  for update;

  if not found or actor_id not in (call_row.caller_id, call_row.callee_id) then
    raise exception using errcode = '42501', message = 'Call unavailable';
  end if;

  if requested_action = 'accept' and actor_id = call_row.callee_id and call_row.status = 'requested' then
    next_status := 'accepted';
  elsif requested_action = 'decline' and actor_id = call_row.callee_id and call_row.status = 'requested' then
    next_status := 'declined';
  elsif requested_action = 'cancel' and actor_id = call_row.caller_id and call_row.status = 'requested' then
    next_status := 'cancelled';
  elsif requested_action = 'end' and call_row.status = 'accepted' then
    next_status := 'ended';
  else
    raise exception using errcode = '22023', message = 'This call action is not allowed in the current state';
  end if;

  update public.call_sessions
     set status = next_status,
         ended_at = case when next_status in ('declined', 'cancelled', 'ended') then now() else null end
   where id = target_call_id;

  return next_status;
end;
$$;

revoke all on function public.respond_to_call(uuid, text) from public, anon;
grant execute on function public.respond_to_call(uuid, text) to authenticated;
