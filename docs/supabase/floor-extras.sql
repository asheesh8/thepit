-- =============================================================================
-- COMMUNITY NEEDS, "YOUR WHY" AND RESOURCE LISTS: what the iPhone app needs for them
-- =============================================================================
-- Run after community-needs.sql and floor.sql. Safe to run again, and it should be run again after either of them.
-- The rules hold on the website too, because they live in the database.

-- -----------------------------------------------------------------------------
-- 1. Community Needs follows the Floor's rules
-- -----------------------------------------------------------------------------
drop policy if exists "Blocked and banned people are hidden" on public.feature_requests;
create policy "Blocked and banned people are hidden" on public.feature_requests as restrictive for select
  using (user_id <> all ((select private.hidden_people())::uuid[]));
-- The lookup runs as the voter, who can't see a request by someone on the other side of a block.
drop policy if exists "No votes past a block" on public.feature_request_votes;
create policy "No votes past a block" on public.feature_request_votes as restrictive for insert
  with check (exists (select 1 from public.feature_requests r where r.id = request_id));
-- The words of a request never change after it is asked, so they are read once.
drop trigger if exists guard_floor on public.feature_requests;
create trigger guard_floor before insert on public.feature_requests for each row execute function public.guard_floor();
drop trigger if exists guard_ban on public.feature_request_votes;
create trigger guard_ban before insert on public.feature_request_votes for each row execute function private.guard_ban();

create or replace function private.guard_need()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then return new; end if;
  -- One at a time for each person, so asking many at once doesn't get past the count.
  perform pg_advisory_xact_lock(hashtextextended('need:' || new.user_id, 0));
  if (select count(*) from public.feature_requests r where r.user_id = new.user_id and r.status = 'open') >= 10 then
    raise sqlstate 'PT412' using message = 'You already have ten requests waiting.';
  end if;
  return new;
end;
$$;
drop trigger if exists guard_need on public.feature_requests;
create trigger guard_need before insert on public.feature_requests for each row execute function private.guard_need();

-- -----------------------------------------------------------------------------
-- 2. Links on a profile
-- -----------------------------------------------------------------------------
-- Only web addresses, because a link can also be a script. Links saved before this are left alone, and floor_extras leaves them out.
create or replace function private.is_web_link(url text)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(length(url) <= 500 and url ~* '^https?://[a-z0-9.-]+\.[a-z0-9-]{2,}(:[0-9]{1,5})?([/?#][^[:space:][:cntrl:]"''<>\\]*)?$', false);
$$;
create or replace function private.guard_link()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then return new; end if;
  new.title := btrim(new.title);
  new.url := btrim(new.url);
  if not private.is_web_link(new.url) then raise exception 'That isn''t a web address.' using errcode = '23514'; end if;
  if length(new.title) not between 1 and 100 then raise exception 'A name takes 1 to 100 characters.' using errcode = '23514'; end if;
  new.created_at := case when tg_op = 'UPDATE' then old.created_at else now() end;
  if tg_op = 'INSERT' then
    perform pg_advisory_xact_lock(hashtextextended('link:' || new.user_id, 0));
    if (select count(*) from public.resources r where r.user_id = new.user_id) >= 50 then
      raise sqlstate 'PT412' using message = 'Fifty is the most.';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists guard_link on public.resources;
create trigger guard_link before insert or update on public.resources for each row execute function private.guard_link();
revoke all on function private.guard_need(), private.guard_link(), private.is_web_link(text) from public;
grant execute on function private.is_web_link(text) to authenticated;

-- How fast anyone can ask and vote. content-limits.sql brings the counter.
do $$
begin
  if to_regprocedure('public.limit_posting_speed()') is not null then
    drop trigger if exists limit_posting_speed on public.feature_requests;
    create trigger limit_posting_speed before insert on public.feature_requests for each row execute function public.limit_posting_speed(5);
    drop trigger if exists limit_posting_speed on public.feature_request_votes;
    create trigger limit_posting_speed before insert on public.feature_request_votes for each row execute function public.limit_posting_speed(60);
  end if;
end $$;

-- -----------------------------------------------------------------------------
-- 3. What the app reads. These run as the trader, so every rule above applies to them.
-- -----------------------------------------------------------------------------
-- How many want something, without the votes of people who are banned.
create or replace function private.need_votes(need uuid)
returns bigint language sql stable security definer set search_path = '' as $$
  select count(*) from public.feature_request_votes v where v.request_id = need and not exists (select 1 from public.floor_bans b where b.user_id = v.user_id);
$$;
revoke all on function private.need_votes(uuid) from public;
grant execute on function private.need_votes(uuid) to authenticated;

-- Most wanted first. What the trader reported is gone for them at once.
create or replace function public.needs_list()
returns jsonb language sql stable set search_path = '' as $$
  with seen as (
    select r.*, private.need_votes(r.id) as votes from public.feature_requests r
    where not exists (select 1 from public.reports x where x.reporter_id = (select auth.uid()) and x.kind = 'need' and x.target_id = r.id)
  ), top as (select * from seen order by votes desc, created_at desc limit 300)
  select jsonb_build_object(
    'owner', exists (select 1 from public.app_admins a where a.user_id = (select auth.uid())),
    'needs', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'by', t.user_id, 'name', coalesce((select p.username from public.profiles p where p.id = t.user_id), ''),
      'title', t.title, 'details', t.details, 'status', t.status, 'at', public.floor_ms(t.created_at), 'votes', t.votes,
      'mine', exists (select 1 from public.feature_request_votes v where v.request_id = t.id and v.user_id = (select auth.uid()))) order by t.votes desc, t.created_at desc) from top t), '[]'));
$$;

-- Asking for something counts as wanting it.
create or replace function public.ask_need(title text, details text default '')
returns uuid language plpgsql set search_path = '' as $$
declare made uuid;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = '42501'; end if;
  insert into public.feature_requests (user_id, title, details) values (auth.uid(), btrim(ask_need.title), btrim(coalesce(ask_need.details, ''))) returning id into made;
  insert into public.feature_request_votes (request_id, user_id) values (made, auth.uid());
  return made;
end;
$$;

-- Why someone trades, and what shaped how they do it.
create or replace function public.floor_extras(who uuid)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('why', left(btrim(p.goal_text), 200), 'links', coalesce((
    select jsonb_agg(jsonb_build_object('id', r.id, 'title', r.title, 'url', r.url, 'category', r.category) order by r.sort_order, r.created_at) from public.resources r
    where r.user_id = p.id and private.is_web_link(r.url)
      and not exists (select 1 from public.reports x where x.reporter_id = (select auth.uid()) and x.kind = 'resource' and x.target_id = r.id)), '[]'))
  from public.profiles p where p.id = who and not private.is_hidden(p.id);
$$;

revoke execute on function public.needs_list(), public.ask_need(text, text), public.floor_extras(uuid) from public, anon;
grant execute on function public.needs_list(), public.ask_need(text, text), public.floor_extras(uuid) to authenticated;

notify pgrst, 'reload schema';
