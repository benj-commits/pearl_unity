-- Restrict direct profile reads to self, admins and existing chat peers.
-- Public discovery remains available through the bounded identity projection RPC.
-- The peer check is SECURITY DEFINER because clients can see only their own
-- conversation_members rows; it returns a boolean, not membership details.
-- Keeping it in pearl_private avoids publishing a membership-check RPC.
create or replace function pearl_private.profile_shares_conversation_with(target_user_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
set row_security = off
as $$
  select (select auth.uid()) is not null
    and target_user_id is not null
    and target_user_id <> (select auth.uid())
    and pearl_private.current_pearl_session_is_active()
    and not exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = (select auth.uid()) and b.blocked_id = target_user_id)
         or (b.blocker_id = target_user_id and b.blocked_id = (select auth.uid()))
    )
    and exists (
      select 1
      from public.conversation_members own_membership
      join public.conversation_members peer_members
        on peer_members.conversation_id = own_membership.conversation_id
      where own_membership.user_id = (select auth.uid())
        and peer_members.user_id = target_user_id
    );
$$;

revoke all on function pearl_private.profile_shares_conversation_with(uuid) from public, anon;
grant execute on function pearl_private.profile_shares_conversation_with(uuid) to authenticated;

-- This permissive policy adds chat-peer reads without opening discovery.
create policy "profile_select_self_admin_or_shared_conversation"
on public.profiles as permissive
for select to authenticated
using (
  pearl_private.current_pearl_session_is_active()
  and (
    id = (select auth.uid())
    or public.has_admin_role()
    or pearl_private.profile_shares_conversation_with(id)
  )
);

-- Restrictive composition caps the legacy self-or-discoverable policy and any
-- future permissive policies to the same privacy boundary.
create policy "profile_select_scope"
on public.profiles as restrictive
for select to authenticated
using (
  pearl_private.current_pearl_session_is_active()
  and (
    id = (select auth.uid())
    or public.has_admin_role()
    or pearl_private.profile_shares_conversation_with(id)
  )
);
