-- Canonical phone-number discovery.
-- Pearl Unity's default dialing region is Uganda (country code 256). Local
-- 07XXXXXXXX / 7XXXXXXXX inputs are normalized to 2567XXXXXXXX; explicit
-- international prefixes are preserved. Phone numbers remain private and are
-- matched only for verified, discoverable accounts.

create or replace function public.search_discoverable_people(search_term text)
returns table (
  user_id uuid,
  username text,
  display_name text,
  avatar_path text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  cleaned text := lower(trim(coalesce(search_term, '')));
  digits text := regexp_replace(coalesce(search_term, ''), '[^0-9]', '', 'g');
  canonical_digits text;
begin
  if actor_id is null then
    raise exception 'Authentication required';
  end if;
  perform pearl_private.assert_current_pearl_session();

  if left(digits, 2) = '00' then
    digits := substring(digits from 3);
  end if;

  -- Uganda local mobile notation: 07XXXXXXXX or 7XXXXXXXX.
  if length(digits) = 10 and left(digits, 1) = '0' then
    canonical_digits := '256' || substring(digits from 2);
  elsif length(digits) = 9 and left(digits, 1) in ('7', '3', '2') then
    canonical_digits := '256' || digits;
  else
    canonical_digits := digits;
  end if;

  if char_length(cleaned) < 3 and length(canonical_digits) < 7 then
    return;
  end if;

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
        length(canonical_digits) >= 7
        and u.phone_confirmed_at is not null
        and (
          regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g') = canonical_digits
          or (
            length(regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g')) = 10
            and left(regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g'), 1) = '0'
            and '256' || substring(regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g') from 2) = canonical_digits
          )
          or (
            length(regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g')) = 9
            and '256' || regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g') = canonical_digits
          )
        )
      )
    )
    and not exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = actor_id and b.blocked_id = p.id)
         or (b.blocker_id = p.id and b.blocked_id = actor_id)
    )
  order by
    case when lower(coalesce(p.username, '')) = cleaned then 0 else 1 end,
    p.display_name
  limit 20;
end;
$$;

revoke all on function public.search_discoverable_people(text) from public, anon;
grant execute on function public.search_discoverable_people(text) to authenticated;
