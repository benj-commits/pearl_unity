-- Ensure every new Auth account receives a profile row used by discovery and chat.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'display_name', '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_auth_user();

-- Pearl Unity messaging foundation.
-- Apply after 0001_core.sql in a DEVELOPMENT Supabase project.

-- Conversation creation is performed through SECURITY DEFINER RPCs so users
-- cannot add arbitrary peers to conversations through direct table inserts.
drop policy if exists "conversation_insert_creator" on public.conversations;
drop policy if exists "conversation_member_insert_creator_self" on public.conversation_members;
drop policy if exists "conversation_member_insert_self" on public.conversation_members;
drop policy if exists "message_update_sender" on public.messages;

create or replace function public.create_direct_conversation(target_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  existing_id uuid;
  new_id uuid;
begin
  if actor_id is null then
    raise exception 'Authentication required';
  end if;
  if target_user_id is null or target_user_id = actor_id then
    raise exception 'Choose another valid user';
  end if;
  if not exists (
    select 1 from public.profiles p
    where p.id = target_user_id and p.is_discoverable = true
  ) then
    raise exception 'User is not available for discovery';
  end if;

  select c.id into existing_id
  from public.conversations c
  where c.kind = 'direct'
    and exists (
      select 1 from public.conversation_members a
      where a.conversation_id = c.id and a.user_id = actor_id
    )
    and exists (
      select 1 from public.conversation_members b
      where b.conversation_id = c.id and b.user_id = target_user_id
    )
    and (
      select count(*) from public.conversation_members all_members
      where all_members.conversation_id = c.id
    ) = 2
  limit 1;

  if existing_id is not null then
    return existing_id;
  end if;

  insert into public.conversations(kind, created_by)
  values ('direct', actor_id)
  returning id into new_id;

  insert into public.conversation_members(conversation_id, user_id)
  values (new_id, actor_id), (new_id, target_user_id);

  return new_id;
end;
$$;

create or replace function public.create_group_conversation(
  group_title text,
  participant_ids uuid[]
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
begin
  if actor_id is null then
    raise exception 'Authentication required';
  end if;
  if group_title is null or char_length(trim(group_title)) not between 2 and 80 then
    raise exception 'Group title must be between 2 and 80 characters';
  end if;
  if coalesce(array_length(participant_ids, 1), 0) > 99 then
    raise exception 'A group can contain at most 100 participants';
  end if;

  insert into public.conversations(kind, title, created_by)
  values ('group', trim(group_title), actor_id)
  returning id into new_id;

  insert into public.conversation_members(conversation_id, user_id)
  values (new_id, actor_id);

  foreach participant in array coalesce(participant_ids, array[]::uuid[]) loop
    if participant <> actor_id
       and exists (
         select 1 from public.profiles p
         where p.id = participant and p.is_discoverable = true
       ) then
      insert into public.conversation_members(conversation_id, user_id)
      values (new_id, participant)
      on conflict do nothing;
    end if;
  end loop;

  return new_id;
end;
$$;

revoke all on function public.create_direct_conversation(uuid) from public;
revoke all on function public.create_group_conversation(text, uuid[]) from public;
grant execute on function public.create_direct_conversation(uuid) to authenticated;
grant execute on function public.create_group_conversation(text, uuid[]) to authenticated;

-- Membership is now only granted by the trusted creation RPCs.
-- Users may leave a conversation by deleting their own membership.
create policy "conversation_member_delete_self"
on public.conversation_members for delete to authenticated
using (user_id = (select auth.uid()));

grant delete on public.conversation_members to authenticated;

-- Messages are immutable from client sessions in this baseline.
-- Editing/deletion will be added with a dedicated, audited policy and UI.
revoke update, delete on public.messages from authenticated;

-- Realtime publication: safe only because table SELECT is membership-gated by RLS.
do $$
begin
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'messages'
  ) then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

-- Keep routine admin browsing away from private message bodies.
-- Staff can work from user-submitted reports and metadata, not private chat content.
