-- Notifications for the phone apps: where each phone is reached, what its owner allows,
-- and the list of what others did. The website needs none of this and keeps working as it is.
-- Run after function-quotas.sql, live-channel-access.sql and floor.sql. Safe to re-run.
--
-- Nothing is sent until supabase/functions/notify is deployed and both of these are in the vault:
--   select vault.create_secret('https://<project>.supabase.co/functions/v1/notify', 'notify_url');
--   select vault.create_secret('<a long random text, the same as the NOTIFY_SECRET function secret>', 'notify_secret');

create extension if not exists pg_net;

-- An iPhone has two addresses, one for alerts and one for calls. An Android phone has one for both, kept as 'alert'.
create table if not exists public.devices (
  token      text        primary key,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  kind       text        not null check (kind in ('alert', 'call')),
  platform   text        not null check (platform in ('ios', 'android')),
  app        text        not null check (length(app) <= 200),
  is_test    boolean     not null default false,
  updated_at timestamptz not null default now(),
  -- Google's installation IDs are 22 characters. Apple's tokens are longer.
  constraint devices_token_length check (length(token) between (case platform when 'android' then 20 else 32 end) and 4096)
);
create index if not exists devices_user_id_idx on public.devices(user_id);

create table if not exists public.alert_settings (
  user_id  uuid    primary key references public.profiles(id) on delete cascade,
  calls    boolean not null default true,
  messages boolean not null default true,
  groups   boolean not null default false
);

-- Only through the functions below. Nobody can look up where someone else's phone is reached.
alter table public.devices enable row level security;
alter table public.alert_settings enable row level security;
revoke all on public.devices, public.alert_settings from public, anon, authenticated;
grant select, delete on public.devices to service_role;
grant select on public.alert_settings to service_role;

-- A phone belongs to whoever signed in on it last. Twenty phones are more than anyone has.
create or replace function public.register_device(p_token text, p_kind text, p_platform text, p_app text, p_test boolean default false)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  -- Only what Apple and Google really hand out.
  if p_token !~ (case p_platform when 'ios' then '^[0-9A-Fa-f]+$' else '^[A-Za-z0-9_:.-]+$' end)
    or length(p_token) not between (case p_platform when 'android' then 20 else 32 end) and 4096
    or p_app !~ '^[A-Za-z0-9.-]{1,155}$' then
    raise exception 'That is not a phone address.' using errcode = '22023';
  end if;
  insert into public.devices as d (token, user_id, kind, platform, app, is_test)
  values (p_token, auth.uid(), p_kind, p_platform, p_app, p_test)
  on conflict (token) do update set user_id = excluded.user_id, kind = excluded.kind, platform = excluded.platform,
    app = excluded.app, is_test = excluded.is_test, updated_at = now();
  delete from public.devices where token in (
    select token from public.devices where user_id = auth.uid() order by updated_at desc offset 20);
end;
$$;

create or replace function public.forget_device(p_token text)
returns void language sql security definer set search_path = '' as $$
  delete from public.devices where token = p_token and user_id = auth.uid();
$$;

create or replace function public.set_alerts(p_calls boolean, p_messages boolean, p_groups boolean)
returns void language sql security definer set search_path = '' as $$
  insert into public.alert_settings (user_id, calls, messages, groups) values (auth.uid(), p_calls, p_messages, p_groups)
  on conflict (user_id) do update set calls = excluded.calls, messages = excluded.messages, groups = excluded.groups;
$$;

-- What others did that is about me, newest first. Runs as the caller, so the usual access rules decide what shows.
drop function if exists public.my_notices(integer);
create function public.my_notices(p_limit integer default 60)
returns table (id text, kind text, who text, photo text, symbol text, words text, entry uuid, post uuid, at timestamptz)
language sql stable security invoker set search_path = '' as $$
  select n.id, n.kind, p.username, nullif(p.avatar_url, ''), n.symbol, left(n.words, 200), n.entry, n.post, n.at
  from (
    select 'f' || f.follower_id id, 'follow' kind, f.follower_id who, null::text symbol, null::text words, null::uuid entry, null::uuid post, f.created_at at
      from public.follows f where f.following_id = (select auth.uid())
    union all
    select 'r' || r.entry_id || r.user_id, r.type, r.user_id, e.symbol, null, e.id, null, r.created_at
      from public.reactions r join public.entries e on e.id = r.entry_id where e.user_id = (select auth.uid())
    union all
    select 'c' || c.id, 'comment', c.user_id, e.symbol, c.body, e.id, null, c.created_at
      from public.comments c join public.entries e on e.id = c.entry_id where e.user_id = (select auth.uid())
    union all
    select 't' || t.id, 'review', t.user_id, e.symbol, t.body, e.id, null, t.created_at
      from public.callout_threads t join public.entries e on e.id = t.entry_id where e.user_id = (select auth.uid())
    union all
    select 'q' || r.post_id || r.user_id, r.type, r.user_id, null, null, null, o.id, r.created_at
      from public.post_reactions r join public.posts o on o.id = r.post_id where o.user_id = (select auth.uid())
    union all
    select 'd' || c.id, 'comment', c.user_id, null, c.body, null, o.id, c.created_at
      from public.post_comments c join public.posts o on o.id = c.post_id where o.user_id = (select auth.uid())
  ) n
  join public.profiles p on p.id = n.who
  where n.who <> (select auth.uid())
    -- Nothing from anyone on the other side of a block, also from before it.
    and n.who <> all ((select private.hidden_people())::uuid[])
  order by n.at desc
  limit least(greatest(p_limit, 1), 200);
