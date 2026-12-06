-- Group invitations and safe ownership transfer. Apply after 0008_message_controls.sql.
create table public.group_invitations (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  invited_user_id uuid not null references auth.users(id) on delete cascade,
  invited_by uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','declined','revoked','expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '7 days'),
  responded_at timestamptz,
  constraint group_invitation_not_self check (invited_user_id <> invited_by)
);
create unique index group_invites_one_pending_idx
  on public.group_invitations(conversation_id, invited_user_id) where status = 'pending';
create index group_invites_inbox_idx
  on public.group_invitations(invited_user_id, created_at desc) where status = 'pending';
alter table public.group_invitations enable row level security;
create policy group_invites_read_participants on public.group_invitations
  for select to authenticated using (invited_user_id = (select auth.uid()) or invited_by = (select auth.uid()));
revoke insert, update, delete on public.group_invitations from authenticated;
grant select on public.group_invitations to authenticated;

create or replace function public.invite_group_member(target_conversation_id uuid, target_user_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare actor_id uuid := auth.uid(); invite_id uuid;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if target_user_id is null or target_user_id = actor_id then raise exception 'Choose another user'; end if;
  if not exists (select 1 from public.conversation_members cm join public.conversations c on c.id=cm.conversation_id
    where cm.conversation_id=target_conversation_id and cm.user_id=actor_id and cm.member_role in ('owner','admin') and c.kind='group')
    then raise exception 'Only group admins can invite members'; end if;
  if not exists (select 1 from public.profiles p where p.id=target_user_id and p.is_discoverable=true)
    then raise exception 'User is unavailable for invitations'; end if;
  if exists (select 1 from public.conversation_members where conversation_id=target_conversation_id and user_id=target_user_id)
    then raise exception 'User is already a group member'; end if;
  if (select count(*) from public.conversation_members where conversation_id=target_conversation_id) >= 100
    then raise exception 'Group has reached its 100-member limit'; end if;
  insert into public.group_invitations(conversation_id, invited_user_id, invited_by)
  values (target_conversation_id,target_user_id,actor_id)
  on conflict (conversation_id,invited_user_id) where status='pending'
  do update set invited_by=excluded.invited_by, created_at=now(), expires_at=now()+interval '7 days'
  returning id into invite_id;
  return invite_id;
end; $$;

create or replace function public.respond_group_invitation(target_invitation_id uuid, accept_invitation boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare actor_id uuid := auth.uid(); invitation public.group_invitations%rowtype;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  select * into invitation from public.group_invitations where id=target_invitation_id and invited_user_id=actor_id
    for update;
  if not found or invitation.status <> 'pending' then raise exception 'Invitation is unavailable'; end if;
  if invitation.expires_at <= now() then
    update public.group_invitations set status='expired', responded_at=now() where id=invitation.id;
    raise exception 'Invitation has expired';
  end if;
  if accept_invitation then
    perform 1 from public.conversations where id=invitation.conversation_id and kind='group' for update;
    if not found then raise exception 'Group is unavailable'; end if;
    if (select count(*) from public.conversation_members where conversation_id=invitation.conversation_id) >= 100
      then raise exception 'Group has reached its 100-member limit'; end if;
    insert into public.conversation_members(conversation_id,user_id,member_role)
      values(invitation.conversation_id,actor_id,'member') on conflict(conversation_id,user_id) do nothing;
    update public.group_invitations set status='accepted',responded_at=now() where id=invitation.id;
  else
    update public.group_invitations set status='declined',responded_at=now() where id=invitation.id;
  end if;
end; $$;

create or replace function public.revoke_group_invitation(target_invitation_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare actor_id uuid := auth.uid(); invitation public.group_invitations%rowtype;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  select * into invitation from public.group_invitations where id=target_invitation_id for update;
  if not found or invitation.status <> 'pending' then raise exception 'Invitation is unavailable'; end if;
  if not exists(select 1 from public.conversation_members where conversation_id=invitation.conversation_id
    and user_id=actor_id and member_role in ('owner','admin')) then raise exception 'Only group admins can revoke invitations'; end if;
  update public.group_invitations set status='revoked',responded_at=now() where id=invitation.id;
end; $$;

create or replace function public.transfer_group_ownership(target_conversation_id uuid, new_owner_user_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare actor_id uuid := auth.uid();
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if new_owner_user_id is null or new_owner_user_id=actor_id then raise exception 'Choose another group member'; end if;
  perform 1 from public.conversations where id=target_conversation_id and kind='group' for update;
  if not found then raise exception 'Group not found'; end if;
  if not exists(select 1 from public.conversation_members where conversation_id=target_conversation_id
    and user_id=actor_id and member_role='owner') then raise exception 'Only the current owner can transfer ownership'; end if;
  if not exists(select 1 from public.conversation_members where conversation_id=target_conversation_id
    and user_id=new_owner_user_id) then raise exception 'New owner must already be a group member'; end if;
  update public.conversation_members set member_role='admin'
    where conversation_id=target_conversation_id and user_id=actor_id;
  update public.conversation_members set member_role='owner'
    where conversation_id=target_conversation_id and user_id=new_owner_user_id;
  update public.conversations set created_by=new_owner_user_id where id=target_conversation_id;
end; $$;

revoke all on function public.invite_group_member(uuid,uuid) from public;
revoke all on function public.respond_group_invitation(uuid,boolean) from public;
revoke all on function public.revoke_group_invitation(uuid) from public;
revoke all on function public.transfer_group_ownership(uuid,uuid) from public;
grant execute on function public.invite_group_member(uuid,uuid) to authenticated;
grant execute on function public.respond_group_invitation(uuid,boolean) to authenticated;
grant execute on function public.revoke_group_invitation(uuid) to authenticated;
grant execute on function public.transfer_group_ownership(uuid,uuid) to authenticated;
