-- Pearl Unity phone identity and device-session registry.
-- Apply only to a disposable/development Supabase project after migrations 0001-0010.
create table if not exists public.device_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device_key text not null check (char_length(device_key) between 32 and 128),
  device_label text not null default 'Pearl Unity device' check (char_length(device_label) <= 100),
  platform text not null check (platform in ('android','ios','web','unknown')),
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  revoked_at timestamptz,
  unique(user_id, device_key)
);
create index if not exists device_sessions_user_last_seen_idx
  on public.device_sessions(user_id, last_seen_at desc);
alter table public.device_sessions enable row level security;
revoke all on public.device_sessions from anon, authenticated;

create or replace function public.register_my_device_session(
  p_device_key text, p_device_label text, p_platform text
) returns jsonb language plpgsql security definer set search_path = public, auth as $$
declare v_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_device_key is null or length(p_device_key) < 32 or length(p_device_key) > 128 then
    raise exception 'Invalid device key'; end if;
  if p_platform not in ('android','ios','web','unknown') then raise exception 'Invalid platform'; end if;
  insert into public.device_sessions(user_id, device_key, device_label, platform, last_seen_at, revoked_at)
  values (auth.uid(), p_device_key, coalesce(nullif(left(trim(p_device_label),100),''),'Pearl Unity device'), p_platform, now(), null)
  on conflict(user_id, device_key) do update set
    device_label=excluded.device_label, platform=excluded.platform,
    last_seen_at=now(), revoked_at=null
  returning id into v_id;
  return jsonb_build_object('id',v_id,'last_seen_at',now());
end; $$;

create or replace function public.list_my_device_sessions()
returns table(id uuid, device_label text, platform text, created_at timestamptz,
              last_seen_at timestamptz, is_revoked boolean)
language sql security definer set search_path = public, auth as $$
  select s.id, s.device_label, s.platform, s.created_at, s.last_seen_at,
         (s.revoked_at is not null) as is_revoked
  from public.device_sessions s where s.user_id=auth.uid()
  order by s.last_seen_at desc limit 25;
$$;

create or replace function public.revoke_my_other_device_sessions(p_current_device_key text)
returns integer language plpgsql security definer set search_path = public, auth as $$
declare v_count integer;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  update public.device_sessions set revoked_at=now()
   where user_id=auth.uid() and device_key <> p_current_device_key and revoked_at is null;
  get diagnostics v_count = row_count;
  return v_count;
end; $$;

create or replace function public.revoke_my_current_device_session(p_device_key text)
returns boolean language plpgsql security definer set search_path = public, auth as $$
begin
  update public.device_sessions set revoked_at=now()
   where user_id=auth.uid() and device_key=p_device_key and revoked_at is null;
  return found;
end; $$;

revoke all on function public.register_my_device_session(text,text,text) from public, anon;
revoke all on function public.list_my_device_sessions() from public, anon;
revoke all on function public.revoke_my_other_device_sessions(text) from public, anon;
revoke all on function public.revoke_my_current_device_session(text) from public, anon;
grant execute on function public.register_my_device_session(text,text,text) to authenticated;
grant execute on function public.list_my_device_sessions() to authenticated;
grant execute on function public.revoke_my_other_device_sessions(text) to authenticated;
grant execute on function public.revoke_my_current_device_session(text) to authenticated;
