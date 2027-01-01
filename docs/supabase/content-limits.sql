-- Usernames, picture and video links, text length, posting speed and dates.
-- Run after function-quotas.sql. Safe to re-run.
-- Existing rows are left alone: each rule applies only to values that change.

begin;

-- Usernames and picture links ------------------------------------------------

-- Pictures and videos must be files uploaded here. The project's own address
-- comes from the signed-in person's token, so nothing needs to be filled in.
create or replace function public.is_uploaded_file(p_url text)
returns boolean
language sql
stable
set search_path = ''
as $$
  select coalesce(p_url, '') = '' or auth.uid() is null or coalesce(
    length(p_url) <= 1000
    and p_url ~ '^https?://[^[:space:]"''()<>\\]+$'
    and starts_with(p_url, substring(auth.jwt()->>'iss' from '^https?://[^/]+') || '/storage/v1/object/public/'),
    false);
$$;

create or replace function public.check_file_link()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_new text := to_jsonb(new)->>tg_argv[0];
begin
  if (tg_op = 'INSERT' or v_new is distinct from to_jsonb(old)->>tg_argv[0])
    and not public.is_uploaded_file(v_new) then
    raise exception 'Pictures and videos have to be uploaded here.' using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists check_file_link on public.profiles;
create trigger check_file_link before insert or update on public.profiles
  for each row execute function public.check_file_link('avatar_url');
drop trigger if exists check_file_link on public.posts;
create trigger check_file_link before insert or update on public.posts
  for each row execute function public.check_file_link('media_url');
drop trigger if exists check_file_link on public.entries;
create trigger check_file_link before insert or update on public.entries
  for each row execute function public.check_file_link('chart_url');

create or replace function public.check_profile_fields()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' or new.username is distinct from old.username then
    if new.username !~ '^[a-z0-9_]{3,30}$' then
      raise exception 'Usernames use 3 to 30 lowercase letters, numbers and _.' using errcode = '23514';
    end if;
    if exists (
      select 1 from public.profiles p
      where lower(p.username) = new.username and p.id <> new.id
    ) then
      raise exception 'Username already taken' using errcode = '23505';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists check_profile_fields on public.profiles;
create trigger check_profile_fields
  before insert or update on public.profiles
  for each row execute function public.check_profile_fields();

-- New accounts always get a valid, free username.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := left(regexp_replace(
    lower(coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1), '')),
    '[^a-z0-9_]', '', 'g'), 15);
