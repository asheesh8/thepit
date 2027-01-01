-- Usernames, picture links, text length and posting speed.
-- Run after function-quotas.sql. Safe to re-run.
-- Existing rows are left alone: each rule applies only to values that change.

begin;

-- Usernames and picture links ------------------------------------------------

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
  if tg_op = 'INSERT' or new.avatar_url is distinct from old.avatar_url then
    if coalesce(new.avatar_url, '') <> ''
      and (length(new.avatar_url) > 1000 or new.avatar_url !~ '^https?://[^[:space:]"''()<>\\]+$') then
      raise exception 'That picture link is not valid.' using errcode = '23514';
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

-- Trades and the journal have no speed limit, so syncing a phone is not slowed down.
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

-- Cleanup is for signed-in users ---------------------------------------------

revoke all on function public.cleanup_stale_live_rooms() from public, anon;
grant execute on function public.cleanup_stale_live_rooms() to authenticated, service_role;

commit;

-- To see usernames that would not be allowed today:
--   select id, username from public.profiles where username !~ '^[a-z0-9_]{3,30}$';
