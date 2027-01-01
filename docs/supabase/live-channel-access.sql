-- Live channels: room updates, call signals and call invites.
-- Run after group-chat-access.sql, and before the matching website version is live.
-- Safe to re-run.
--
-- Topics: room:<room id>, call:<room id>, user-calls-<user id>
-- Leave "Allow public access" on in Realtime settings: channels that only listen
-- to table changes still use it, and those follow the table rules.

begin;

create or replace function public.can_use_live_topic(p_topic text, p_sending boolean)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if auth.uid() is null
    or p_topic !~ '^(room:|call:|user-calls-)[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  v_id := right(p_topic, 36)::uuid;

  if p_topic like 'user-calls-%' then
    -- Only you hear your own invites. To send one you share a DM and follow each other.
    if not p_sending then
      return v_id = auth.uid();
    end if;
    return exists (
      select 1 from public.live_rooms r
      where r.room_type = 'dm'
        and ((r.host_id = auth.uid() and r.dm_peer_id = v_id)
          or (r.dm_peer_id = auth.uid() and r.host_id = v_id))
    )
    and exists (
      select 1 from public.follows f1
      where f1.follower_id = auth.uid() and f1.following_id = v_id
    )
    and exists (
      select 1 from public.follows f2
      where f2.follower_id = v_id and f2.following_id = auth.uid()
    );
  end if;

  return public.can_enter_live_room(v_id);
end;
$$;

revoke all on function public.can_use_live_topic(text, boolean) from public, anon;
grant execute on function public.can_use_live_topic(text, boolean) to authenticated;

drop policy if exists "Live topics can be heard" on realtime.messages;
create policy "Live topics can be heard"
  on realtime.messages for select to authenticated
  using (
    extension in ('broadcast', 'presence')
    and public.can_use_live_topic((select realtime.topic()), false)
  );

drop policy if exists "Live topics can be sent to" on realtime.messages;
create policy "Live topics can be sent to"
  on realtime.messages for insert to authenticated
  with check (
    extension in ('broadcast', 'presence')
    and public.can_use_live_topic((select realtime.topic()), true)
  );

commit;
