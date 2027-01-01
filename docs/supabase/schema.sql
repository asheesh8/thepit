-- =============================================================================
-- THE PIT — complete database schema
-- =============================================================================
-- Run this once on a fresh Supabase project (or after a full wipe).
-- Every statement is idempotent — safe to re-run if something fails mid-way.
--
-- ORDER MATTERS. Do not rearrange blocks.
--
-- The storage buckets (avatars, charts) are created here too.
-- =============================================================================


-- =============================================================================
-- SECTION 1 · PROFILES
-- =============================================================================
-- One row per auth user. Created manually in Auth.jsx after signup.
-- Mirrors auth.users(id) so we can do FK joins from any table.

create table if not exists public.profiles (
  id                 uuid        primary key references auth.users(id) on delete cascade,
  username           text        not null unique,
  email              text        not null default '', -- always empty; see clear_profile_email
  bio                text        not null default '',
  avatar_url         text        not null default '',
  trading_categories text[]      not null default '{}',
  goal_text          text        not null default '',
  created_at         timestamptz not null default now()
);

create index if not exists profiles_username_idx on public.profiles(username);

-- Auto-create a profile row when a new auth user signs up.
-- The app also inserts manually on signup, so this is a safety net.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, username)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- The account email lives in auth.users only.
create or replace function public.clear_profile_email()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.email := '';
  return new;
end;
$$;

drop trigger if exists clear_profile_email on public.profiles;
create trigger clear_profile_email
  before insert or update on public.profiles
  for each row execute function public.clear_profile_email();

alter table public.profiles enable row level security;

drop policy if exists "Profiles are publicly readable"  on public.profiles;
create policy "Profiles are publicly readable"
  on public.profiles for select using (true);

drop policy if exists "Users can insert own profile"    on public.profiles;
create policy "Users can insert own profile"
  on public.profiles for insert with check (auth.uid() = id);

drop policy if exists "Users can update own profile"    on public.profiles;
create policy "Users can update own profile"
  on public.profiles for update using (auth.uid() = id);


-- =============================================================================
-- SECTION 2 · FOLLOWS
-- =============================================================================

