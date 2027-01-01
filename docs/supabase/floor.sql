-- =============================================================================
-- THE FLOOR: what the iPhone app needs for posts, people and chats
-- =============================================================================
-- Blocking, reporting, a word filter and bans, then the functions the app reads from.
-- Apple asks for the first four in any app where people post (App Review Guideline 1.2).
-- They hold on the website too, because they live in the database.
--
-- Run after schema.sql and after every other file in this folder, because some of those files replace the rules
-- on the same tables. Safe to run again, and it should be run again after any of them.

-- -----------------------------------------------------------------------------
-- 1. Blocks
-- -----------------------------------------------------------------------------
create table if not exists public.blocks (
  blocker_id uuid        not null default auth.uid() references public.profiles(id) on delete cascade,
  blocked_id uuid        not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index if not exists blocks_blocked_id_idx on public.blocks(blocked_id);
alter table public.blocks enable row level security;
drop policy if exists "Users can manage own blocks" on public.blocks;
create policy "Users can manage own blocks" on public.blocks for all to authenticated
  using ((select auth.uid()) = blocker_id) with check ((select auth.uid()) = blocker_id);

-- A block ends the following, both ways.
create or replace function public.end_follows_on_block()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from public.follows where (follower_id, following_id) in ((new.blocker_id, new.blocked_id), (new.blocked_id, new.blocker_id));
  return null;
end;
$$;
drop trigger if exists end_follows_on_block on public.blocks;
create trigger end_follows_on_block after insert on public.blocks for each row execute function public.end_follows_on_block();

-- -----------------------------------------------------------------------------
-- 2. Bans. Only the owner can add one.
-- -----------------------------------------------------------------------------
create table if not exists public.floor_bans (
  user_id    uuid        primary key references public.profiles(id) on delete cascade,
  reason     text        not null default '',
  created_at timestamptz not null default now()
);
alter table public.floor_bans enable row level security;
revoke all on public.floor_bans from public, anon, authenticated;

-- What the rules ask the database. Kept in a schema the API doesn't offer, so nobody can ask it who blocked them.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to anon, authenticated;

-- Everyone this person shouldn't see: blocked, either way round, or banned. Asked once for each question, not once for each row.
create or replace function private.hidden_people()
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(x.id), '{}') from (
    select b.blocked_id as id from public.blocks b where b.blocker_id = auth.uid()
    union select b.blocker_id from public.blocks b where b.blocked_id = auth.uid()
    union select f.user_id from public.floor_bans f where f.user_id is distinct from auth.uid()
  ) x;
$$;

-- No search path set here, so that Postgres can fold it into the question that uses it.
create or replace function private.is_hidden(other uuid)
returns boolean language sql stable as $$ select coalesce(other = any ((select private.hidden_people())::uuid[]), false) $$;

