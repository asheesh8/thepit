-- Room passwords are checked in the database.
-- Run after function-quotas.sql and group-chat-access.sql. Safe to re-run.
-- If you run group-chat-access.sql again later, run this again after it.
--
-- live_rooms.room_password only says whether a room is locked: '' or '********'.

create extension if not exists pgcrypto with schema extensions;

begin;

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

commit;

notify pgrst, 'reload schema';
