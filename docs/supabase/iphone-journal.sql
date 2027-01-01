-- The iPhone app's journal, kept in the trader's own account.
-- Run once, after schema.sql. Safe to run again. It changes no existing table or policy.
--
-- journal_items holds everything the phone writes, one row per thing, readable only by its owner.
-- Trades are also written to entries, as private entries, so they show in the journal on the website.

create table if not exists public.journal_items (
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  kind       text        not null check (kind in ('checkin', 'trade', 'closing', 'account', 'money', 'week', 'state')),
  key        text        not null check (length(key) between 1 and 64),
  -- Null once deleted, so the trader's other phone hears about it.
  body       jsonb       check (octet_length(body::text) <= 32768),
  rev        bigint      not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, kind, key)
);

create sequence if not exists public.journal_items_rev;
create index if not exists journal_items_user_rev_idx on public.journal_items(user_id, rev);

alter table public.journal_items enable row level security;

drop policy if exists "Users can manage own journal items" on public.journal_items;
create policy "Users can manage own journal items"
  on public.journal_items for all to authenticated
  using  ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on public.journal_items from anon, authenticated;
grant select, insert, update, delete on public.journal_items to authenticated;
revoke all on sequence public.journal_items_rev from anon, authenticated;
grant usage on sequence public.journal_items_rev to authenticated;

create or replace function public.stamp_journal_item()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.rev := nextval('public.journal_items_rev');
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists stamp_journal_item on public.journal_items;
create trigger stamp_journal_item before insert or update on public.journal_items
  for each row execute function public.stamp_journal_item();

-- How much each trader keeps, so one account can't fill the database. Only the trigger writes these numbers.
-- The most is 100,000 things and 30 MB. Twenty trades every trading day is about 5,000 things and 2 MB a year.
create table if not exists public.journal_use (
  user_id uuid   primary key references public.profiles(id) on delete cascade,
  items   bigint not null,
  bytes   bigint not null
);
alter table public.journal_use enable row level security;
revoke all on public.journal_use from anon, authenticated;

create or replace function public.count_journal()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    update public.journal_use u set items = u.items - d.items, bytes = u.bytes - d.bytes
      from (select user_id, count(*) as items, coalesce(sum(octet_length(body::text)), 0) as bytes from gone group by user_id) d
      where u.user_id = d.user_id;
    return null;
  end if;

  if tg_op = 'INSERT' then
    insert into public.journal_use as u (user_id, items, bytes)
      select user_id, count(*), coalesce(sum(octet_length(body::text)), 0) from written group by user_id
      on conflict (user_id) do update set items = u.items + excluded.items, bytes = u.bytes + excluded.bytes;
  else
    update public.journal_use u set bytes = u.bytes + d.bytes
      from (select user_id, sum(size) as bytes from (
              select user_id, coalesce(octet_length(body::text), 0) as size from written
              union all select user_id, -coalesce(octet_length(body::text), 0) from gone) both_sides group by user_id) d
      where u.user_id = d.user_id;
  end if;
  if exists (select 1 from public.journal_use u where u.user_id in (select user_id from written) and (u.items > 100000 or u.bytes > 30000000)) then
    raise exception 'This journal is full.';
  end if;
  return null;
end;
$$;

drop trigger if exists count_journal_written on public.journal_items;
drop trigger if exists count_journal_changed on public.journal_items;
drop trigger if exists count_journal_gone on public.journal_items;
create trigger count_journal_written after insert on public.journal_items
  referencing new table as written for each statement execute function public.count_journal();
create trigger count_journal_changed after update on public.journal_items
  referencing old table as gone new table as written for each statement execute function public.count_journal();
create trigger count_journal_gone after delete on public.journal_items
  referencing old table as gone for each statement execute function public.count_journal();

-- Counts again from the start, for when this is run a second time.
insert into public.journal_use (user_id, items, bytes)
  select user_id, count(*), coalesce(sum(octet_length(body::text)), 0) from public.journal_items group by user_id
  on conflict (user_id) do update set items = excluded.items, bytes = excluded.bytes;

-- Trades on the website.
-- It runs as its owner because deleting an account reaches it too, and the sign-in service can't touch entries itself.
-- The user_id it works with comes from the row, which only its trader can write.
create or replace function public.show_phone_trade()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  b jsonb;
  account text;
  marks text[];
  place text;
  setup uuid;