-- The other person in the caller's own direct chat. Null in a group, and for anyone who isn't in the chat.
create or replace function private.chat_peer(room uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select case when r.host_id = auth.uid() then r.dm_peer_id else r.host_id end
  from public.live_rooms r where r.id = room and r.room_type = 'dm' and auth.uid() in (r.host_id, r.dm_peer_id);
$$;
revoke all on function private.hidden_people(), private.is_hidden(uuid), private.chat_peer(uuid) from public;
grant execute on function private.hidden_people(), private.is_hidden(uuid), private.chat_peer(uuid) to anon, authenticated;

-- "Restrictive" rules only ever take away, whatever the other rules on a table allow.
do $$
declare t text;
begin
  foreach t in array array['entries', 'posts', 'comments', 'post_comments', 'callout_threads', 'callout_replies', 'live_room_messages', 'live_room_action_items', 'strategies', 'backtest_reflections', 'resources'] loop
    execute format('drop policy if exists "Blocked and banned people are hidden" on public.%I', t);
    execute format('create policy "Blocked and banned people are hidden" on public.%I as restrictive for select using (user_id <> all ((select private.hidden_people())::uuid[]))', t);
  end loop;
end $$;

drop policy if exists "No following past a block" on public.follows;
create policy "No following past a block" on public.follows as restrictive for insert with check (not private.is_hidden(following_id));
drop policy if exists "No chats past a block" on public.live_rooms;
create policy "No chats past a block" on public.live_rooms as restrictive for insert with check (dm_peer_id is null or not private.is_hidden(dm_peer_id));
-- A direct chat also has shared notes and a title.
drop policy if exists "No changes past a block" on public.live_rooms;
create policy "No changes past a block" on public.live_rooms as restrictive for update using (room_type <> 'dm' or not (private.is_hidden(host_id) or private.is_hidden(dm_peer_id)));
drop policy if exists "No messages past a block" on public.live_room_messages;
create policy "No messages past a block" on public.live_room_messages as restrictive for insert with check (not private.is_hidden(private.chat_peer(room_id)));
drop policy if exists "No to-dos past a block" on public.live_room_action_items;
create policy "No to-dos past a block" on public.live_room_action_items as restrictive for insert with check (not private.is_hidden(private.chat_peer(room_id)));
-- The lookup runs as the writer, who can't see a post by someone on the other side of a block.
drop policy if exists "No replies past a block" on public.post_comments;
create policy "No replies past a block" on public.post_comments as restrictive for insert with check (exists (select 1 from public.posts p where p.id = post_id));
drop policy if exists "No props past a block" on public.post_reactions;
create policy "No props past a block" on public.post_reactions as restrictive for insert with check (exists (select 1 from public.posts p where p.id = post_id));

-- Earlier copies of this file had these where the API could reach them.
drop function if exists public.is_hidden(uuid);
drop function if exists public.chat_peer(uuid);

-- Someone who is banned keeps their own journal, and can't do anything another person would see.
create or replace function private.is_banned()
returns boolean language sql stable security definer set search_path = '' as $$ select exists (select 1 from public.floor_bans b where b.user_id = auth.uid()) $$;
revoke all on function private.is_banned() from public;
grant execute on function private.is_banned() to anon, authenticated;

create or replace function private.guard_ban()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if private.is_banned() then
    raise sqlstate 'PT423' using message = 'You can''t post here any more.';
  end if;
  return new;
end;
$$;
do $$
declare t text;
begin
  foreach t in array array['reactions', 'post_reactions', 'follows', 'live_rooms', 'live_room_members'] loop
    execute format('drop trigger if exists guard_ban on public.%I', t);
    execute format('create trigger guard_ban before insert or update on public.%I for each row execute function private.guard_ban()', t);
  end loop;
end $$;
drop trigger if exists guard_ban on public.profiles;
create trigger guard_ban before update on public.profiles for each row
  when ((new.username, new.bio, new.avatar_url, new.goal_text) is distinct from (old.username, old.bio, old.avatar_url, old.goal_text)) execute function private.guard_ban();

-- Live channels have their own table of rules.
do $$
begin
  if to_regclass('realtime.messages') is not null then
    drop policy if exists "Nothing live from banned people" on realtime.messages;
    create policy "Nothing live from banned people" on realtime.messages as restrictive for insert to authenticated with check (not (select private.is_banned()));
  end if;
end $$;

-- Taking back a callout. The website has no button for it, so there was no rule for it either.
drop policy if exists "Users can delete own callout threads" on public.callout_threads;
create policy "Users can delete own callout threads" on public.callout_threads for delete using (auth.uid() = user_id);
drop policy if exists "Users can delete own callout replies" on public.callout_replies;
create policy "Users can delete own callout replies" on public.callout_replies for delete using (auth.uid() = user_id);

-- -----------------------------------------------------------------------------
-- 3. The word filter
-- -----------------------------------------------------------------------------
-- Slurs, threats and the like, kept as md5 so they can't be read here. To add one:
--   insert into public.floor_words values (md5('the word, lower case')) on conflict do nothing;
create table if not exists public.floor_words (hash text primary key);
alter table public.floor_words enable row level security;
revoke all on public.floor_words from public, anon, authenticated;
insert into public.floor_words (hash) values
  ('c35312fb3a7e05b7a44db2326bd29040'),
  ('bf4b3ba0692b4378406f3df1df1e326a'),
  ('9271d6eecedd55fcfa6143a33029d496'),
  ('3d3817de53ed48d3339093ac676bf54e'),
  ('cb205edee16b24366c871cf55e781346'),
  ('bf4b7336538de8c86aa71732ab9db5ac'),
  ('c592eff5625d551b0c5be656377ff871'),
  ('038e807e75bb90bf7c8f2cc3ee754a7b'),
  ('066fc7b468bbf62055fe69a4f097de90'),
  ('6d892e8e395f9b010aad0598a086f8d7'),
  ('2ea76074f435b632da8c40fed59333bf'),
  ('89116b7f25f9b630cb70569fc78e6de3'),
  ('f5ab462e064d758a6e082ddb6d991ac0'),
  ('b9da657f3b91836dcd0f4bc960076cac'),
  ('f9e06fb9d5ff2500fb76873475d7636d'),
  ('feb3d1b8115e4a252ff280c3f7e25796'),
  ('1d123b3c5603b87fd84e1a48ba0bed6c'),
  ('cfc4489a4710429a702dd8feef158ecc'),
  ('9caca7f2d136593e6f5a7e505dbe62b9'),
  ('b52b073595ccb35eaebb87178227b779'),
  ('fea321ba42e9f3c587f652f07c7f19d4'),
  ('0a47484cf8a49fd036e1acf41c7619f7'),
  ('7990139b8697d215f9bc9f4e45830f0c'),
  ('47cc5ebe9e62cd1c065e797efec57dde'),
  ('2d2b0783a2ca0e0df1e60fd7dd24d526'),
  ('4817b427887ac9f198addb0fc617bf62'),
  ('8eec5df1378a629d6a9f8e74457973a8'),
  ('78545ecf2dc9bd313ab9ec1fa6d1d08d'),
  ('848908bf8a95da5c02067fbb8e714f86'),
  ('a066ac9d2178452054bd0ba2c8daed9c'),
  ('96897d739f411ad9bdb1db4528083869'),
  ('8f3974cd7f9c9a68497bbf72f89afcd3'),
  ('f2b0dad8541a1f82911ff69e73430340'),
  ('602e29c8ec63ca2aa547f4b74f4c6175'),
  ('db0890da6181ab3fc6e451e8b86e4333'),
  ('29c4d3b40280ae810fb4a81681e4417b'),
  ('4c41613074ea023f700f1442c641c073'),
  ('bc0032731859ab814b973aee5f7e6c01')
on conflict do nothing;

-- Looks at single words and at two words in a row, and sees through 1 for i, 3 for e and so on.
create or replace function public.has_floor_word(said text)
returns boolean language sql stable security definer set search_path = '' as $$
  with w as (
    select x, n from regexp_split_to_table(translate(lower(coalesce(said, '')), '01345@$7', 'oieasast'), '[^a-z]+') with ordinality as t(x, n) where x <> ''
  ), pairs as (select x || ' ' || lead(x) over (order by n) as x from w)
  select exists (select 1 from public.floor_words f where f.hash in (select md5(x) from w union all select md5(x) from pairs where x is not null));
$$;

create or replace function public.guard_floor()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  row jsonb := to_jsonb(new);
  said text;
begin
  -- A private trade or strategy is nobody else's business.
  if tg_table_name <> 'live_rooms' and row ? 'is_public' and not (row->>'is_public')::boolean then return new; end if;
  if auth.uid() is not null and tg_table_name <> 'profiles' and exists (select 1 from public.floor_bans b where b.user_id = auth.uid()) then
    raise sqlstate 'PT423' using message = 'You can''t post here any more.';
  end if;
  -- The title of a direct chat is made by the app, out of two ids.
  if row->>'room_type' = 'dm' then row := row - 'title'; end if;
  said := concat_ws(' . ', row->>'body', row->>'agenda', row->>'notes', row->>'music_title', row->>'reflection', row->>'what_id_do_differently', row->>'symbol', row->>'username', row->>'bio',
    row->>'title', row->>'name', row->>'market', row->>'timeframes', row->>'setup_conditions', row->>'entry_rules', row->>'stop_rules', row->>'take_profit_rules', row->>'invalidation_rules',
    row->>'risk_rules', row->>'mistakes_to_avoid', row->>'example_notes', row->>'mantra', row->>'lesson', row->>'next_follow_through', row->>'goal_text', row->>'details');
  if public.has_floor_word(said) then
    raise sqlstate 'PT422' using message = 'That has a word in it that isn''t allowed here.';
  end if;
  return new;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['entries', 'posts', 'comments', 'post_comments', 'callout_threads', 'callout_replies', 'live_room_messages', 'live_room_action_items', 'strategies', 'backtest_reflections', 'resources'] loop
    execute format('drop trigger if exists guard_floor on public.%I', t);
    execute format('create trigger guard_floor before insert or update on public.%I for each row execute function public.guard_floor()', t);
  end loop;
end $$;
-- Only when the words in a room change, so music and the like go on working in an old one.
drop trigger if exists guard_floor_new on public.live_rooms;
drop trigger if exists guard_floor on public.live_rooms;
create trigger guard_floor_new before insert on public.live_rooms for each row execute function public.guard_floor();
create trigger guard_floor before update on public.live_rooms for each row
  when ((new.title, new.agenda, new.notes, new.music_title) is distinct from (old.title, old.agenda, old.notes, old.music_title)) execute function public.guard_floor();
-- Only when a name, bio or goal changes, so an old one never stops somebody saving something else.
drop trigger if exists guard_floor_new on public.profiles;
drop trigger if exists guard_floor on public.profiles;
create trigger guard_floor_new before insert on public.profiles for each row execute function public.guard_floor();
create trigger guard_floor before update on public.profiles for each row
  when ((new.username, new.bio, new.goal_text) is distinct from (old.username, old.bio, old.goal_text)) execute function public.guard_floor();

-- -----------------------------------------------------------------------------
-- 4. Reports
-- -----------------------------------------------------------------------------
create table if not exists public.reports (
  id          uuid        primary key default gen_random_uuid(),
  reporter_id uuid        not null default auth.uid() references public.profiles(id) on delete cascade,
  kind        text        not null,
  target_id   uuid        not null,
  reason      text        not null check (reason in ('hateful', 'harassing', 'sexual', 'selling', 'other')),
  -- Filled in by the database, so a report can't put words in someone's mouth, and deleting the post doesn't hide it.
  about_id    uuid        references public.profiles(id) on delete cascade,
  copy        text        not null default '',
  created_at  timestamptz not null default now(),
  handled_at  timestamptz,
  unique (reporter_id, kind, target_id)
);
alter table public.reports drop constraint if exists reports_kind_check;
alter table public.reports add constraint reports_kind_check
  check (kind in ('trade', 'post', 'comment', 'post_comment', 'callout', 'callout_reply', 'message', 'person', 'strategy', 'backtest', 'need', 'resource'));
alter table public.reports enable row level security;
drop policy if exists "Users can report" on public.reports;
create policy "Users can report" on public.reports for insert to authenticated with check ((select auth.uid()) = reporter_id);
drop policy if exists "Users can see own reports" on public.reports;
create policy "Users can see own reports" on public.reports for select to authenticated using ((select auth.uid()) = reporter_id);
-- The reporter never gets the copy back, because they may have made up an id for something they can't open.
revoke all on public.reports from anon, authenticated;
grant insert (kind, target_id, reason) on public.reports to authenticated;
grant select (reporter_id, kind, target_id) on public.reports to authenticated;

create or replace function public.fill_report()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.handled_at := null;
  new.created_at := now();
  case new.kind
    when 'trade'         then select e.user_id, concat_ws(' | ', e.direction, e.symbol, e.pnl, e.reflection, e.what_id_do_differently) into new.about_id, new.copy from public.entries e where e.id = new.target_id and e.is_public;
    when 'post'          then select p.user_id, concat_ws(' | ', p.body, nullif(p.media_url, '')) into new.about_id, new.copy from public.posts p where p.id = new.target_id;
    when 'comment'       then select c.user_id, c.body into new.about_id, new.copy from public.comments c where c.id = new.target_id;
    when 'post_comment'  then select c.user_id, c.body into new.about_id, new.copy from public.post_comments c where c.id = new.target_id;
    when 'callout'       then select c.user_id, c.reason || ' | ' || c.body into new.about_id, new.copy from public.callout_threads c where c.id = new.target_id;
    when 'callout_reply' then select c.user_id, c.body into new.about_id, new.copy from public.callout_replies c where c.id = new.target_id;
    when 'message'       then select m.user_id, m.body into new.about_id, new.copy from public.live_room_messages m where m.id = new.target_id;
    when 'person'        then select p.id, concat_ws(' | ', p.username, p.bio, nullif(p.goal_text, '')) into new.about_id, new.copy from public.profiles p where p.id = new.target_id;
    when 'strategy'      then select x.user_id, to_jsonb(x)::text into new.about_id, new.copy from public.strategies x where x.id = new.target_id and x.is_public;
    when 'backtest'      then select x.user_id, concat_ws(' | ', x.title, x.body, x.lesson, x.next_follow_through) into new.about_id, new.copy from public.backtest_reflections x where x.id = new.target_id and x.is_public;
    -- From community-needs.sql and schema.sql.
    when 'need'          then select x.user_id, concat_ws(' | ', x.title, nullif(x.details, '')) into new.about_id, new.copy from public.feature_requests x where x.id = new.target_id;
    when 'resource'      then select x.user_id, concat_ws(' | ', x.title, x.url) into new.about_id, new.copy from public.resources x where x.id = new.target_id;
  end case;
  if new.about_id is null then raise sqlstate 'PT404' using message = 'That isn''t there any more.'; end if;
  new.copy := coalesce(new.copy, '');
  return new;
end;
$$;
drop trigger if exists fill_report on public.reports;
create trigger fill_report before insert on public.reports for each row execute function public.fill_report();

-- For the owner, in the SQL editor. Apple expects an answer within a day.
--   select id, kind, reason, copy, created_at from public.reports where handled_at is null order by created_at;
--   select public.handle_report('<id>');                                  nothing wrong with it
--   select public.handle_report('<id>', take_down => true);               take it down
--   select public.handle_report('<id>', take_down => true, ban => true);  and ban the person who wrote it
create or replace function public.handle_report(report uuid, take_down boolean default false, ban boolean default false)
returns void language plpgsql set search_path = '' as $$
declare r public.reports;
begin
  select * into strict r from public.reports where id = report;
  if take_down then
    case r.kind
      when 'trade'         then update public.entries set is_public = false where id = r.target_id;
      when 'post'          then delete from public.posts where id = r.target_id;
      when 'comment'       then delete from public.comments where id = r.target_id;
      when 'post_comment'  then delete from public.post_comments where id = r.target_id;
      when 'callout'       then delete from public.callout_threads where id = r.target_id;
      when 'callout_reply' then delete from public.callout_replies where id = r.target_id;
      when 'message'       then delete from public.live_room_messages where id = r.target_id;
      when 'person'        then update public.profiles set bio = '', avatar_url = '', goal_text = '' where id = r.target_id;
      when 'strategy'      then update public.strategies set is_public = false where id = r.target_id;
      when 'backtest'      then update public.backtest_reflections set is_public = false where id = r.target_id;
      when 'need'          then delete from public.feature_requests where id = r.target_id;
      when 'resource'      then delete from public.resources where id = r.target_id;
    end case;
  end if;
  if ban then insert into public.floor_bans (user_id, reason) values (r.about_id, r.reason) on conflict do nothing; end if;
  update public.reports set handled_at = now() where kind = r.kind and target_id = r.target_id and handled_at is null;
end;
$$;
revoke all on function public.handle_report(uuid, boolean, boolean) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 5. Who signed the Floor's rules
-- -----------------------------------------------------------------------------
create table if not exists public.floor_rules_signed (
  user_id   uuid        primary key default auth.uid() references public.profiles(id) on delete cascade,
  version   integer     not null,
  signed_at timestamptz not null default now()
);
alter table public.floor_rules_signed enable row level security;
drop policy if exists "Users can sign for themselves" on public.floor_rules_signed;
create policy "Users can sign for themselves" on public.floor_rules_signed for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- -----------------------------------------------------------------------------
-- 6. What the app reads. These run as the trader, so every rule above and in schema.sql applies to them.
-- -----------------------------------------------------------------------------
create or replace function public.floor_ms(at timestamptz) returns bigint language sql immutable set search_path = '' as $$ select floor(extract(epoch from at) * 1000)::bigint $$;

create or replace function public.floor_me()
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', p.id, 'name', p.username, 'bio', p.bio, 'photo', p.avatar_url, 'markets', p.trading_categories, 'signed', coalesce((select s.version from public.floor_rules_signed s where s.user_id = p.id), 0))
  from public.profiles p where p.id = (select auth.uid());
$$;

-- How the trades someone shared went with their plan, oldest first: 1 in the plan, 0 not. Only where they said, and only the newest.
create index if not exists entries_shared_idx on public.entries(user_id, created_at desc) where is_public;
create or replace function public.floor_marks(who uuid, most integer default 10)
returns text language sql stable set search_path = '' as $$
  select coalesce(string_agg(case when t.tags && array['unplanned', 'fomo', 'revenge', 'chased', 'boredom'] then '0' else '1' end, '' order by t.created_at), '') from (
    select e.tags, e.created_at from public.entries e
    where e.user_id = who and e.is_public and e.tags && array['planned', 'followed_rules', 'unplanned', 'fomo', 'revenge', 'chased', 'boredom']
    order by e.created_at desc limit least(most, 50)) t;
$$;

-- One trade or post, as the app shows it.
create or replace function public.floor_trade(e public.entries)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('kind', 'trade', 'id', e.id, 'at', public.floor_ms(e.created_at), 'by', e.user_id, 'name', coalesce((select username from public.profiles where id = e.user_id), ''), 'photo', (select avatar_url from public.profiles where id = e.user_id),
    'symbol', e.symbol, 'side', e.direction, 'result', round(e.pnl)::bigint, 'tags', e.tags, 'body', e.reflection, 'next', e.what_id_do_differently, 'practice', e.trade_context = 'backtest',
    'picture', e.chart_url, 'shared', e.is_public,
    'props', (select count(*) from public.reactions r where r.entry_id = e.id and r.type = 'props'),
    'mine', exists (select 1 from public.reactions r where r.entry_id = e.id and r.type = 'props' and r.user_id = (select auth.uid())),
    'replies', (select count(*) from public.comments c where c.entry_id = e.id) + (select count(*) from public.callout_threads c where c.entry_id = e.id));
$$;

create or replace function public.floor_post(p public.posts)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('kind', 'post', 'id', p.id, 'at', public.floor_ms(p.created_at), 'by', p.user_id, 'name', coalesce((select username from public.profiles where id = p.user_id), ''), 'photo', (select avatar_url from public.profiles where id = p.user_id),
    'body', coalesce(p.body, ''), 'picture', p.media_url, 'shared', true,
    'props', (select count(*) from public.post_reactions r where r.post_id = p.id and r.type = 'props'),
    'mine', exists (select 1 from public.post_reactions r where r.post_id = p.id and r.type = 'props' and r.user_id = (select auth.uid())),
    'replies', (select count(*) from public.post_comments c where c.post_id = p.id));
$$;

-- Newest first. What the trader reported is gone for them at once.
-- With a list of people, the newest of each are looked up by person, so a long history of other people's trades costs nothing.
create or replace function public.floor_feed(who uuid default null, following boolean default false, before bigint default null, most integer default 30)
returns jsonb language sql stable set search_path = '' as $$
  with people as (
    select case when who is not null then array[who] when following then array(select f.following_id from public.follows f where f.follower_id = (select auth.uid())) end as ids
  ), trades as (
    (select x.row, x.created_at from (select e as row, e.created_at from public.entries e where (select ids from people) is null and e.is_public
      and (before is null or e.created_at < to_timestamp(before / 1000.0))
      and not exists (select 1 from public.reports r where r.reporter_id = (select auth.uid()) and r.kind = 'trade' and r.target_id = e.id)
      order by e.created_at desc limit least(most, 100)) x)
    union all (select x.row, x.created_at from unnest((select ids from people)) as one(id) cross join lateral (select e as row, e.created_at from public.entries e where e.user_id = one.id and e.is_public
      and (before is null or e.created_at < to_timestamp(before / 1000.0))
      and not exists (select 1 from public.reports r where r.reporter_id = (select auth.uid()) and r.kind = 'trade' and r.target_id = e.id)
      order by e.created_at desc limit least(most, 100)) x)
    order by created_at desc limit least(most, 100)
  ), said as (
    (select x.row, x.created_at from (select e as row, e.created_at from public.posts e where (select ids from people) is null
      and (before is null or e.created_at < to_timestamp(before / 1000.0))
      and not exists (select 1 from public.reports r where r.reporter_id = (select auth.uid()) and r.kind = 'post' and r.target_id = e.id)
      order by e.created_at desc limit least(most, 100)) x)
    union all (select x.row, x.created_at from unnest((select ids from people)) as one(id) cross join lateral (select e as row, e.created_at from public.posts e where e.user_id = one.id
      and (before is null or e.created_at < to_timestamp(before / 1000.0))
      and not exists (select 1 from public.reports r where r.reporter_id = (select auth.uid()) and r.kind = 'post' and r.target_id = e.id)
      order by e.created_at desc limit least(most, 100)) x)
    order by created_at desc limit least(most, 100)
  ), both_kinds as (
    select row as trade, null::public.posts as post, created_at from trades
    union all select null::public.entries, row, created_at from said
    order by created_at desc limit least(most, 100)
  ), marks as materialized (
    -- Once for each person, however much of the page is theirs.
    select w.by, public.floor_marks(w.by) as marks from (select distinct coalesce((trade).user_id, (post).user_id) as by from both_kinds) w
  )
  select coalesce(jsonb_agg(case when (b.trade).id is not null then public.floor_trade(b.trade) else public.floor_post(b.post) end || jsonb_build_object('marks', m.marks) order by b.created_at desc), '[]')
  from both_kinds b join marks m on m.by = coalesce((b.trade).user_id, (b.post).user_id);
$$;

-- One trade or post with everything said under it.
create or replace function public.floor_item(kind text, id uuid)
returns jsonb language sql stable set search_path = '' as $$
  with item as (
    select public.floor_trade(e) || jsonb_build_object('marks', public.floor_marks(e.user_id)) as item from public.entries e where floor_item.kind = 'trade' and e.id = floor_item.id
    union all select public.floor_post(p) || jsonb_build_object('marks', public.floor_marks(p.user_id)) from public.posts p where floor_item.kind = 'post' and p.id = floor_item.id
  ), said as (
    select 'comment' as kind, c.id, c.user_id, c.body, null::text as reason, null::uuid as under, c.created_at from public.comments c where floor_item.kind = 'trade' and c.entry_id = floor_item.id
    union all select 'post_comment', c.id, c.user_id, c.body, null, null, c.created_at from public.post_comments c where floor_item.kind = 'post' and c.post_id = floor_item.id
    union all select 'callout', c.id, c.user_id, c.body, c.reason, null, c.created_at from public.callout_threads c where floor_item.kind = 'trade' and c.entry_id = floor_item.id
    union all select 'callout_reply', c.id, c.user_id, c.body, null, c.thread_id, c.created_at from public.callout_replies c join public.callout_threads t on t.id = c.thread_id where floor_item.kind = 'trade' and t.entry_id = floor_item.id
  )
  select jsonb_build_object('item', item.item, 'replies', (
    select coalesce(jsonb_agg(jsonb_build_object('kind', s.kind, 'id', s.id, 'by', s.user_id, 'name', coalesce(p.username, ''), 'photo', p.avatar_url, 'body', s.body, 'reason', s.reason, 'under', s.under, 'at', public.floor_ms(s.created_at)) order by s.created_at), '[]')
    from said s left join public.profiles p on p.id = s.user_id
    where not exists (select 1 from public.reports r where r.reporter_id = (select auth.uid()) and r.kind = s.kind and r.target_id = s.id)))
  from item;
$$;

create or replace function public.floor_who(p public.profiles)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', p.id, 'name', p.username, 'bio', p.bio, 'photo', p.avatar_url, 'markets', p.trading_categories,
    'following', exists (select 1 from public.follows f where f.follower_id = (select auth.uid()) and f.following_id = p.id),
    'followsMe', exists (select 1 from public.follows f where f.follower_id = p.id and f.following_id = (select auth.uid())),
    'blocked', exists (select 1 from public.blocks b where b.blocker_id = (select auth.uid()) and b.blocked_id = p.id));
