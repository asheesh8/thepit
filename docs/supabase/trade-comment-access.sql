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
create policy "Users can delete own entry comments"
  on public.comments for delete using (auth.uid() = user_id);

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
create policy "Users can update own callout threads"
  on public.callout_threads for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id and exists (select 1 from public.entries e where e.id = entry_id));

create policy "Callout replies follow the trade"
  on public.callout_replies for select
  using (auth.uid() = user_id or exists (select 1 from public.callout_threads t where t.id = thread_id));
create policy "Users can create callout replies"
  on public.callout_replies for insert
  with check (auth.uid() = user_id and exists (select 1 from public.callout_threads t where t.id = thread_id));

commit;
