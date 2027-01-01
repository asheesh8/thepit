-- Comments, callouts and reactions follow the trade they are on:
-- whoever can open the trade can read and add them. Authors always see their own.
-- Safe to re-run. Replaces every existing policy on these four tables.

begin;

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

commit;
