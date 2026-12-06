-- Pearl Unity group messaging lifecycle. Apply after 0002_messaging.sql.
-- All membership and group metadata mutations go through trusted RPCs.

alter table public.conversations
  add column if not exists description text not null default '';
alter table public.conversations
  add constraint conversations_group_description_length
  check (char_length(description) <= 500);

alter table public.conversation_members
  add column if not exists member_role text not null default 'member';
alter table public.conversation_members
  add constraint conversation_member_role_check
  check (member_role in ('owner', 'admin', 'member'));

-- The group creator is always the owner, including groups created before this migration.
update public.conversation_members cm
set member_role = 'owner'
from public.conversations c
where c.id = cm.conversation_id
  and c.kind = 'group'
  and c.created_by = cm.user_id
  and cm.member_role <> 'owner';

create or replace function public.create_group_conversation(
  group_title text,
  participant_ids uuid[],
  group_description text default ''
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  new_id uuid;
  participant uuid;
  distinct_count integer;
begin
  if actor_id is null then
    raise exception 'Authentication required';
  end if;
  if group_title is null or char_length(trim(group_title)) not between 2 and 80 then
    raise exception 'Group title must be between 2 and 80 characters';
  end if;
  if char_length(coalesce(group_description, '')) > 500 then
    raise exception 'Group description cannot exceed 500 characters';
  end if;

  select count(distinct requested_ids.user_id) into distinct_count
  from unnest(coalesce(participant_ids, array[]::uuid[])) as requested_ids(user_id)
  where requested_ids.user_id is not null and requested_ids.user_id <> actor_id;
  if distinct_count < 1 then
    raise exception 'Select at least one other member';
  end if;
  if distinct_count > 99 then
    raise exception 'A group can contain at most 100 members';
  end if;
  if exists (
    select 1
    from (select distinct requested_ids.user_id as id
          from unnest(coalesce(participant_ids, array[]::uuid[])) as requested_ids(user_id)
          where requested_ids.user_id is not null and requested_ids.user_id <> actor_id) requested
    left join public.profiles profile on profile.id = requested.id and profile.is_discoverable = true
    where profile.id is null
  ) then
    raise exception 'One or more selected users are unavailable for group invitations';
  end if;

  insert into public.conversations(kind, title, description, created_by)
  values ('group', trim(group_title), trim(coalesce(group_description, '')), actor_id)
  returning id into new_id;

  insert into public.conversation_members(conversation_id, user_id, member_role)
  values (new_id, actor_id, 'owner');

  for participant in
    select distinct requested_ids.user_id
    from unnest(coalesce(participant_ids, array[]::uuid[])) as requested_ids(user_id)
    where requested_ids.user_id is not null and requested_ids.user_id <> actor_id
  loop
    insert into public.conversation_members(conversation_id, user_id, member_role)
    values (new_id, participant, 'member');
  end loop;

  return new_id;
end;
$$;

create or replace function public.add_group_members(target_conversation_id uuid, participant_ids uuid[])
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  participant uuid;
  added_count integer := 0;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if not exists (
    select 1 from public.conversations c
    join public.conversation_members cm on cm.conversation_id = c.id
    where c.id = target_conversation_id and c.kind = 'group'
      and cm.user_id = actor_id and cm.member_role in ('owner', 'admin')
  ) then raise exception 'Only group admins can add members'; end if;

  perform 1 from public.conversations c
  where c.id = target_conversation_id and c.kind = 'group'
  for update;

  if coalesce(array_length(participant_ids, 1), 0) > 99 then
    raise exception 'Select no more than 99 users at once';
  end if;
  if exists (
    select 1 from (
      select distinct requested_ids.user_id as id
      from unnest(coalesce(participant_ids, array[]::uuid[])) as requested_ids(user_id)
      where requested_ids.user_id is not null and requested_ids.user_id <> actor_id
    ) requested
    left join public.profiles profile on profile.id = requested.id and profile.is_discoverable = true
    where profile.id is null
  ) then raise exception 'One or more selected users are unavailable for invitations'; end if;
  if (select count(*) from public.conversation_members cm where cm.conversation_id = target_conversation_id)
     + (select count(*) from (
         select distinct requested_ids.user_id
         from unnest(coalesce(participant_ids, array[]::uuid[])) as requested_ids(user_id)
         where requested_ids.user_id is not null and requested_ids.user_id <> actor_id
       ) requested where not exists (
         select 1 from public.conversation_members existing
         where existing.conversation_id = target_conversation_id and existing.user_id = requested.user_id
       )) > 100 then
    raise exception 'A group can contain at most 100 members';
  end if;

  for participant in
    select distinct requested_ids.user_id
    from unnest(coalesce(participant_ids, array[]::uuid[])) as requested_ids(user_id)
    where requested_ids.user_id is not null and requested_ids.user_id <> actor_id
  loop
    insert into public.conversation_members(conversation_id, user_id, member_role)
    values (target_conversation_id, participant, 'member')
    on conflict (conversation_id, user_id) do nothing;
    if found then added_count := added_count + 1; end if;
  end loop;
  return added_count;
end;
$$;

create or replace function public.remove_group_member(target_conversation_id uuid, target_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  actor_role text;
  target_role text;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  select cm.member_role into actor_role
  from public.conversation_members cm
  join public.conversations c on c.id = cm.conversation_id
  where cm.conversation_id = target_conversation_id and cm.user_id = actor_id and c.kind = 'group';
  if actor_role is null then raise exception 'Group membership required'; end if;

  select member_role into target_role from public.conversation_members
  where conversation_id = target_conversation_id and user_id = target_user_id;
  if target_role is null then raise exception 'Member not found'; end if;
  if target_user_id = actor_id then
    if actor_role = 'owner' then raise exception 'Transfer group ownership before leaving'; end if;
  elsif actor_role not in ('owner', 'admin') then
    raise exception 'Only group admins can remove members';
  elsif target_role = 'owner' then
    raise exception 'The group owner cannot be removed';
  elsif actor_role = 'admin' and target_role = 'admin' then
    raise exception 'Only the owner can remove another admin';
  end if;

  delete from public.conversation_members
  where conversation_id = target_conversation_id and user_id = target_user_id;
end;
$$;

create or replace function public.update_group_details(
  target_conversation_id uuid,
  new_title text,
  new_description text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  actor_role text;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if new_title is null or char_length(trim(new_title)) not between 2 and 80 then
    raise exception 'Group title must be between 2 and 80 characters';
  end if;
  if char_length(coalesce(new_description, '')) > 500 then
    raise exception 'Group description cannot exceed 500 characters';
  end if;
  select cm.member_role into actor_role
  from public.conversation_members cm
  join public.conversations c on c.id = cm.conversation_id
  where cm.conversation_id = target_conversation_id and cm.user_id = actor_id and c.kind = 'group';
  if actor_role is null or actor_role not in ('owner', 'admin') then raise exception 'Only group admins can edit group details'; end if;

  update public.conversations
  set title = trim(new_title), description = trim(coalesce(new_description, ''))
  where id = target_conversation_id;
end;
$$;

create or replace function public.set_group_member_role(
  target_conversation_id uuid,
  target_user_id uuid,
  new_role text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if new_role not in ('admin', 'member') then raise exception 'Unsupported group role'; end if;
  if not exists (
    select 1 from public.conversation_members cm
    join public.conversations c on c.id = cm.conversation_id
    where cm.conversation_id = target_conversation_id and cm.user_id = actor_id
      and cm.member_role = 'owner' and c.kind = 'group'
  ) then raise exception 'Only the group owner can change administrator roles'; end if;
  if target_user_id = actor_id then raise exception 'The owner role cannot be changed here'; end if;
  update public.conversation_members
  set member_role = new_role
  where conversation_id = target_conversation_id and user_id = target_user_id
    and member_role <> 'owner';
  if not found then raise exception 'Member not found or cannot be changed'; end if;
end;
$$;

revoke all on function public.create_group_conversation(text, uuid[], text) from public;
revoke all on function public.add_group_members(uuid, uuid[]) from public;
revoke all on function public.remove_group_member(uuid, uuid) from public;
revoke all on function public.update_group_details(uuid, text, text) from public;
revoke all on function public.set_group_member_role(uuid, uuid, text) from public;
grant execute on function public.create_group_conversation(text, uuid[], text) to authenticated;
grant execute on function public.add_group_members(uuid, uuid[]) to authenticated;
grant execute on function public.remove_group_member(uuid, uuid) to authenticated;
grant execute on function public.update_group_details(uuid, text, text) to authenticated;
grant execute on function public.set_group_member_role(uuid, uuid, text) to authenticated;

-- Client membership writes are never allowed directly; RPCs are the sole path.
drop policy if exists conversation_member_delete_self on public.conversation_members;
revoke insert, delete, update on public.conversation_members from authenticated;
revoke update on public.conversations from authenticated;

-- Read-only member/profile joins are still RLS-scoped to conversation membership.
-- No admin policy grants access to private message bodies.

-- Remove the earlier two-argument RPC so clients cannot bypass the stricter group flow.
drop function if exists public.create_group_conversation(text, uuid[]);
