-- Sunday review, pop-up alerts, shared to-dos and Vault drawdown. Safe to re-run.
-- Run after group-chat-access.sql, which resets the to-do rules below.

begin;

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

commit;

notify pgrst, 'reload schema';
