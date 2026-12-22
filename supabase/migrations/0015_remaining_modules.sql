-- Pearl Unity remaining-module foundations (review before applying to the intended project).
-- Adds private circles, expiring moments, call history/signalling records and a private vault.
-- This migration is source-only until explicitly applied to Supabase.

create table if not exists public.moments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  caption text not null default '' check (char_length(caption) <= 500),
  media_path text,
  media_type text not null default 'text' check (media_type in ('text','image','video')),
  visibility text not null default 'public' check (visibility in ('public','private')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '24 hours'),
  constraint moment_expiry_window check (expires_at > created_at and expires_at <= created_at + interval '7 days')
);
create index if not exists moments_active_idx on public.moments (expires_at desc, created_at desc);

create table if not exists public.circles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60),
  description text not null default '' check (char_length(description) <= 300),
  created_at timestamptz not null default now()
);
create table if not exists public.circle_members (
  circle_id uuid not null references public.circles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'member' check (member_role in ('owner','member')),
  joined_at timestamptz not null default now(),
  primary key (circle_id, user_id)
);
create index if not exists circle_members_user_idx on public.circle_members(user_id);

create table if not exists public.call_sessions (
  id uuid primary key default gen_random_uuid(),
  caller_id uuid not null references auth.users(id) on delete cascade,
  callee_id uuid not null references auth.users(id) on delete cascade,
  call_type text not null check (call_type in ('voice','video')),
  status text not null default 'requested' check (status in ('requested','accepted','declined','missed','ended','cancelled')),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  constraint call_not_self check (caller_id <> callee_id)
);
create index if not exists call_sessions_participants_idx on public.call_sessions(caller_id, callee_id, started_at desc);

create table if not exists public.vault_files (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  storage_path text not null unique,
  file_name text not null check (char_length(file_name) between 1 and 255),
  content_type text,
  byte_size bigint not null check (byte_size >= 0 and byte_size <= 52428800),
  created_at timestamptz not null default now()
);
create index if not exists vault_files_owner_idx on public.vault_files(user_id, created_at desc);

create or replace function public.is_circle_member(target_circle uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.circle_members cm
    where cm.circle_id = target_circle
      and cm.user_id = (select auth.uid())
  );
$function$;
revoke all on function public.is_circle_member(uuid) from public, anon;
grant execute on function public.is_circle_member(uuid) to authenticated;

create or replace function public.is_circle_owner(target_circle uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.circles c
    where c.id = target_circle and c.owner_id = (select auth.uid())
  );
$function$;
revoke all on function public.is_circle_owner(uuid) from public, anon;
grant execute on function public.is_circle_owner(uuid) to authenticated;

alter table public.moments enable row level security;
alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.call_sessions enable row level security;
alter table public.vault_files enable row level security;

drop policy if exists "moments_read_visible" on public.moments;
create policy "moments_read_visible" on public.moments for select to authenticated
using (
  expires_at > now() and (
    user_id = (select auth.uid())
    or (visibility = 'public' and not pearl_private.is_blocked_pair(moments.user_id))
  )
);
drop policy if exists "moments_insert_self" on public.moments;
create policy "moments_insert_self" on public.moments for insert to authenticated
with check (user_id = (select auth.uid()));
drop policy if exists "moments_update_self" on public.moments;
create policy "moments_update_self" on public.moments for update to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
drop policy if exists "moments_delete_self" on public.moments;
create policy "moments_delete_self" on public.moments for delete to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "circles_read_member" on public.circles;
create policy "circles_read_member" on public.circles for select to authenticated
using (public.is_circle_member(id));
drop policy if exists "circles_insert_owner" on public.circles;
create policy "circles_insert_owner" on public.circles for insert to authenticated
with check (owner_id = (select auth.uid()));
drop policy if exists "circles_update_owner" on public.circles;
create policy "circles_update_owner" on public.circles for update to authenticated
using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
drop policy if exists "circles_delete_owner" on public.circles;
create policy "circles_delete_owner" on public.circles for delete to authenticated
using (owner_id = (select auth.uid()));