$$;

-- A trader: how many follow them, and how often the trades they shared were in their plan.
create or replace function public.floor_person(who uuid)
returns jsonb language sql stable set search_path = '' as $$
  select public.floor_who(p) || jsonb_build_object(
    'followers', (select count(*) from public.follows f where f.following_id = p.id),
    'follows', (select count(*) from public.follows f where f.follower_id = p.id),
    'marks', public.floor_marks(p.id, 24),
    'planned', (select count(*) from public.entries e where e.user_id = p.id and e.is_public and e.tags && array['planned', 'followed_rules'] and not e.tags && array['unplanned', 'fomo', 'revenge', 'chased', 'boredom']),
    'judged', (select count(*) from public.entries e where e.user_id = p.id and e.is_public and e.tags && array['planned', 'followed_rules', 'unplanned', 'fomo', 'revenge', 'chased', 'boredom']))
  from public.profiles p where p.id = who and (not private.is_hidden(p.id) or exists (select 1 from public.blocks b where b.blocker_id = (select auth.uid()) and b.blocked_id = p.id));
$$;

-- Names that match. With nothing typed: the people the trader knows first, then the newest.
create or replace function public.floor_people(search text default '', relation text default 'all')
returns jsonb language sql stable set search_path = '' as $$
  with following as materialized (select f.following_id as id from public.follows f where f.follower_id = (select auth.uid())),
  followers as materialized (select f.follower_id as id from public.follows f where f.following_id = (select auth.uid())),
  kept as (
    select p, p.id in (select id from following) as mine, p.id in (select id from followers) as theirs, p.created_at from public.profiles p
    where p.id <> (select auth.uid()) and position(lower(search) in lower(p.username)) > 0
      and case when relation = 'blocked' then p.id in (select b.blocked_id from public.blocks b where b.blocker_id = (select auth.uid())) else not private.is_hidden(p.id) end
      and (relation <> 'mutual' or p.id in (select id from following) and p.id in (select id from followers))
    order by mine desc, theirs desc, created_at desc limit 60
  )
  select coalesce(jsonb_agg(public.floor_who(p) order by mine desc, theirs desc, created_at desc), '[]') from kept;