$$;

revoke all on function public.register_device(text, text, text, text, boolean), public.forget_device(text),
  public.set_alerts(boolean, boolean, boolean), public.my_notices(integer) from public, anon;
grant execute on function public.register_device(text, text, text, text, boolean), public.forget_device(text),
  public.set_alerts(boolean, boolean, boolean), public.my_notices(integer) to authenticated;

-- Who is told about a message, and how. A 📞 line in a direct message rings; the website and both apps write one for each call.
-- Ringing someone is limited to once every 20 seconds per chat, by the server's clock (take_quota in function-quotas.sql).
-- So ask only once for each message.
create or replace function public.notice_targets(p_message uuid)
returns table (token text, kind text, platform text, app text, is_test boolean, user_id uuid, how text, room_id uuid, sender uuid, who text, title text, body text)
language plpgsql volatile security definer set search_path = '' as $$
#variable_conflict use_column
declare v_ring text;
begin
  select 'ring:' || m.room_id || ':' || m.user_id into v_ring
    from public.live_room_messages m join public.live_rooms r on r.id = m.room_id
    where m.id = p_message and r.room_type = 'dm' and m.body like '📞%';
  if v_ring is not null and not public.take_quota(v_ring, 1, 20) then return; end if;
  return query
  with m as (
    select m.*, r.room_type, r.title as room_title, r.host_id, r.dm_peer_id, m.body like '📞%' as is_call
    from public.live_room_messages m join public.live_rooms r on r.id = m.room_id
    where m.id = p_message and r.room_type in ('dm', 'group')
  ), people as (
    select m.host_id as id from m union select m.dm_peer_id from m
    union select x.user_id from public.live_room_members x join m on m.room_id = x.room_id and m.room_type = 'group'
  )
  select d.token, d.kind, d.platform, d.app, d.is_test, d.user_id,
    case when m.is_call and m.room_type = 'dm' then 'ring' else 'tell' end,
    m.room_id, m.user_id, s.username,
    case when m.room_type = 'group' then m.room_title end,
    case when m.is_call then 'started a call' when m.body like '📋 CALL NOTES%' then 'sent notes from a call' else left(m.body, 300) end
  from m
  join public.profiles s on s.id = m.user_id
  join people on people.id <> m.user_id
    and not exists (select 1 from public.blocks b where (b.blocker_id, b.blocked_id) in ((people.id, m.user_id), (m.user_id, people.id)))
  join public.devices d on d.user_id = people.id
  left join public.alert_settings a on a.user_id = d.user_id
  where case
    when m.is_call and m.room_type = 'dm' then
      coalesce(a.calls, true) and (d.kind = 'call' or d.platform = 'android')
      and m.created_at > now() - interval '30 seconds'
      -- The same rule as for the live ring: both follow each other.
      and exists (select 1 from public.follows f where f.follower_id = m.user_id and f.following_id = people.id)
      and exists (select 1 from public.follows f where f.follower_id = people.id and f.following_id = m.user_id)
    when m.room_type = 'dm' then coalesce(a.messages, true) and d.kind = 'alert'
    else coalesce(a.groups, false) and d.kind = 'alert'
  end;
end;
$$;
revoke all on function public.notice_targets(uuid) from public, anon, authenticated;
grant execute on function public.notice_targets(uuid) to service_role;

-- Hands each new message to the notify function. A message is always saved, whatever happens here.
create or replace function public.pass_on_message()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'notify_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is not null and v_secret is not null then
    perform net.http_post(url := v_url, body := jsonb_build_object('message', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret), timeout_milliseconds := 10000);
  end if;
  return null;
exception when others then
  raise warning 'notification not passed on: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.pass_on_message() from public, anon, authenticated;

drop trigger if exists pass_on_message on public.live_room_messages;
create trigger pass_on_message after insert on public.live_room_messages
  for each row execute function public.pass_on_message();

notify pgrst, 'reload schema';