drop policy if exists "circle_members_read_circle" on public.circle_members;
create policy "circle_members_read_circle" on public.circle_members for select to authenticated
using (public.is_circle_member(circle_id));
drop policy if exists "circle_members_add_owner" on public.circle_members;
create policy "circle_members_add_owner" on public.circle_members for insert to authenticated
with check (public.is_circle_owner(circle_id));
drop policy if exists "circle_members_remove_owner_or_self" on public.circle_members;
create policy "circle_members_remove_owner_or_self" on public.circle_members for delete to authenticated
using (
  user_id = (select auth.uid())
  or exists (select 1 from public.circles c where c.id = circle_id and c.owner_id = (select auth.uid()))
);

drop policy if exists "call_sessions_read_participant" on public.call_sessions;
create policy "call_sessions_read_participant" on public.call_sessions for select to authenticated
using (caller_id = (select auth.uid()) or callee_id = (select auth.uid()));
drop policy if exists "call_sessions_create_caller" on public.call_sessions;
create policy "call_sessions_create_caller" on public.call_sessions for insert to authenticated
with check (caller_id = (select auth.uid()) and callee_id <> (select auth.uid()));
drop policy if exists "call_sessions_update_participant" on public.call_sessions;
create policy "call_sessions_update_participant" on public.call_sessions for update to authenticated
using (caller_id = (select auth.uid()) or callee_id = (select auth.uid()))
with check (caller_id = (select auth.uid()) or callee_id = (select auth.uid()));

drop policy if exists "vault_files_owner_only" on public.vault_files;
create policy "vault_files_owner_only" on public.vault_files for all to authenticated
using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Private object storage. The app uploads only under its own user-id folder.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pearl-vault', 'pearl-vault', false, 52428800,
  array['image/jpeg','image/png','image/webp','application/pdf','text/plain','application/zip'])
on conflict (id) do nothing;

drop policy if exists "vault_objects_owner_read" on storage.objects;
create policy "vault_objects_owner_read" on storage.objects for select to authenticated
using (bucket_id = 'pearl-vault' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "vault_objects_owner_insert" on storage.objects;
create policy "vault_objects_owner_insert" on storage.objects for insert to authenticated
with check (bucket_id = 'pearl-vault' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "vault_objects_owner_delete" on storage.objects;
create policy "vault_objects_owner_delete" on storage.objects for delete to authenticated
using (bucket_id = 'pearl-vault' and (storage.foldername(name))[1] = (select auth.uid())::text);


-- Tighten the existing community join policy so a public member cannot self-promote.
drop policy if exists "community_member_insert_self_public_or_creator" on public.community_members;
create policy "community_member_insert_self_public_or_creator" on public.community_members
for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.communities c
    where c.id = community_id
      and (
        (c.created_by = (select auth.uid()) and member_role = 'owner')
        or (c.is_public = true and member_role = 'member')
      )
  )
);

-- Basic per-user daily quota for Pearl AI requests. No prompt content is stored.
create table if not exists public.pearl_ai_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  usage_date date not null default (now() at time zone 'utc')::date,
  request_count integer not null default 0 check (request_count between 0 and 20),
  primary key (user_id, usage_date)
);
alter table public.pearl_ai_usage enable row level security;
revoke all on public.pearl_ai_usage from anon, authenticated;

create or replace function public.consume_pearl_ai_quota()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare current_count integer;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  insert into public.pearl_ai_usage(user_id, usage_date, request_count)
  values (auth.uid(), (now() at time zone 'utc')::date, 1)
  on conflict (user_id, usage_date) do update
    set request_count = public.pearl_ai_usage.request_count + 1
    where public.pearl_ai_usage.request_count < 20
  returning request_count into current_count;
  if current_count is null then
    raise exception 'Daily Pearl AI limit reached';
  end if;
  return current_count;
end;
$$;
revoke all on function public.consume_pearl_ai_quota() from public, anon;
grant execute on function public.consume_pearl_ai_quota() to authenticated;