$$;

-- Everyone in a chat. A member can otherwise only read their own membership, so this checks that they are in it.
create or replace function public.chat_people(room uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  with ids as (
    select r.host_id as id from public.live_rooms r where r.id = room
    union select r.dm_peer_id from public.live_rooms r where r.id = room and r.dm_peer_id is not null
    union select m.user_id from public.live_room_members m where m.room_id = room
  )
  select case when (select auth.uid()) in (select id from ids) and exists (select 1 from public.live_rooms r where r.id = room and r.room_type in ('dm', 'group'))
    then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.username, 'photo', p.avatar_url) order by p.username), '[]') from public.profiles p where p.id in (select id from ids) and p.id <> (select auth.uid()))
    else '[]' end;
$$;

create or replace function public.floor_message(m public.live_room_messages)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('id', m.id, 'by', m.user_id, 'name', coalesce((select username from public.profiles where id = m.user_id), ''), 'body', m.body, 'at', public.floor_ms(m.created_at));
$$;

create or replace function public.floor_chats()
returns jsonb language sql stable set search_path = '' as $$
  with rooms as (
    select r.* from public.live_rooms r
    where r.room_type in ('dm', 'group') and (r.host_id = (select auth.uid()) or r.dm_peer_id = (select auth.uid()) or exists (select 1 from public.live_room_members m where m.room_id = r.id and m.user_id = (select auth.uid())))
      and not (r.room_type = 'dm' and (private.is_hidden(r.host_id) or private.is_hidden(r.dm_peer_id)))
  )
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'group', r.room_type = 'group', 'title', case when r.room_type = 'group' then r.title else '' end, 'mine', r.host_id = (select auth.uid()), 'people', public.chat_people(r.id), 'at', public.floor_ms(r.updated_at),
    'last', (select public.floor_message(m) from public.live_room_messages m where m.room_id = r.id order by m.created_at desc limit 1)) order by r.updated_at desc), '[]')
  from rooms r;
