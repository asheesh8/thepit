-- Community Needs: members ask for features, upvote each other's asks, and
-- admins set the status. Run once in Supabase > SQL Editor. Safe to re-run.
-- Then make yourself an admin with the statement at the bottom.

-- Who can change a request's status or remove someone else's request.
-- Nobody can add themselves from the app; rows are only added in the SQL Editor.
create table if not exists public.app_admins (
  user_id uuid primary key references public.profiles(id) on delete cascade
);

alter table public.app_admins enable row level security;

drop policy if exists "Admins can see own admin row" on public.app_admins;
create policy "Admins can see own admin row"
  on public.app_admins for select to authenticated using (auth.uid() = user_id);

revoke all on public.app_admins from anon, authenticated;
grant select on public.app_admins to authenticated;

create table if not exists public.feature_requests (
  id         uuid        primary key default gen_random_uuid(),
  user_id    uuid        not null references public.profiles(id) on delete cascade,
  title      text        not null check (length(trim(title)) between 1 and 100),
  details    text        not null default '' check (length(details) <= 1000),
  status     text        not null default 'open'
                         check (status in ('open', 'planned', 'building', 'shipped', 'declined')),
  created_at timestamptz not null default now()
);

create index if not exists feature_requests_user_id_idx on public.feature_requests(user_id);

alter table public.feature_requests enable row level security;

drop policy if exists "Members can read requests" on public.feature_requests;
create policy "Members can read requests"
  on public.feature_requests for select to authenticated using (true);

drop policy if exists "Members can add own requests" on public.feature_requests;
create policy "Members can add own requests"
  on public.feature_requests for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists "Admins can update requests" on public.feature_requests;
create policy "Admins can update requests"
  on public.feature_requests for update to authenticated
  using (exists (select 1 from public.app_admins a where a.user_id = auth.uid()));

drop policy if exists "Authors and admins can delete requests" on public.feature_requests;
create policy "Authors and admins can delete requests"
  on public.feature_requests for delete to authenticated
  using (
    auth.uid() = user_id
    or exists (select 1 from public.app_admins a where a.user_id = auth.uid())
  );

-- Column grants: members can't pick a starting status, and admins can change
-- the status but not rewrite what someone asked for.
revoke all on public.feature_requests from anon, authenticated;
grant select, delete on public.feature_requests to authenticated;
grant insert (user_id, title, details) on public.feature_requests to authenticated;
grant update (status) on public.feature_requests to authenticated;

-- One vote per member per request (the primary key enforces it).
create table if not exists public.feature_request_votes (
  request_id uuid not null references public.feature_requests(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  primary key (request_id, user_id)
);

create index if not exists feature_request_votes_user_id_idx on public.feature_request_votes(user_id);

alter table public.feature_request_votes enable row level security;

drop policy if exists "Members can read votes" on public.feature_request_votes;
create policy "Members can read votes"
  on public.feature_request_votes for select to authenticated using (true);

drop policy if exists "Members can add own vote" on public.feature_request_votes;
create policy "Members can add own vote"
  on public.feature_request_votes for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists "Members can remove own vote" on public.feature_request_votes;
create policy "Members can remove own vote"
  on public.feature_request_votes for delete to authenticated using (auth.uid() = user_id);

revoke all on public.feature_request_votes from anon, authenticated;
grant select, insert, delete on public.feature_request_votes to authenticated;

notify pgrst, 'reload schema';

-- Make yourself an admin: put your Pit username in place of YOUR_USERNAME.
-- It should return one row. No rows means the username didn't match.
insert into public.app_admins (user_id)
select id from public.profiles where username = 'YOUR_USERNAME'
on conflict (user_id) do update set user_id = excluded.user_id
returning user_id;
