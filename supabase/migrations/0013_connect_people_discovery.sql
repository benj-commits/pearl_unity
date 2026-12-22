-- People discovery for Pearl Unity Connect.
-- Apply after migrations 0001-0012 in a DEVELOPMENT project, review, then promote.
-- Phone numbers are searched only on exact normalized match and only for verified,
-- explicitly discoverable accounts. Auth email addresses are never exposed.

create or replace function public.search_discoverable_people(search_term text)
returns table (
  user_id uuid,
  username text,
  display_name text,
  avatar_path text
)
language plpgsql stable security definer set search_path = '' as $$
declare
  actor_id uuid := auth.uid();
  cleaned text := lower(trim(coalesce(search_term, '')));
  digits text := regexp_replace(coalesce(search_term, ''), '[^0-9]', '', 'g');
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  perform pearl_private.assert_current_pearl_session();
  if char_length(cleaned) < 3 then return; end if;

  return query
  select p.id, p.username, p.display_name, p.avatar_path
  from public.profiles p
  join auth.users u on u.id = p.id
  where p.id <> actor_id
    and p.is_discoverable = true
    and (
      lower(coalesce(p.username, '')) = cleaned
      or left(lower(coalesce(p.username, '')), char_length(cleaned)) = cleaned
      or strpos(lower(coalesce(p.display_name, '')), cleaned) > 0
      or (
        char_length(digits) >= 7
        and u.phone_confirmed_at is not null
        and regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g') = digits
      )
    )
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = actor_id and b.blocked_id = p.id)
         or (b.blocker_id = p.id and b.blocked_id = actor_id)
    )
  order by case when lower(coalesce(p.username, '')) = cleaned then 0 else 1 end, p.display_name
  limit 20;
end;
$$;

revoke all on function public.search_discoverable_people(text) from public, anon;
grant execute on function public.search_discoverable_people(text) to authenticated;

create or replace function public.set_my_discoverability(enabled boolean)
returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  perform pearl_private.assert_current_pearl_session();
  update public.profiles
  set is_discoverable = enabled, updated_at = now()
  where id = auth.uid();
  if not found then raise exception 'Profile not found'; end if;
end;
$$;

revoke all on function public.set_my_discoverability(boolean) from public, anon;
grant execute on function public.set_my_discoverability(boolean) to authenticated;

-- Authenticated users may read only the discovery projection from profile rows.
-- Admin-only fields are returned by the guarded RPC below, never direct table reads.
revoke select on table public.profiles from public, anon, authenticated;
grant select (id, username, display_name, avatar_path, is_discoverable)
  on table public.profiles to authenticated;

create or replace function public.admin_list_profiles()
returns table (
  id uuid,
  username text,
  display_name text,
  country_code text,
  created_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform pearl_private.assert_current_pearl_session();
  if not public.has_admin_role() then
    raise exception using errcode = '42501', message = 'Admin permission required';
  end if;

  return query
  select p.id, p.username, p.display_name, p.country_code, p.created_at
  from public.profiles p
  order by p.created_at desc
  limit 50;
end;
$$;

revoke all on function public.admin_list_profiles() from public, anon;
grant execute on function public.admin_list_profiles() to authenticated;