$$;

-- The newest messages in order, or everything since a moment. That moment's own messages come again, so none is missed.
create or replace function public.floor_messages(room uuid, since bigint default null)
returns jsonb language sql stable set search_path = '' as $$
  with m as (
    select x.* from public.live_room_messages x where x.room_id = room and (since is null or x.created_at >= to_timestamp(since / 1000.0))
      and not exists (select 1 from public.reports r where r.reporter_id = (select auth.uid()) and r.kind = 'message' and r.target_id = x.id)
    order by x.created_at desc limit 200
  )
  select coalesce(jsonb_agg(public.floor_message(m::public.live_room_messages) order by m.created_at), '[]') from m;
$$;

create or replace function public.floor_say(room uuid, body text)
returns jsonb language plpgsql set search_path = '' as $$
declare m public.live_room_messages;
begin
  insert into public.live_room_messages (room_id, user_id, body) values (room, auth.uid(), left(btrim(floor_say.body), 2000)) returning * into m;
  update public.live_rooms set updated_at = now() where id = room;
  return public.floor_message(m);
end;
$$;

-- One direct chat for each two people, whoever opened it.
create or replace function public.open_chat(peer uuid)
returns uuid language plpgsql set search_path = '' as $$
declare
  name text := 'DM:' || least(auth.uid()::text collate "C", peer::text collate "C") || ':' || greatest(auth.uid()::text collate "C", peer::text collate "C");
  found uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended(name, 1));
  for attempt in 1..2 loop
    select r.id into found from public.live_rooms r
      where r.room_type = 'dm' and ((r.host_id = (select auth.uid()) and r.dm_peer_id = peer) or (r.host_id = peer and r.dm_peer_id = (select auth.uid()))) order by r.created_at limit 1;
    if found is not null then return found; end if;
    begin
      insert into public.live_rooms (title, room_type, is_public, host_id, dm_peer_id, agenda) values (name, 'dm', false, auth.uid(), peer, 'Direct message') returning id into found;
      return found;
    exception when unique_violation then
      -- The other person opened it on the website at the same moment.
    end;
  end loop;
  raise exception 'That chat couldn''t be opened.';