create table if not exists public.follows (
  follower_id  uuid        not null references public.profiles(id) on delete cascade,
  following_id uuid        not null references public.profiles(id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (follower_id, following_id)
);

create index if not exists follows_follower_id_idx  on public.follows(follower_id);
create index if not exists follows_following_id_idx on public.follows(following_id);

alter table public.follows enable row level security;

drop policy if exists "Follows are publicly readable" on public.follows;
create policy "Follows are publicly readable"
  on public.follows for select using (true);

drop policy if exists "Users can follow others" on public.follows;
create policy "Users can follow others"
  on public.follows for insert with check (auth.uid() = follower_id);

drop policy if exists "Users can unfollow" on public.follows;
create policy "Users can unfollow"
  on public.follows for delete using (auth.uid() = follower_id);


-- =============================================================================
-- SECTION 3 · STRATEGIES
-- =============================================================================

create table if not exists public.strategies (
  id                 uuid        primary key default gen_random_uuid(),
  user_id            uuid        not null references public.profiles(id) on delete cascade,
  name               text        not null,
  market             text        not null default '',
  timeframes         text        not null default '',
  setup_conditions   text        not null default '',
  entry_rules        text        not null default '',
  stop_rules         text        not null default '',
  take_profit_rules  text        not null default '',
  invalidation_rules text        not null default '',
  risk_rules         text        not null default '',
  mistakes_to_avoid  text        not null default '',
  example_notes      text        not null default '',
  mantra             text        not null default '',
  is_public          boolean     not null default false,
  source_strategy_id uuid        references public.strategies(id) on delete set null,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

create index if not exists strategies_user_id_idx  on public.strategies(user_id);
create index if not exists strategies_is_public_idx on public.strategies(is_public);

alter table public.strategies enable row level security;

drop policy if exists "Users can read own or public strategies" on public.strategies;
create policy "Users can read own or public strategies"
  on public.strategies for select
  using (auth.uid() = user_id or is_public = true);

drop policy if exists "Users can write own strategies" on public.strategies;
create policy "Users can write own strategies"
  on public.strategies for all
  using  (auth.uid() = user_id)
  with check (auth.uid() = user_id);


-- =============================================================================
-- SECTION 4 · ENTRIES (trade journal)
-- =============================================================================

create table if not exists public.entries (
  id                    uuid        primary key default gen_random_uuid(),
  user_id               uuid        not null references public.profiles(id) on delete cascade,
  symbol                text        not null,
  direction             text        not null default 'long'
                                    check (direction in ('long', 'short', 'flat')),
  entry_price           numeric,
  exit_price            numeric,
  pnl                   numeric,
  risk_amount           numeric,
  tags                  text[]      not null default '{}',
  mindset_rating        integer     check (mindset_rating between 1 and 10),
  reflection            text        not null default '',
  what_id_do_differently text       not null default '',
  is_public             boolean     not null default false,
  trade_context         text        not null default 'personal_sim'
                                    check (trade_context in ('combine', 'funded', 'backtest', 'personal_sim')),
  strategy_id           uuid        references public.strategies(id) on delete set null,
  chart_url             text        not null default '',
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);

create index if not exists entries_user_id_idx       on public.entries(user_id);
create index if not exists entries_is_public_idx     on public.entries(is_public);
create index if not exists entries_strategy_id_idx   on public.entries(strategy_id);
create index if not exists entries_trade_context_idx on public.entries(trade_context);
create index if not exists entries_created_at_idx    on public.entries(created_at desc);

alter table public.entries enable row level security;

drop policy if exists "Users can read own entries"    on public.entries;
create policy "Users can read own entries"
  on public.entries for select using (auth.uid() = user_id);

drop policy if exists "Public entries are readable"   on public.entries;
create policy "Public entries are readable"
  on public.entries for select using (is_public = true);

drop policy if exists "Users can write own entries"   on public.entries;
create policy "Users can write own entries"
  on public.entries for all
  using  (auth.uid() = user_id)
  with check (auth.uid() = user_id);


-- =============================================================================
-- SECTION 5 · REACTIONS (on entries)
-- =============================================================================

create table if not exists public.reactions (
  entry_id   uuid not null references public.entries(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  type       text not null check (type in ('props', 'callout')),
  created_at timestamptz not null default now(),
  primary key (entry_id, user_id)
);

create index if not exists reactions_entry_id_idx on public.reactions(entry_id);

alter table public.reactions enable row level security;


-- =============================================================================
-- SECTION 5A · COMMENTS (on entries)
-- =============================================================================

create table if not exists public.comments (
  id         uuid        primary key default gen_random_uuid(),
  entry_id   uuid        not null references public.entries(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  body       text        not null,
  created_at timestamptz not null default now()
);

create index if not exists comments_entry_id_idx on public.comments(entry_id);
create index if not exists comments_user_id_idx  on public.comments(user_id);

alter table public.comments enable row level security;


-- =============================================================================
-- SECTION 6 · POSTS (free-text floor posts)
-- =============================================================================

create table if not exists public.posts (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  body       text,
  media_url  text        not null default '',
  created_at timestamptz not null default now()
);

create index if not exists posts_user_id_idx    on public.posts(user_id);
create index if not exists posts_created_at_idx on public.posts(created_at desc);

alter table public.posts enable row level security;

drop policy if exists "Posts are publicly readable" on public.posts;
create policy "Posts are publicly readable"
  on public.posts for select using (true);

drop policy if exists "Users can create own posts" on public.posts;
create policy "Users can create own posts"
  on public.posts for insert with check (auth.uid() = user_id);

drop policy if exists "Users can delete own posts" on public.posts;
create policy "Users can delete own posts"
  on public.posts for delete using (auth.uid() = user_id);


-- =============================================================================
-- SECTION 7 · POST REACTIONS
-- =============================================================================

create table if not exists public.post_reactions (
  post_id    uuid not null references public.posts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  type       text not null check (type in ('props', 'callout')),
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create index if not exists post_reactions_post_id_idx on public.post_reactions(post_id);

alter table public.post_reactions enable row level security;

drop policy if exists "Post reactions are publicly readable" on public.post_reactions;
create policy "Post reactions are publicly readable"
  on public.post_reactions for select using (true);

drop policy if exists "Users can react to posts" on public.post_reactions;
create policy "Users can react to posts"
  on public.post_reactions for insert with check (auth.uid() = user_id);

drop policy if exists "Users can change own post reaction" on public.post_reactions;
create policy "Users can change own post reaction"
  on public.post_reactions for update using (auth.uid() = user_id);

drop policy if exists "Users can remove own post reaction" on public.post_reactions;
create policy "Users can remove own post reaction"
  on public.post_reactions for delete using (auth.uid() = user_id);


-- =============================================================================
-- SECTION 7A · POST COMMENTS
-- =============================================================================

create table if not exists public.post_comments (
  id         uuid        primary key default gen_random_uuid(),
  post_id    uuid        not null references public.posts(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  body       text        not null,
  created_at timestamptz not null default now()
);

create index if not exists post_comments_post_id_idx on public.post_comments(post_id);
create index if not exists post_comments_user_id_idx on public.post_comments(user_id);

alter table public.post_comments enable row level security;

drop policy if exists "Post comments are publicly readable" on public.post_comments;
create policy "Post comments are publicly readable"
  on public.post_comments for select using (true);

drop policy if exists "Users can comment on posts" on public.post_comments;
create policy "Users can comment on posts"
  on public.post_comments for insert with check (auth.uid() = user_id);

drop policy if exists "Users can delete own post comments" on public.post_comments;
create policy "Users can delete own post comments"
  on public.post_comments for delete using (auth.uid() = user_id);


-- =============================================================================
-- SECTION 8 · BACKTEST REFLECTIONS
-- =============================================================================

create table if not exists public.backtest_reflections (
  id                    uuid        primary key default gen_random_uuid(),
  user_id               uuid        not null references public.profiles(id) on delete cascade,
  strategy_id           uuid        not null references public.strategies(id) on delete cascade,
  title                 text        not null,
  body                  text        not null,
  sample_size           integer,
  lesson                text        not null default '',
  next_follow_through   text        not null default '',
  completed_follow_through boolean  not null default false,
  is_public             boolean     not null default false,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);

create index if not exists backtest_reflections_user_id_idx     on public.backtest_reflections(user_id);
create index if not exists backtest_reflections_strategy_id_idx on public.backtest_reflections(strategy_id);
create index if not exists backtest_reflections_is_public_idx   on public.backtest_reflections(is_public);

alter table public.backtest_reflections enable row level security;

drop policy if exists "Users can read own backtest reflections"    on public.backtest_reflections;
create policy "Users can read own backtest reflections"
  on public.backtest_reflections for select using (auth.uid() = user_id);

drop policy if exists "Public backtest reflections are readable"   on public.backtest_reflections;
create policy "Public backtest reflections are readable"
  on public.backtest_reflections for select using (is_public = true);

drop policy if exists "Users can write own backtest reflections"   on public.backtest_reflections;
create policy "Users can write own backtest reflections"
  on public.backtest_reflections for all
  using  (auth.uid() = user_id)
  with check (auth.uid() = user_id);


-- =============================================================================
-- SECTION 9 · USER BADGES
-- =============================================================================

create table if not exists public.user_badges (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  badge_key  text        not null,
  earned_at  timestamptz not null default now(),
  unique (user_id, badge_key)
);

create index if not exists user_badges_user_id_idx on public.user_badges(user_id);

alter table public.user_badges enable row level security;

drop policy if exists "Users can read own badges" on public.user_badges;
create policy "Users can read own badges"
  on public.user_badges for select using (auth.uid() = user_id);

drop policy if exists "Users can earn own badges" on public.user_badges;
create policy "Users can earn own badges"
  on public.user_badges for insert with check (auth.uid() = user_id);


-- =============================================================================
-- SECTION 10 · CALLOUT THREADS + REPLIES
-- =============================================================================

create table if not exists public.callout_threads (
  id          uuid        primary key default gen_random_uuid(),
  entry_id    uuid        not null references public.entries(id) on delete cascade,
  user_id     uuid        not null references public.profiles(id) on delete cascade,
  reason      text        not null default 'other',
  body        text        not null,
  is_resolved boolean     not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table if not exists public.callout_replies (
  id         uuid        primary key default gen_random_uuid(),
  thread_id  uuid        not null references public.callout_threads(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  body       text        not null,
  created_at timestamptz not null default now()
);

create index if not exists callout_threads_entry_id_idx on public.callout_threads(entry_id);
create index if not exists callout_threads_user_id_idx  on public.callout_threads(user_id);
create index if not exists callout_replies_thread_id_idx on public.callout_replies(thread_id);

alter table public.callout_threads enable row level security;
alter table public.callout_replies  enable row level security;


-- =============================================================================
-- SECTION 11 · DAILY CHECK-INS
-- =============================================================================

create table if not exists public.daily_checkins (
  id              uuid        primary key default gen_random_uuid(),
  user_id         uuid        not null references public.profiles(id) on delete cascade,
  checkin_date    date        not null,
  sleep_quality   text        not null default 'okay'
                              check (sleep_quality in ('bad', 'okay', 'good', 'locked in')),
  mood            text,
  made_bed        boolean     not null default false,
  drank_water     boolean     not null default false,
  impaired_focus  boolean     not null default false,
  honesty_note    text,
  created_at      timestamptz not null default now(),
  unique (user_id, checkin_date)
);

create index if not exists daily_checkins_user_date_idx
  on public.daily_checkins(user_id, checkin_date desc);

alter table public.daily_checkins enable row level security;

drop policy if exists "Users can read own check-ins"   on public.daily_checkins;
create policy "Users can read own check-ins"
  on public.daily_checkins for select to authenticated using (auth.uid() = user_id);

drop policy if exists "Users can insert own check-ins" on public.daily_checkins;
create policy "Users can insert own check-ins"
  on public.daily_checkins for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists "Users can update own check-ins" on public.daily_checkins;
create policy "Users can update own check-ins"
  on public.daily_checkins for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "Users can delete own check-ins" on public.daily_checkins;
create policy "Users can delete own check-ins"
  on public.daily_checkins for delete to authenticated using (auth.uid() = user_id);


-- =============================================================================
-- SECTION 12 · PINNED RULES
-- =============================================================================

create table if not exists public.pinned_rules (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  body       text        not null check (length(trim(body)) > 0),
  context    text        not null default 'global'
             check (context in ('global', 'feed', 'journal', 'log_trade', 'backtesting', 'review')),
  is_pinned  boolean     not null default true,
  sort_order integer     not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists pinned_rules_user_context_idx
  on public.pinned_rules(user_id, context, is_pinned, sort_order);

alter table public.pinned_rules enable row level security;

drop policy if exists "Users can read own pinned rules"   on public.pinned_rules;
create policy "Users can read own pinned rules"
  on public.pinned_rules for select to authenticated using (auth.uid() = user_id);

drop policy if exists "Users can insert own pinned rules" on public.pinned_rules;
create policy "Users can insert own pinned rules"
  on public.pinned_rules for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists "Users can update own pinned rules" on public.pinned_rules;
create policy "Users can update own pinned rules"
  on public.pinned_rules for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "Users can delete own pinned rules" on public.pinned_rules;
create policy "Users can delete own pinned rules"
  on public.pinned_rules for delete to authenticated using (auth.uid() = user_id);


-- =============================================================================
-- SECTION 13 · PROFILE RESOURCES
-- =============================================================================

create table if not exists public.resources (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  title      text        not null,
  url        text        not null,
  category   text        not null default 'other'
                         check (category in ('mentorship', 'psychology', 'strategy', 'tools', 'other')),
  sort_order integer     not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists resources_user_id_idx on public.resources(user_id);
create index if not exists resources_sort_idx    on public.resources(user_id, sort_order);

alter table public.resources enable row level security;

drop policy if exists "Resources are publicly readable" on public.resources;
create policy "Resources are publicly readable"
  on public.resources for select using (true);

drop policy if exists "Users can add own resources" on public.resources;
create policy "Users can add own resources"
  on public.resources for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists "Users can delete own resources" on public.resources;
create policy "Users can delete own resources"
  on public.resources for delete to authenticated using (auth.uid() = user_id);


-- =============================================================================
-- SECTION 14 · LIVE ROOMS (DMs, group chats, open rooms)
-- =============================================================================
-- room_type values:
--   dm         → private 1-on-1 thread (requires mutual follows)
--   group      → multi-user chat thread (members tracked in live_room_members)
--   open_floor → public room anyone can join
--   strategy   → room linked to a specific strategy

create table if not exists public.live_rooms (
  id                  uuid        primary key default gen_random_uuid(),
  host_id             uuid        not null references public.profiles(id) on delete cascade,
  title               text        not null,
  room_type           text        not null default 'open_floor'
                                  check (room_type in ('dm', 'group', 'open_floor', 'strategy')),
  is_public           boolean     not null default true,
  room_password       text        not null default '',
  dm_peer_id          uuid        references public.profiles(id) on delete cascade,
  status              text        not null default 'live'
                                  check (status in ('live', 'complete')),
  linked_entry_id     uuid        references public.entries(id) on delete set null,
  linked_strategy_id  uuid        references public.strategies(id) on delete set null,
  agenda              text        not null default '',
  notes               text        not null default '',
  music_url           text        not null default '',
  music_title         text        not null default '',
  music_queue         jsonb       not null default '[]'::jsonb,
  music_current_index integer     not null default 0,
  music_is_playing    boolean     not null default false,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

create index if not exists live_rooms_status_idx      on public.live_rooms(status);
create index if not exists live_rooms_is_public_idx   on public.live_rooms(is_public);
create index if not exists live_rooms_host_id_idx     on public.live_rooms(host_id);
create index if not exists live_rooms_dm_peer_id_idx  on public.live_rooms(dm_peer_id);
create index if not exists live_rooms_room_type_idx   on public.live_rooms(room_type);

alter table public.live_rooms enable row level security;


-- =============================================================================
-- SECTION 14 · LIVE ROOM MEMBERS (group chat membership)
-- =============================================================================
-- Created before live_rooms RLS policies because those policies reference this table.

create table if not exists public.live_room_members (
  room_id    uuid        not null references public.live_rooms(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  joined_at  timestamptz not null default now(),
  primary key (room_id, user_id)
);

create index if not exists live_room_members_user_id_idx on public.live_room_members(user_id);

alter table public.live_room_members enable row level security;


-- =============================================================================
-- SECTION 15 · LIVE ROOM MESSAGES
-- =============================================================================

create table if not exists public.live_room_messages (
  id         uuid        primary key default gen_random_uuid(),
  room_id    uuid        not null references public.live_rooms(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  body       text        not null,
  created_at timestamptz not null default now()
);

create index if not exists live_room_messages_room_id_idx on public.live_room_messages(room_id);
create index if not exists live_room_messages_created_idx on public.live_room_messages(created_at);

alter table public.live_room_messages enable row level security;


-- =============================================================================
-- SECTION 16 · LIVE ROOM ACTION ITEMS
-- =============================================================================

create table if not exists public.live_room_action_items (
  id         uuid        primary key default gen_random_uuid(),
  room_id    uuid        not null references public.live_rooms(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  body       text        not null,
  is_done    boolean     not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists live_room_action_items_room_id_idx on public.live_room_action_items(room_id);

alter table public.live_room_action_items enable row level security;


-- =============================================================================
-- SECTION 17 · LIVE ROOM PRESENCE (WebRTC signaling / open rooms)
-- =============================================================================

create table if not exists public.live_room_presence (
  room_id    uuid        not null references public.live_rooms(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  joined_at  timestamptz not null default now(),
  last_seen  timestamptz not null default now(),
  primary key (room_id, user_id)
);

create index if not exists live_room_presence_room_id_idx  on public.live_room_presence(room_id);
create index if not exists live_room_presence_last_seen_idx on public.live_room_presence(last_seen);

alter table public.live_room_presence enable row level security;


-- =============================================================================
-- SECTION 17A · ROOM ACCESS
-- =============================================================================
-- Room access: groups and DMs are for their host and members only.
-- Safe to re-run. Replaces every existing policy on the live room tables,
-- including ones left from earlier versions of these files.


-- One place that decides who can read and write inside a room.
create or replace function public.can_enter_live_room(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.live_rooms r
    where r.id = p_room_id
      and (
        (r.room_type not in ('dm', 'group') and r.is_public)
        or auth.uid() = r.host_id
        or auth.uid() = r.dm_peer_id
        or exists (
          select 1 from public.live_room_members m
          where m.room_id = r.id and m.user_id = auth.uid()
        )
      )
  );
$$;

create or replace function public.follow_each_other(p_one uuid, p_other uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.follows f where f.follower_id = p_one and f.following_id = p_other)
     and exists (select 1 from public.follows f where f.follower_id = p_other and f.following_id = p_one);
$$;

-- Who can add to a room. After an unfollow, a DM can still be read but not added to.
create or replace function public.can_post_in_live_room(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.can_enter_live_room(p_room_id) and exists (
    select 1 from public.live_rooms r
    where r.id = p_room_id
      and (r.room_type <> 'dm' or public.follow_each_other(r.host_id, r.dm_peer_id))
  );
$$;

-- A function, so that members and rooms do not check each other in a loop.
create or replace function public.is_live_room_host(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.live_rooms r
    where r.id = p_room_id and r.host_id = auth.uid()
  );
$$;

do $$
declare p record;
begin
  for p in
    select tablename, policyname from pg_policies
    where schemaname = 'public' and tablename in (
      'live_rooms', 'live_room_members', 'live_room_messages',
      'live_room_action_items', 'live_room_presence'
    )
  loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
end $$;

-- Members
create policy "Members can read own memberships, hosts the whole list"
  on public.live_room_members for select
  using (auth.uid() = user_id or public.is_live_room_host(room_id));

create policy "Hosts can add members"
  on public.live_room_members for insert
  with check (
    exists (
      select 1 from public.live_rooms r
      where r.id = room_id and r.host_id = auth.uid()
    )
    and (
      user_id = auth.uid()
      -- same rule as the website: you add people who follow you back
      or public.follow_each_other(auth.uid(), user_id)
    )
  );

create policy "Members can leave, hosts can remove"
  on public.live_room_members for delete
  using (auth.uid() = user_id or public.is_live_room_host(room_id));

-- Rooms
create policy "Users can read visible rooms"
  on public.live_rooms for select
  using (
    (room_type not in ('dm', 'group') and is_public)
    or auth.uid() = host_id
    or auth.uid() = dm_peer_id
    or exists (
      select 1 from public.live_room_members m
      where m.room_id = live_rooms.id and m.user_id = auth.uid()
    )
  );

create policy "Users can create own rooms"
  on public.live_rooms for insert
  with check (
    auth.uid() = host_id
    and (
      (room_type <> 'dm' and dm_peer_id is null)
      or (
        room_type = 'dm'
        and dm_peer_id is not null
        and public.follow_each_other(auth.uid(), dm_peer_id)
      )
    )
  );

create policy "Room participants can update rooms"
  on public.live_rooms for update
  using (
    (room_type <> 'dm' or public.follow_each_other(host_id, dm_peer_id))
    and (
      auth.uid() = host_id
      or auth.uid() = dm_peer_id
      or exists (
        select 1 from public.live_room_members m
        where m.room_id = live_rooms.id and m.user_id = auth.uid()
      )
    )
  );

-- Two people share one DM, even if both open it at the same moment.
-- A trigger rather than a unique index, so older duplicates can stay as they are.
create or replace function public.keep_one_dm_per_pair()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is not null and auth.uid() <> new.host_id then
    return new; -- the insert policy refuses it
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    'dm:' || least(new.host_id, new.dm_peer_id) || ':' || greatest(new.host_id, new.dm_peer_id), 0));
  if exists (
    select 1 from public.live_rooms r
    where r.room_type = 'dm'
      and ((r.host_id = new.host_id and r.dm_peer_id = new.dm_peer_id)
        or (r.host_id = new.dm_peer_id and r.dm_peer_id = new.host_id))
  ) then
    raise exception 'You already have a chat with this person.' using errcode = '23505';
  end if;
  return new;
end;
$$;

drop trigger if exists keep_one_dm_per_pair on public.live_rooms;
create trigger keep_one_dm_per_pair
  before insert on public.live_rooms
  for each row when (new.room_type = 'dm' and new.dm_peer_id is not null)
  execute function public.keep_one_dm_per_pair();

-- Participants share notes and music. Visibility and password are up to the host.
-- What kind of room it is, and whose, is settled when it is created.
create or replace function public.guard_live_room_settings()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return new;
  end if;
  if (new.host_id, new.room_type, new.dm_peer_id)
    is distinct from (old.host_id, old.room_type, old.dm_peer_id) then
    raise exception 'A room keeps its type and its people.' using errcode = '42501';
  end if;
  if auth.uid() <> old.host_id and (new.is_public, new.room_password)
    is distinct from (old.is_public, old.room_password) then
    raise exception 'Only the host can change room settings.' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists guard_live_room_settings on public.live_rooms;
create trigger guard_live_room_settings
  before update on public.live_rooms
  for each row execute function public.guard_live_room_settings();

-- Messages
create policy "Room participants can read messages"
  on public.live_room_messages for select
  using (public.can_enter_live_room(room_id));

create policy "Room participants can send messages"
  on public.live_room_messages for insert
  with check (auth.uid() = user_id and public.can_post_in_live_room(room_id));

-- Action items
create policy "Room participants can read action items"
  on public.live_room_action_items for select
  using (public.can_enter_live_room(room_id));

create policy "Room participants can add action items"
  on public.live_room_action_items for insert
  with check (auth.uid() = user_id and public.can_post_in_live_room(room_id));

create policy "Users can update own action items"
  on public.live_room_action_items for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id and public.can_post_in_live_room(room_id));

-- Presence
create policy "Room participants can read presence"
  on public.live_room_presence for select
  using (public.can_enter_live_room(room_id));

create policy "Users can join rooms"
  on public.live_room_presence for insert
  with check (auth.uid() = user_id and public.can_enter_live_room(room_id));

create policy "Users can update own presence"
  on public.live_room_presence for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id and public.can_enter_live_room(room_id));

create policy "Users can leave rooms"
  on public.live_room_presence for delete using (auth.uid() = user_id);


-- =============================================================================
-- SECTION 17B · COMMENT, CALLOUT AND REACTION ACCESS
-- =============================================================================
-- Comments, callouts and reactions follow the trade they are on:
-- whoever can open the trade can read and add them. Authors always see their own.
-- Safe to re-run. Replaces every existing policy on these four tables.


do $$
declare p record;
begin
  for p in
    select tablename, policyname from pg_policies
    where schemaname = 'public'
      and tablename in ('comments', 'reactions', 'callout_threads', 'callout_replies')
  loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
end $$;

-- The lookups below run as the caller, so the rules on entries apply to them.

create policy "Comments follow the trade"
  on public.comments for select
  using (auth.uid() = user_id or exists (select 1 from public.entries e where e.id = entry_id));
create policy "Users can comment on entries"
  on public.comments for insert
  with check (auth.uid() = user_id and exists (select 1 from public.entries e where e.id = entry_id));
create policy "Authors and trade owners can delete comments"
  on public.comments for delete
  using (
    auth.uid() = user_id
    or exists (select 1 from public.entries e where e.id = entry_id and e.user_id = auth.uid())
  );

create policy "Reactions follow the trade"
  on public.reactions for select
  using (auth.uid() = user_id or exists (select 1 from public.entries e where e.id = entry_id));
create policy "Users can react"
  on public.reactions for insert
  with check (auth.uid() = user_id and exists (select 1 from public.entries e where e.id = entry_id));
create policy "Users can change own reaction"
  on public.reactions for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id and exists (select 1 from public.entries e where e.id = entry_id));
create policy "Users can remove own reaction"
  on public.reactions for delete using (auth.uid() = user_id);

create policy "Callout threads follow the trade"
  on public.callout_threads for select
  using (auth.uid() = user_id or exists (select 1 from public.entries e where e.id = entry_id));
create policy "Users can create callout threads"
  on public.callout_threads for insert
  with check (auth.uid() = user_id and exists (select 1 from public.entries e where e.id = entry_id));
create policy "Authors and trade owners can update callout threads"
  on public.callout_threads for update
  using (
    auth.uid() = user_id
    or exists (select 1 from public.entries e where e.id = entry_id and e.user_id = auth.uid())
  );

-- The trade owner can resolve a callout, not rewrite it.
create or replace function public.guard_callout_thread()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is not null and (
    (new.id, new.entry_id, new.user_id, new.created_at)
      is distinct from (old.id, old.entry_id, old.user_id, old.created_at)
    or (auth.uid() <> old.user_id
      and (new.reason, new.body) is distinct from (old.reason, old.body))
  ) then
    raise exception 'Only the author can edit a callout.' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists guard_callout_thread on public.callout_threads;
create trigger guard_callout_thread
  before update on public.callout_threads
  for each row execute function public.guard_callout_thread();

create policy "Callout replies follow the trade"
  on public.callout_replies for select
  using (auth.uid() = user_id or exists (select 1 from public.callout_threads t where t.id = thread_id));
create policy "Users can create callout replies"
  on public.callout_replies for insert
  with check (auth.uid() = user_id and exists (select 1 from public.callout_threads t where t.id = thread_id));


-- =============================================================================
-- SECTION 18 · PROP FIRM ACCOUNTS (Vault)
-- =============================================================================

create table if not exists public.prop_accounts (
  id               uuid        primary key default gen_random_uuid(),
  user_id          uuid        not null references public.profiles(id) on delete cascade,
  firm_name        text        not null,
  account_type     text        not null default '',
  account_size     numeric     not null default 0,
  entry_fee        numeric     not null default 0,
  profit_target    numeric     not null default 0,
  max_drawdown     numeric     not null default 0,
  daily_drawdown   numeric     not null default 0,
  current_balance  numeric     not null default 0,
  status           text        not null default 'active'
                               check (status in ('active', 'passed', 'failed', 'payout_pending', 'withdrawn')),
  notes            text        not null default '',
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create index if not exists prop_accounts_user_id_idx on public.prop_accounts(user_id);

alter table public.prop_accounts enable row level security;

drop policy if exists "Users can manage own prop accounts" on public.prop_accounts;
create policy "Users can manage own prop accounts"
  on public.prop_accounts for all
  using  (auth.uid() = user_id)
  with check (auth.uid() = user_id);


-- =============================================================================
-- SECTION 19 · PAYOUTS (Vault)
-- =============================================================================

create table if not exists public.payouts (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  type       text        not null default 'payout'
             check (type in ('payout', 'fee', 'reset')),
  amount     numeric     not null,
  source     text        not null default '',
  date       date        not null,
  notes      text        not null default '',
  created_at timestamptz not null default now()
);

create index if not exists payouts_user_id_idx on public.payouts(user_id);
create index if not exists payouts_date_idx    on public.payouts(date desc);

alter table public.payouts enable row level security;

drop policy if exists "Users can manage own payouts" on public.payouts;
create policy "Users can manage own payouts"
  on public.payouts for all
  using  (auth.uid() = user_id)
  with check (auth.uid() = user_id);


-- =============================================================================
-- SECTION 20 · REALTIME PUBLICATIONS
-- =============================================================================
-- Enable Realtime on tables that need live updates.

do $$
begin
  -- live_room_messages — DM chat and open room chat
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'live_room_messages'
  ) then
    alter publication supabase_realtime add table public.live_room_messages;
  end if;

  -- live_room_presence — WebRTC signaling
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'live_room_presence'
  ) then
    alter publication supabase_realtime add table public.live_room_presence;
  end if;

  -- live_rooms — room metadata updates (notes, music queue, status)
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'live_rooms'
  ) then
    alter publication supabase_realtime add table public.live_rooms;
  end if;
end $$;


-- =============================================================================
-- SECTION 21 · STALE ROOM CLEANUP FUNCTION
-- =============================================================================
-- Cleans up open_floor rooms with no presence activity in the last 3 hours.
-- Call manually or wire up with pg_cron if enabled.

create or replace function public.cleanup_stale_live_rooms()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  deleted_count integer;
begin
  delete from public.live_rooms
  where status = 'live'
    and room_type not in ('dm', 'group')
    and created_at < now() - interval '3 hours'
    and not exists (
      select 1 from public.live_room_presence p
      where p.room_id = live_rooms.id
        and p.last_seen > now() - interval '3 hours'
    );

  get diagnostics deleted_count = row_count;
  return deleted_count;
end;
$$;

grant execute on function public.cleanup_stale_live_rooms() to authenticated;

-- To automate with pg_cron (enable it in Supabase > Database > Extensions first):
-- select cron.schedule(
--   'cleanup-stale-live-rooms',
--   '*/15 * * * *',
--   $$select public.cleanup_stale_live_rooms();$$
-- );


-- =============================================================================
-- SECTION 22 · FUNCTION QUOTAS
-- =============================================================================
-- Usage limits for the functions in supabase/functions.

create table if not exists public.function_quotas (
  key          text        primary key,
  window_start timestamptz not null default now(),
  used         integer     not null default 0
);

alter table public.function_quotas enable row level security;
revoke all on public.function_quotas from public, anon, authenticated;

-- Counts one use of p_key. Returns false once p_limit is passed within the window.
create or replace function public.take_quota(p_key text, p_limit integer, p_window_seconds integer)
returns boolean
language sql
security definer
set search_path = ''
as $$
  insert into public.function_quotas as q (key, window_start, used)
  values (p_key, now(), 1)
  on conflict (key) do update set
    used = case when q.window_start < now() - make_interval(secs => p_window_seconds)
                then 1 else q.used + 1 end,
    window_start = case when q.window_start < now() - make_interval(secs => p_window_seconds)
                then now() else q.window_start end
  returning used <= p_limit;
$$;

revoke all on function public.take_quota(text, integer, integer) from public, anon, authenticated;
grant execute on function public.take_quota(text, integer, integer) to service_role;

-- Gives one use back when the work behind it failed.
create or replace function public.return_quota(p_key text)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.function_quotas set used = greatest(used - 1, 0) where key = p_key;
$$;

revoke all on function public.return_quota(text) from public, anon, authenticated;
grant execute on function public.return_quota(text) to service_role;


-- =============================================================================
-- SECTION 22A · ROOM PASSWORDS
-- =============================================================================
-- Room passwords are checked in the database.
-- Run after function-quotas.sql and group-chat-access.sql. Safe to re-run.
-- If you run group-chat-access.sql again later, run this again after it.
--
-- live_rooms.room_password only says whether a room is locked: '' or '********'.

create extension if not exists pgcrypto with schema extensions;


create table if not exists public.live_room_passwords (
  room_id       uuid primary key references public.live_rooms(id)
                on delete cascade deferrable initially deferred,
  password_hash text not null
);

create table if not exists public.live_room_unlocks (
  room_id    uuid        not null references public.live_rooms(id) on delete cascade,
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

alter table public.live_room_passwords enable row level security;
alter table public.live_room_unlocks   enable row level security;
revoke all on public.live_room_passwords, public.live_room_unlocks from public, anon, authenticated;

-- Move existing passwords over, then keep only the marker.
drop trigger if exists store_live_room_password on public.live_rooms;

insert into public.live_room_passwords (room_id, password_hash)
select id, extensions.crypt(room_password, extensions.gen_salt('bf', 8))
from public.live_rooms
where room_password not in ('', '********')
on conflict (room_id) do update set password_hash = excluded.password_hash;

update public.live_rooms set room_password = '********'
where room_password not in ('', '********');

create or replace function public.store_live_room_password()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and new.room_password is not distinct from old.room_password then
    return new;
  end if;
  -- A new or removed password makes everyone enter it again.
  delete from public.live_room_unlocks where room_id = new.id;
  if coalesce(new.room_password, '') = '' then
    delete from public.live_room_passwords where room_id = new.id;
    new.room_password := '';
  else
    insert into public.live_room_passwords (room_id, password_hash)
    values (new.id, extensions.crypt(new.room_password, extensions.gen_salt('bf', 8)))
    on conflict (room_id) do update set password_hash = excluded.password_hash;
    new.room_password := '********';
  end if;
  return new;
end;
$$;

create trigger store_live_room_password
  before insert or update on public.live_rooms
  for each row execute function public.store_live_room_password();

-- Same rule as group-chat-access.sql, plus the lock.
create or replace function public.can_enter_live_room(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.live_rooms r
    where r.id = p_room_id
      and (
        auth.uid() = r.host_id
        or auth.uid() = r.dm_peer_id
        or exists (
          select 1 from public.live_room_members m
          where m.room_id = r.id and m.user_id = auth.uid()
        )
        or (
          r.room_type not in ('dm', 'group')
          and r.is_public
          and (
            r.room_password = ''
            or exists (
              select 1 from public.live_room_unlocks u
              where u.room_id = r.id and u.user_id = auth.uid()
            )
          )
        )
      )
  );
$$;

-- A locked room stays out of sight until the password is right.
drop policy if exists "Users can read visible rooms" on public.live_rooms;
create policy "Users can read visible rooms"
  on public.live_rooms for select
  using (
    auth.uid() = host_id
    or auth.uid() = dm_peer_id
    or (room_type not in ('dm', 'group') and is_public and room_password = '')
    or public.can_enter_live_room(id)
  );

-- Lets the website show the password form. Says nothing about groups and DMs.
create or replace function public.live_room_is_locked(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.live_rooms r
    where r.id = p_room_id
      and r.room_type not in ('dm', 'group')
      and r.is_public
      and r.room_password <> ''
  ) and not public.can_enter_live_room(p_room_id);
$$;

-- Returns true and remembers the caller when the password is right.
create or replace function public.unlock_live_room(p_room_id uuid, p_password text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return false;
  end if;
  if not public.take_quota('room:' || p_room_id || ':' || auth.uid(), 10, 15 * 60) then
    raise exception 'Too many tries. Wait 15 minutes.' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.live_room_passwords p
    where p.room_id = p_room_id
      and p.password_hash = extensions.crypt(p_password, p.password_hash)
  ) then
    return false;
  end if;
  insert into public.live_room_unlocks (room_id, user_id)
  values (p_room_id, auth.uid())
  on conflict do nothing;
  return true;
end;
$$;

revoke all on function public.unlock_live_room(uuid, text) from public, anon;
grant execute on function public.unlock_live_room(uuid, text) to authenticated;


-- =============================================================================
-- SECTION 22B · LIVE CHANNEL ACCESS
-- =============================================================================
-- Live channels: room updates, call signals and call invites.
-- Run after group-chat-access.sql, and before the matching website version is live.
-- Safe to re-run.
--
-- Topics: room:<room id>, call:<room id>, user-calls-<user id>
-- Leave "Allow public access" on in Realtime settings: channels that only listen
-- to table changes still use it, and those follow the table rules.


create or replace function public.can_use_live_topic(p_topic text, p_sending boolean)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if auth.uid() is null
    or p_topic !~ '^(room:|call:|user-calls-)[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  v_id := right(p_topic, 36)::uuid;

  if p_topic like 'user-calls-%' then
    -- Only you hear your own invites. To send one you share a DM and follow each other.
    if not p_sending then
      return v_id = auth.uid();
    end if;
    return exists (
      select 1 from public.live_rooms r
      where r.room_type = 'dm'
        and ((r.host_id = auth.uid() and r.dm_peer_id = v_id)
          or (r.dm_peer_id = auth.uid() and r.host_id = v_id))
    )
    and public.follow_each_other(auth.uid(), v_id);
  end if;

  if p_sending then
    return public.can_post_in_live_room(v_id);
  end if;
  return public.can_enter_live_room(v_id);
end;
$$;

revoke all on function public.can_use_live_topic(text, boolean) from public, anon;
grant execute on function public.can_use_live_topic(text, boolean) to authenticated;

drop policy if exists "Live topics can be heard" on realtime.messages;
create policy "Live topics can be heard"
  on realtime.messages for select to authenticated
  using (
    extension in ('broadcast', 'presence')
    and public.can_use_live_topic((select realtime.topic()), false)
  );

drop policy if exists "Live topics can be sent to" on realtime.messages;
create policy "Live topics can be sent to"
  on realtime.messages for insert to authenticated
  with check (
    extension in ('broadcast', 'presence')
    and public.can_use_live_topic((select realtime.topic()), true)
  );


-- =============================================================================
-- SECTION 22C · CONTENT LIMITS
-- =============================================================================
-- Usernames, picture and video links, text length, posting speed and dates.
-- Run after function-quotas.sql. Safe to re-run.
-- Existing rows are left alone: each rule applies only to values that change.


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


-- To see usernames that would not be allowed today:
--   select id, username from public.profiles where username !~ '^[a-z0-9_]{3,30}$';
-- Before running: these addresses should all be the project's own address, the same
-- one that sign-in tokens carry as "iss". With a custom domain they can differ.
--   select distinct substring(avatar_url from '^https?://[^/]+') from public.profiles
--   union select substring(media_url from '^https?://[^/]+') from public.posts
--   union select substring(chart_url from '^https?://[^/]+') from public.entries;


-- =============================================================================
-- SECTION 22D · FILE STORAGE
-- =============================================================================
-- Chart and avatar files. Safe to re-run.
-- People manage files in their own folder only. Pictures still open by their
-- full link, because both buckets are public; nobody can list another folder.
--
-- This replaces every policy on storage.objects. ThePit has only these two
-- buckets; if the project has others, add their policies back below.


insert into storage.buckets (id, name, public) values
  ('avatars', 'avatars', true),
  ('charts', 'charts', true)
on conflict (id) do nothing;

update storage.buckets set
  file_size_limit = 5 * 1024 * 1024,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif', 'image/avif']
where id = 'avatars';

update storage.buckets set
  file_size_limit = 50 * 1024 * 1024,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif', 'image/avif',
    'video/mp4', 'video/webm', 'video/quicktime']
where id = 'charts';

do $$
declare p record;
begin
  for p in
    select policyname from pg_policies where schemaname = 'storage' and tablename = 'objects'
  loop
    execute format('drop policy %I on storage.objects', p.policyname);
  end loop;
end $$;

-- avatars/<user id>/..., charts/<user id>/..., charts/posts/<user id>/...
create policy "Own files: read"
  on storage.objects for select to authenticated
  using (
    (bucket_id in ('avatars', 'charts') and (storage.foldername(name))[1] = auth.uid()::text)
    or (bucket_id = 'charts' and (storage.foldername(name))[1] = 'posts'
        and (storage.foldername(name))[2] = auth.uid()::text)
  );

create policy "Own files: add"
  on storage.objects for insert to authenticated
  with check (
    (bucket_id in ('avatars', 'charts') and (storage.foldername(name))[1] = auth.uid()::text)
    or (bucket_id = 'charts' and (storage.foldername(name))[1] = 'posts'
        and (storage.foldername(name))[2] = auth.uid()::text)
  );

create policy "Own files: delete"
  on storage.objects for delete to authenticated
  using (
    (bucket_id in ('avatars', 'charts') and (storage.foldername(name))[1] = auth.uid()::text)
    or (bucket_id = 'charts' and (storage.foldername(name))[1] = 'posts'
        and (storage.foldername(name))[2] = auth.uid()::text)
  );


-- =============================================================================
-- SECTION 22E · SITE FIXES (Sunday review, alerts, shared to-dos, Vault drawdown)
-- =============================================================================
-- Same as site-fixes.sql.

-- Sunday review ----------------------------------------------------------------

create table if not exists public.weekly_reviews (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  week_start date        not null,
  goal_type  text        not null,
  intention  text,
  created_at timestamptz not null default now(),
  unique (user_id, week_start)
);

alter table public.weekly_reviews enable row level security;

drop policy if exists "Users can read own weekly reviews" on public.weekly_reviews;
create policy "Users can read own weekly reviews"
  on public.weekly_reviews for select to authenticated using (auth.uid() = user_id);

drop policy if exists "Users can add own weekly reviews" on public.weekly_reviews;
create policy "Users can add own weekly reviews"
  on public.weekly_reviews for insert to authenticated with check (auth.uid() = user_id);

-- The same length rule as the other tables, from content-limits.sql.
do $$
begin
  if to_regprocedure('public.limit_text_length()') is not null then
    drop trigger if exists limit_text_length on public.weekly_reviews;
    create trigger limit_text_length before insert or update on public.weekly_reviews
      for each row execute function public.limit_text_length('5000');
  end if;
end $$;

-- Pop-up alerts ------------------------------------------------------------------

-- Tables the site listens to for messages, reactions and new followers.
do $$
declare t text;
begin
  foreach t in array array['live_room_messages', 'reactions', 'follows'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Shared to-dos ------------------------------------------------------------------

-- Anyone who can write in a room can tick an item. Only its author can change anything else.
drop policy if exists "Users can update own action items" on public.live_room_action_items;
drop policy if exists "Room participants can tick action items" on public.live_room_action_items;
create policy "Room participants can tick action items"
  on public.live_room_action_items for update
  using (public.can_enter_live_room(room_id))
  with check (public.can_post_in_live_room(room_id));

create or replace function public.check_action_item_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is null then
    return new;
  end if;
  if new.user_id is distinct from old.user_id or new.room_id is distinct from old.room_id then
    raise exception 'An item stays with its author and room.' using errcode = '42501';
  end if;
  if auth.uid() <> old.user_id
    and to_jsonb(new) - 'is_done' - 'updated_at' is distinct from to_jsonb(old) - 'is_done' - 'updated_at' then
    raise exception 'Only the person who added it can change that.' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists check_action_item_change on public.live_room_action_items;
create trigger check_action_item_change before update on public.live_room_action_items
  for each row execute function public.check_action_item_change();

-- Vault drawdown -----------------------------------------------------------------

-- Each account picks how its drawdown counts. Empty means no choice yet, which
-- counts from the starting balance as before.
alter table public.prop_accounts
  add column if not exists drawdown_type text check (drawdown_type in ('static', 'trailing')),
  add column if not exists highest_balance numeric,
  add column if not exists drawdown_stops_at numeric;


-- =============================================================================
-- SECTION 23 · SCHEMA CACHE REFRESH
-- =============================================================================

notify pgrst, 'reload schema';


-- =============================================================================
-- DONE
-- =============================================================================
-- The avatars and charts storage buckets are set up in section 22D.
-- =============================================================================
