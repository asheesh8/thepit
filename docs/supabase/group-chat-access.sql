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
        r.room_type not in ('dm', 'group')
        or auth.uid() = r.host_id
        or auth.uid() = r.dm_peer_id
        or exists (
          select 1 from public.live_room_members m
          where m.room_id = r.id and m.user_id = auth.uid()
        )
      )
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
create policy "Members can read own memberships"
  on public.live_room_members for select using (auth.uid() = user_id);

create policy "Hosts can add members"
  on public.live_room_members for insert
  with check (
    exists (
      select 1 from public.live_rooms r
      where r.id = room_id and r.host_id = auth.uid()
    )
  );

create policy "Members can leave"
  on public.live_room_members for delete using (auth.uid() = user_id);

-- Rooms
create policy "Users can read visible rooms"
  on public.live_rooms for select
  using (
    room_type not in ('dm', 'group')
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
      room_type <> 'dm'
      or (
        dm_peer_id is not null
        and exists (
          select 1 from public.follows f1
          where f1.follower_id = auth.uid() and f1.following_id = dm_peer_id
        )
        and exists (
          select 1 from public.follows f2
          where f2.follower_id = dm_peer_id and f2.following_id = auth.uid()
        )
      )
    )
  );

create policy "Room participants can update rooms"
  on public.live_rooms for update
  using (
    auth.uid() = host_id
    or auth.uid() = dm_peer_id
    or exists (
      select 1 from public.live_room_members m
      where m.room_id = live_rooms.id and m.user_id = auth.uid()
    )
  );

-- Participants share notes and music. Who the room belongs to is up to the host.
create or replace function public.guard_live_room_settings()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() is not null and auth.uid() <> old.host_id and (
    new.host_id, new.room_type, new.is_public, new.dm_peer_id, new.room_password
  ) is distinct from (
    old.host_id, old.room_type, old.is_public, old.dm_peer_id, old.room_password
  ) then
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
  with check (auth.uid() = user_id and public.can_enter_live_room(room_id));

-- Action items
create policy "Room participants can read action items"
  on public.live_room_action_items for select
  using (public.can_enter_live_room(room_id));

create policy "Room participants can add action items"
  on public.live_room_action_items for insert
  with check (auth.uid() = user_id and public.can_enter_live_room(room_id));

create policy "Users can update own action items"
  on public.live_room_action_items for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id and public.can_enter_live_room(room_id));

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
