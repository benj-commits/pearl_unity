-- Security-definer helper prevents recursive RLS evaluation on circle_members.
create or replace function public.is_circle_member(target_circle uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.circle_members cm
    where cm.circle_id = target_circle
      and cm.user_id = (select auth.uid())
  );
$$;
revoke all on function public.is_circle_member(uuid) from public, anon;
grant execute on function public.is_circle_member(uuid) to authenticated;

drop policy if exists "circle_members_read_circle" on public.circle_members;
create policy "circle_members_read_circle" on public.circle_members for select to authenticated
using (public.is_circle_member(circle_id));