end;
$$;

-- Only people who follow each other can be put in a group.
create or replace function public.open_group(title text, people uuid[])
returns uuid language plpgsql set search_path = '' as $$
declare made uuid;
begin
  if exists (select 1 from unnest(people) p(id) where p.id <> (select auth.uid()) and not (
      exists (select 1 from public.follows f where f.follower_id = (select auth.uid()) and f.following_id = p.id) and exists (select 1 from public.follows f where f.follower_id = p.id and f.following_id = (select auth.uid())))) then
    raise exception 'You can only add people who follow you back.' using errcode = '42501';
  end if;
  insert into public.live_rooms (title, room_type, is_public, host_id, agenda) values (left(btrim(open_group.title), 60), 'group', false, auth.uid(), 'Group') returning id into made;
  insert into public.live_room_members (room_id, user_id) select made, x from (select (select auth.uid()) as x union select unnest(people)) s;
  return made;
end;
$$;

do $$
declare f text;
begin
  foreach f in array array['floor_me()', 'floor_marks(uuid, integer)', 'floor_trade(public.entries)', 'floor_post(public.posts)', 'floor_feed(uuid, boolean, bigint, integer)', 'floor_item(text, uuid)', 'floor_who(public.profiles)',
    'floor_person(uuid)', 'floor_people(text, text)', 'chat_people(uuid)', 'floor_message(public.live_room_messages)', 'floor_chats()', 'floor_messages(uuid, bigint)', 'floor_say(uuid, text)', 'open_chat(uuid)', 'open_group(text, uuid[])'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
-- Only the rules above ask this.
revoke execute on function public.has_floor_word(text) from public, anon, authenticated;

notify pgrst, 'reload schema';
