-- Pearl Unity core schema. Review and apply only to a fresh DEVELOPMENT project.
create extension if not exists pgcrypto;

create type public.app_role as enum ('owner', 'admin', 'moderator', 'support');
create type public.conversation_kind as enum ('direct', 'group');
create type public.report_status as enum ('open', 'reviewing', 'resolved', 'dismissed');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique,
  display_name text not null default '',
  avatar_path text,
  bio text not null default '',
  country_code text,
  is_discoverable boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint username_length check (username is null or char_length(username) between 3 and 30),
  constraint display_name_length check (char_length(display_name) <= 80),
  constraint bio_length check (char_length(bio) <= 280)
);

create table public.admin_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role public.app_role not null,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id)
);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  kind public.conversation_kind not null,
  title text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  constraint message_body_length check (char_length(body) between 1 and 10000)
);

create index messages_conversation_created_idx
  on public.messages (conversation_id, created_at desc);
create index conversation_members_user_idx
  on public.conversation_members (user_id, conversation_id);

create table public.communities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  description text not null default '' check (char_length(description) <= 500),
  is_public boolean not null default false,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table public.community_members (
  community_id uuid not null references public.communities(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'member' check (member_role in ('owner','moderator','member')),
  joined_at timestamptz not null default now(),
  primary key (community_id, user_id)
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id),
  target_type text not null check (target_type in ('profile','message','community','moment')),
  target_id uuid not null,
  reason text not null check (char_length(reason) between 3 and 1000),
  status public.report_status not null default 'open',
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);

create table public.admin_audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid not null references auth.users(id),
  action text not null,
  target_type text,
  target_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- Hardened role helper: fixed search_path and no recursive RLS lookup from client policies.
create or replace function public.has_admin_role(required_roles public.app_role[] default array['owner','admin','moderator','support']::public.app_role[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admin_roles ar
    where ar.user_id = (select auth.uid())
      and ar.role = any(required_roles)
  );
$$;

-- SECURITY DEFINER membership helpers avoid recursive RLS policies on membership tables.
create or replace function public.is_conversation_member(target_conversation uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.conversation_members cm
    where cm.conversation_id = target_conversation
      and cm.user_id = (select auth.uid())
  );
$$;

create or replace function public.is_community_member(target_community uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.community_members cm
    where cm.community_id = target_community
      and cm.user_id = (select auth.uid())
  );
$$;

revoke all on function public.has_admin_role(public.app_role[]) from public;
revoke all on function public.is_conversation_member(uuid) from public;
revoke all on function public.is_community_member(uuid) from public;
grant execute on function public.has_admin_role(public.app_role[]) to authenticated;
grant execute on function public.is_conversation_member(uuid) to authenticated;
grant execute on function public.is_community_member(uuid) to authenticated;

-- Create a minimal profile whenever Supabase Auth creates a user.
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

alter table public.profiles enable row level security;
alter table public.admin_roles enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.communities enable row level security;
alter table public.community_members enable row level security;
alter table public.reports enable row level security;
alter table public.admin_audit_logs enable row level security;

-- Profiles: users can read their own row and explicitly discoverable public profiles.
create policy "profile_select_self_or_discoverable"
on public.profiles for select to authenticated
using (id = (select auth.uid()) or is_discoverable = true or public.has_admin_role());
create policy "profile_insert_self"
on public.profiles for insert to authenticated
with check (id = (select auth.uid()));
create policy "profile_update_self"
on public.profiles for update to authenticated
using (id = (select auth.uid()))
with check (id = (select auth.uid()));

-- Admin role assignments are not writable by ordinary clients.
create policy "admin_roles_read_self_or_admin"
on public.admin_roles for select to authenticated
using (user_id = (select auth.uid()) or public.has_admin_role(array['owner','admin']::public.app_role[]));

-- Conversation visibility is membership-based.
create policy "conversation_select_member"
on public.conversations for select to authenticated
using (public.is_conversation_member(id));
create policy "conversation_insert_creator"
on public.conversations for insert to authenticated
with check (created_by = (select auth.uid()));
create policy "conversation_member_select_self_or_peer"
on public.conversation_members for select to authenticated
using (
  user_id = (select auth.uid())
  or public.is_conversation_member(conversation_id)
);
create policy "conversation_member_insert_creator_self"
on public.conversation_members for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.conversations c
    where c.id = conversation_id and c.created_by = (select auth.uid())
  )
);
create policy "message_select_member"
on public.messages for select to authenticated
using (public.is_conversation_member(messages.conversation_id));
create policy "message_insert_member_sender"
on public.messages for insert to authenticated
with check (
  sender_id = (select auth.uid())
  and public.is_conversation_member(messages.conversation_id)
);
create policy "message_update_sender"
on public.messages for update to authenticated
using (sender_id = (select auth.uid()))
with check (
  sender_id = (select auth.uid())
  and public.is_conversation_member(conversation_id)
);

-- Communities: public communities can be discovered; private ones require membership.
create policy "community_select_public_or_member_or_admin"
on public.communities for select to authenticated
using (
  is_public = true
  or created_by = (select auth.uid())
  or public.is_community_member(id)
  or public.has_admin_role()
);
create policy "community_insert_creator"
on public.communities for insert to authenticated
with check (created_by = (select auth.uid()));
create policy "community_member_select_self_or_peer"
on public.community_members for select to authenticated
using (
  user_id = (select auth.uid())
  or public.is_community_member(community_id)
);
create policy "community_member_insert_self_public_or_creator"
on public.community_members for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.communities c
    where c.id = community_id
      and (c.is_public = true or c.created_by = (select auth.uid()))
  )
);

-- Reports are private to reporter and authorised moderators/admins.
create policy "report_insert_reporter"
on public.reports for insert to authenticated
with check (reporter_id = (select auth.uid()));
create policy "report_select_reporter_or_staff"
on public.reports for select to authenticated
using (reporter_id = (select auth.uid()) or public.has_admin_role(array['owner','admin','moderator']::public.app_role[]));
create policy "report_update_staff"
on public.reports for update to authenticated
using (public.has_admin_role(array['owner','admin','moderator']::public.app_role[]))
with check (public.has_admin_role(array['owner','admin','moderator']::public.app_role[]));

-- Audit logs are read-only to staff through the client. Inserts are server-side only.
create policy "audit_select_staff"
on public.admin_audit_logs for select to authenticated
using (public.has_admin_role(array['owner','admin']::public.app_role[]));

grant usage on schema public to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select on public.admin_roles to authenticated;
grant select, insert on public.conversations to authenticated;
grant select, insert on public.conversation_members to authenticated;
grant select, insert, update on public.messages to authenticated;
grant select, insert on public.communities to authenticated;
grant select, insert on public.community_members to authenticated;
grant select, insert, update on public.reports to authenticated;
grant select on public.admin_audit_logs to authenticated;

-- This is a first foundation migration, not the complete Pearl Unity schema.
