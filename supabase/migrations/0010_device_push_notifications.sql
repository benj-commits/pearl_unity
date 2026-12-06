-- Device-scoped push tokens. Tokens are never readable directly by app clients.
create table public.device_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null check (char_length(device_id) between 16 and 100),
  platform text not null check (platform in ('android','ios')),
  token text not null check (char_length(token) between 20 and 4096),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  disabled_at timestamptz,
  unique(user_id, device_id),
  unique(token)
);
create index device_push_tokens_user_active_idx
  on public.device_push_tokens(user_id) where disabled_at is null;
alter table public.device_push_tokens enable row level security;
revoke all on public.device_push_tokens from anon, authenticated;

create or replace function public.register_my_push_token(
  p_device_id text, p_platform text, p_token text
) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Authentication required'; end if;
  if p_device_id is null or char_length(p_device_id) not between 16 and 100 then
    raise exception 'Invalid device identifier'; end if;
  if p_platform not in ('android','ios') then raise exception 'Unsupported platform'; end if;
  if p_token is null or char_length(p_token) not between 20 and 4096 then
    raise exception 'Invalid push token'; end if;
  -- A token transferred to a new signed-in account is reassigned, never duplicated.
  delete from public.device_push_tokens where token = p_token and user_id <> uid;
  insert into public.device_push_tokens(user_id, device_id, platform, token)
  values (uid, p_device_id, p_platform, p_token)
  on conflict (user_id, device_id) do update set
    platform = excluded.platform, token = excluded.token,
    updated_at = now(), last_seen_at = now(), disabled_at = null;
end;
$$;

create or replace function public.unregister_my_push_device(p_device_id text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  update public.device_push_tokens set disabled_at = now(), updated_at = now()
  where user_id = auth.uid() and device_id = p_device_id and disabled_at is null;
end;
$$;

grant execute on function public.register_my_push_token(text,text,text) to authenticated;
grant execute on function public.unregister_my_push_device(text) to authenticated;
revoke all on function public.register_my_push_token(text,text,text) from public, anon;
revoke all on function public.unregister_my_push_device(text) from public, anon;
