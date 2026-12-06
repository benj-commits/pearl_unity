-- In-app notifications and privacy-conscious last-seen presence.
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  conversation_id uuid references public.conversations(id) on delete cascade,
  message_id uuid references public.messages(id) on delete cascade,
  notification_type text not null check (notification_type in ('message','group_message')),
  title text not null check (char_length(title) between 1 and 100),
  body text not null default '' check (char_length(body) <= 160),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index notifications_user_unread_idx on public.notifications(user_id, created_at desc) where read_at is null;
create index notifications_user_created_idx on public.notifications(user_id, created_at desc);

create table public.notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  messages_enabled boolean not null default true,
  group_messages_enabled boolean not null default true,
  updated_at timestamptz not null default now()
);

create table public.user_presence (
  user_id uuid primary key references auth.users(id) on delete cascade,
  last_seen_at timestamptz not null default now(),
  is_online boolean not null default false,
  updated_at timestamptz not null default now()
);

alter table public.notifications enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.user_presence enable row level security;

create policy notifications_read_own on public.notifications for select to authenticated using (user_id = auth.uid());
create policy notification_preferences_read_own on public.notification_preferences for select to authenticated using (user_id = auth.uid());
create policy notification_preferences_insert_own on public.notification_preferences for insert to authenticated with check (user_id = auth.uid());
create policy notification_preferences_update_own on public.notification_preferences for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy presence_read_self_or_chat_members on public.user_presence for select to authenticated using (
  user_id = auth.uid() or exists (
    select 1 from public.conversation_members mine
    join public.conversation_members peer on peer.conversation_id = mine.conversation_id
    where mine.user_id = auth.uid() and peer.user_id = user_presence.user_id
  )
);

revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
revoke all on public.notification_preferences from anon, authenticated;
grant select, insert, update (messages_enabled, group_messages_enabled, updated_at) on public.notification_preferences to authenticated;
revoke all on public.user_presence from anon, authenticated;
grant select on public.user_presence to authenticated;

create or replace function public.set_my_presence(online boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  insert into public.user_presence(user_id, is_online, last_seen_at, updated_at)
  values (auth.uid(), online, now(), now())
  on conflict (user_id) do update set
    is_online = excluded.is_online,
    last_seen_at = now(),
    updated_at = now();
end;
$$;

create or replace function public.mark_notification_read(target_notification_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.notifications set read_at = coalesce(read_at, now())
  where id = target_notification_id and user_id = auth.uid();
end;
$$;

create or replace function public.mark_all_notifications_read()
returns void language sql security definer set search_path = '' as $$
  update public.notifications set read_at = now()
  where user_id = auth.uid() and read_at is null;
$$;

grant execute on function public.set_my_presence(boolean) to authenticated;
grant execute on function public.mark_notification_read(uuid) to authenticated;
grant execute on function public.mark_all_notifications_read() to authenticated;

create or replace function public.notify_conversation_members()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  recipient record;
  kind text;
  sender_name text;
begin
  select c.kind::text into kind from public.conversations c where c.id = new.conversation_id;
  select coalesce(nullif(p.display_name, ''), 'Pearl Unity user') into sender_name
    from public.profiles p where p.id = new.sender_id;
  for recipient in
    select cm.user_id from public.conversation_members cm
    where cm.conversation_id = new.conversation_id and cm.user_id <> new.sender_id
  loop
    if exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = recipient.user_id and b.blocked_id = new.sender_id)
         or (b.blocker_id = new.sender_id and b.blocked_id = recipient.user_id)
    ) and kind = 'direct' then
      continue;
    end if;
    if exists (select 1 from public.notification_preferences np where np.user_id = recipient.user_id
      and ((kind = 'group' and not np.group_messages_enabled) or (kind = 'direct' and not np.messages_enabled))) then
      continue;
    end if;
    insert into public.notifications(user_id, actor_id, conversation_id, message_id, notification_type, title, body)
    values (recipient.user_id, new.sender_id, new.conversation_id, new.id,
      case when kind = 'group' then 'group_message' else 'message' end,
      case when kind = 'group' then 'New group message' else 'New message' end,
      case when new.message_type in ('image','file','voice') then sender_name || ' sent an attachment' else sender_name || ' sent you a message' end);
  end loop;
  return new;
end;
$$;
create trigger messages_create_notifications after insert on public.messages
for each row execute function public.notify_conversation_members();

-- Presence becomes stale automatically after 2 minutes; clients should refresh while active.
create or replace view public.user_presence_status with (security_invoker = true) as
select user_id,
  (is_online and updated_at > now() - interval '2 minutes') as is_online,
  last_seen_at
from public.user_presence;
grant select on public.user_presence_status to authenticated;

-- Realtime notification updates for the signed-in user's notification list.
alter table public.notifications replica identity full;
do $$ begin
  alter publication supabase_realtime add table public.notifications;
exception when duplicate_object then null;
when undefined_object then null;
end $$;
