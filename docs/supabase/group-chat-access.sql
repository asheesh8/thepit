-- Room access: groups and DMs are for their host and members only.
-- Safe to re-run. Replaces every existing policy on the live room tables,
-- including ones left from earlier versions of these files.

begin;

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

commit;
