-- Stop keeping a copy of the account email on profiles.
-- Supabase Auth (auth.users) already holds it, and the app reads it from there.
--
-- Run this AFTER the sign-in function and the matching website version are live.
-- Safe to re-run. The column stays, always empty, so older clients keep working.

begin;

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

update public.profiles set email = '' where email <> '';

commit;

-- To undo:
--   drop trigger clear_profile_email on public.profiles;
--   update public.profiles p set email = u.email
--     from auth.users u where u.id = p.id and u.email is not null;