begin
  if length(v_name) < 3 then
    v_name := 'user_' || left(new.id::text, 8);
  end if;
  if exists (select 1 from public.profiles p where lower(p.username) = v_name) then
    v_name := v_name || '_' || left(replace(new.id::text, '-', ''), 12);
  end if;
  -- profile-email-cleanup.sql keeps the email column empty once it has run.
  insert into public.profiles (id, username, email)
  values (new.id, v_name, coalesce(new.email, ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Text length ------------------------------------------------------------------

-- One rule for every text, list and JSON column of a table.
create or replace function public.limit_text_length()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_max integer := tg_argv[0]::integer;
  v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) else '{}'::jsonb end;
  v_field record;
begin
  for v_field in select key, value from jsonb_each(to_jsonb(new)) loop
    if jsonb_typeof(v_field.value) in ('string', 'array', 'object')
      and length(v_field.value #>> '{}') > v_max
      and v_field.value is distinct from v_old -> v_field.key then
      raise exception 'That is too long. The limit is % characters.', v_max using errcode = '23514';
    end if;
  end loop;
  return new;
end;
$$;

do $$
declare r record;
begin
  for r in
    select * from (values
      ('profiles', 2000), ('posts', 5000), ('comments', 2000), ('post_comments', 2000),
      ('callout_threads', 2000), ('callout_replies', 2000), ('live_room_messages', 4000),
      ('live_room_action_items', 2000), ('live_rooms', 20000), ('resources', 2000),
      ('pinned_rules', 2000), ('daily_checkins', 5000), ('user_badges', 200),
      ('prop_accounts', 5000), ('payouts', 5000),
      ('entries', 20000), ('strategies', 20000), ('backtest_reflections', 20000)
    ) as t(name, max_chars)
    where to_regclass('public.' || t.name) is not null
  loop
    execute format('drop trigger if exists limit_text_length on public.%I', r.name);
    execute format(
      'create trigger limit_text_length before insert or update on public.%I
       for each row execute function public.limit_text_length(%L)', r.name, r.max_chars);
  end loop;
end $$;

-- Posting speed ------------------------------------------------------------------

-- Private trades and journal entries have no speed limit, so syncing a phone is not
-- slowed down. Sharing them publicly does (below).
create or replace function public.limit_posting_speed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.take_quota(
    'speed:' || tg_table_name || ':' || auth.uid(), tg_argv[0]::integer, 60
  ) then
    raise exception 'You are going too fast. Wait a minute.' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

do $$
declare r record;
begin
  for r in
    select * from (values
      ('posts', 10), ('comments', 30), ('post_comments', 30), ('callout_threads', 20),
      ('callout_replies', 30), ('live_room_messages', 60), ('live_rooms', 10),
      ('live_room_action_items', 30), ('live_room_members', 60), ('resources', 30), ('follows', 60)
    ) as t(name, per_minute)
    where to_regclass('public.' || t.name) is not null
  loop
    execute format('drop trigger if exists limit_posting_speed on public.%I', r.name);
    execute format(
      'create trigger limit_posting_speed before insert on public.%I
       for each row execute function public.limit_posting_speed(%L)', r.name, r.per_minute);
  end loop;
end $$;

do $$
declare r record;
begin
  for r in
    select * from (values ('entries', 30), ('strategies', 30), ('backtest_reflections', 30)) as t(name, per_minute)
  loop
    execute format('drop trigger if exists limit_sharing_speed on public.%I', r.name);
    execute format('drop trigger if exists limit_sharing_speed_update on public.%I', r.name);
    execute format(
      'create trigger limit_sharing_speed before insert on public.%I
       for each row when (new.is_public) execute function public.limit_posting_speed(%L)', r.name, r.per_minute);
    execute format(
      'create trigger limit_sharing_speed_update before update on public.%I
       for each row when (new.is_public and not old.is_public)
       execute function public.limit_posting_speed(%L)', r.name, r.per_minute);
  end loop;
end $$;

-- Dates ------------------------------------------------------------------------------

-- The database sets when something was written. It never changes afterwards.
-- Trades and strategies may be dated earlier, because a phone can send them later.
-- A phone whose clock runs fast gets the current time, so its sync is not refused.
create or replace function public.set_created_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    new.created_at := old.created_at;
  elsif tg_argv[0] = 'earlier is fine' then
    new.created_at := least(new.created_at, now());
  else
    new.created_at := now();
  end if;
  return new;
end;
$$;

-- Chats are sorted by updated_at, and empty rooms are found by last_seen.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is not null and (tg_op = 'INSERT' or new.updated_at is distinct from old.updated_at) then
    new.updated_at := now();
  end if;
  return new;
end;
$$;

create or replace function public.set_last_seen()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is not null then
    new.last_seen := least(new.last_seen, now());
  end if;
  return new;
end;
$$;

do $$
declare r record;
begin
  for r in
    select * from (values
      ('posts', 'now'), ('comments', 'now'), ('post_comments', 'now'), ('callout_threads', 'now'),
      ('callout_replies', 'now'), ('live_rooms', 'now'), ('live_room_messages', 'now'),
      ('live_room_action_items', 'now'), ('reactions', 'now'), ('post_reactions', 'now'), ('follows', 'now'),
      ('entries', 'earlier is fine'), ('strategies', 'earlier is fine'), ('backtest_reflections', 'earlier is fine')
    ) as t(name, rule)
    where to_regclass('public.' || t.name) is not null
  loop
    execute format('drop trigger if exists set_created_at on public.%I', r.name);
    execute format(
      'create trigger set_created_at before insert or update on public.%I
       for each row execute function public.set_created_at(%L)', r.name, r.rule);
  end loop;
end $$;

drop trigger if exists set_updated_at on public.live_rooms;
create trigger set_updated_at before insert or update on public.live_rooms
  for each row execute function public.set_updated_at();
drop trigger if exists set_last_seen on public.live_room_presence;
create trigger set_last_seen before insert or update on public.live_room_presence
  for each row execute function public.set_last_seen();

-- Cleanup is for signed-in users ---------------------------------------------

revoke all on function public.cleanup_stale_live_rooms() from public, anon;
grant execute on function public.cleanup_stale_live_rooms() to authenticated, service_role;

commit;

-- To see usernames that would not be allowed today:
--   select id, username from public.profiles where username !~ '^[a-z0-9_]{3,30}$';
-- Before running: these addresses should all be the project's own address, the same
-- one that sign-in tokens carry as "iss". With a custom domain they can differ.
--   select distinct substring(avatar_url from '^https?://[^/]+') from public.profiles
--   union select substring(media_url from '^https?://[^/]+') from public.posts
--   union select substring(chart_url from '^https?://[^/]+') from public.entries;