begin
  if tg_op = 'DELETE' or new.body is null then
    -- A trade the trader has shared stays until they delete it on the website.
    delete from public.entries where id = old.key::uuid and user_id = old.user_id and not is_public;
    return null;
  end if;

  b := new.body;
  select i.body->>'name' into account from public.journal_items i
    where i.user_id = new.user_id and i.kind = 'account' and i.key = lower(b->>'account');
  place := case when account ilike '%funded%' then 'funded' when account ilike '%combine%' then 'combine' else 'personal_sim' end;
  marks := array_remove(array[
    case when (b->>'inPlan')::boolean then 'planned' else 'unplanned' end,
    case b->>'tag' when 'chased' then 'chased' when 'gettingBack' then 'revenge' when 'tooBig' then 'oversized'
                   when 'movedStop' then 'moved_stop' when 'bored' then 'boredom' when 'missingIt' then 'fomo' end,
    case b->>'handled' when 'tookEarly' then 'cut_early' when 'movedStop' then 'moved_stop' end
  ], null);

  -- The strategy it was a trade of, if it is this trader's own and already in the account.
  select s.id into setup from public.strategies s where s.id = (b->>'strategy')::uuid and s.user_id = new.user_id;

  if tg_op = 'UPDATE' and old.body is not null then
    -- What was written or shared on the website is left alone, and so is an entry deleted there.
    update public.entries set symbol = b->>'market', direction = b->>'side', pnl = (b->>'result')::numeric, tags = marks, updated_at = now()
      where id = new.key::uuid and user_id = new.user_id
        and (symbol, direction, pnl) is distinct from (b->>'market', b->>'side', (b->>'result')::numeric);
    if b->>'strategy' is distinct from old.body->>'strategy' then
      update public.entries set strategy_id = setup, updated_at = now() where id = new.key::uuid and user_id = new.user_id;
    end if;
  else
    insert into public.entries (id, user_id, symbol, direction, pnl, tags, reflection, trade_context, strategy_id, is_public, created_at)
    values (new.key::uuid, new.user_id, b->>'market', b->>'side', (b->>'result')::numeric, marks, left(coalesce(b->>'note', ''), 20000),
            place, setup, false, to_timestamp((b->>'at')::numeric / 1000))
    on conflict (id) do nothing;
  end if;
  return null;
end;
$$;

drop trigger if exists show_phone_trade on public.journal_items;
drop trigger if exists show_phone_trade_written on public.journal_items;
drop trigger if exists show_phone_trade_gone on public.journal_items;
create trigger show_phone_trade_written after insert or update on public.journal_items
  for each row when (new.kind = 'trade') execute function public.show_phone_trade();
create trigger show_phone_trade_gone after delete on public.journal_items
  for each row when (old.kind = 'trade') execute function public.show_phone_trade();

-- One call: take the phone's changes, give back everything it hasn't seen.
--   since    the last rev the phone has seen
--   changes  [{"kind", "key", "base", "body"}], where base is the rev the phone changed, or null for something new
--   kinds    what the phone wants to hear about
-- A change to something another phone changed first is not taken. The newer row comes back instead, and the phone settles it.
create or replace function public.sync_journal(since bigint, changes jsonb, kinds text[])
returns jsonb language plpgsql set search_path = '' as $$
declare
  me uuid := auth.uid();
  c record;
  now_rev bigint;
  now_body jsonb;
  items jsonb;
  top bigint;
begin
  if me is null then raise exception 'not signed in' using errcode = '42501'; end if;
  if jsonb_array_length(changes) > 1000 then raise exception 'too many changes'; end if;
  -- One phone at a time for each trader, so no rev is skipped.
  perform pg_advisory_xact_lock(hashtextextended(me::text, 0));

  for c in select x->>'kind' as kind, x->>'key' as key, (x->>'base')::bigint as base, nullif(x->'body', 'null'::jsonb) as body
           from jsonb_array_elements(changes) with ordinality as t(x, n) order by n loop
    select i.rev, i.body into now_rev, now_body from public.journal_items i where i.user_id = me and i.kind = c.kind and i.key = c.key;
    if not found then
      insert into public.journal_items (user_id, kind, key, body) values (me, c.kind, c.key, c.body);
    elsif now_rev = c.base and now_body is distinct from c.body then
      update public.journal_items i set body = c.body where i.user_id = me and i.kind = c.kind and i.key = c.key;
    end if;
  end loop;

  select coalesce(jsonb_agg(jsonb_build_object('kind', i.kind, 'key', i.key, 'rev', i.rev, 'body', i.body) order by i.rev), '[]'), max(i.rev)
    into items, top
    from public.journal_items i
    where i.user_id = me and i.kind = any(kinds)
      and (i.rev > since or exists (select 1 from jsonb_array_elements(changes) x where x->>'kind' = i.kind and x->>'key' = i.key));
  return jsonb_build_object('rev', greatest(since, coalesce(top, 0)), 'items', items);
end;
$$;

-- Empties the journal. The other phone empties its copy the next time it is opened.
create or replace function public.erase_journal()
returns void language plpgsql set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text, 0));
  update public.journal_items set body = null where user_id = auth.uid() and body is not null;
end;
$$;

revoke execute on function public.sync_journal(bigint, jsonb, text[]) from public, anon;
revoke execute on function public.erase_journal() from public, anon;
grant execute on function public.sync_journal(bigint, jsonb, text[]) to authenticated;
grant execute on function public.erase_journal() to authenticated;

notify pgrst, 'reload schema';
