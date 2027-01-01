-- Usage limits for the functions in supabase/functions.
-- Run this before deploying them. Safe to re-run.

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

notify pgrst, 'reload schema';
