-- What only the owner can do: take things down and ban. Run as the owner, and undone at the end.
begin;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com', '{"username":"owner_test_a"}'), ('00000000-0000-0000-0000-00000000000b', 'b@example.com', '{"username":"owner_test_b"}');
insert into public.posts (id, user_id, body) values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-00000000000b', 'one'), ('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-00000000000b', 'two');
insert into public.reports (reporter_id, kind, target_id, reason, copy) values ('00000000-0000-0000-0000-00000000000a', 'post', '00000000-0000-0000-0000-0000000000c1', 'hateful', 'made up');
do $$ begin
  assert (select copy = 'one' and about_id = '00000000-0000-0000-0000-00000000000b' from public.reports where target_id = '00000000-0000-0000-0000-0000000000c1'), 'a report carries the real words';
  perform public.handle_report(id, take_down => true, ban => true) from public.reports where target_id = '00000000-0000-0000-0000-0000000000c1';
  assert not exists (select 1 from public.posts where id = '00000000-0000-0000-0000-0000000000c1'), 'taken down';
  assert (select handled_at is not null from public.reports where target_id = '00000000-0000-0000-0000-0000000000c1'), 'handled';
end $$;
create policy "For this check only" on realtime.messages for insert to authenticated with check (true);
grant insert on realtime.messages to authenticated;
grant usage on all sequences in schema realtime to authenticated;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true) \g /dev/null
insert into realtime.messages (topic, extension) values ('anyone else still can', 'broadcast');
do $$ begin assert not exists (select 1 from public.posts where user_id = '00000000-0000-0000-0000-00000000000b'), 'a banned person''s other posts are hidden'; end $$;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000b","role":"authenticated"}', true) \g /dev/null
do $$ begin
  insert into public.posts (user_id, body) values ('00000000-0000-0000-0000-00000000000b', 'three');
  raise exception 'a banned person could post';
exception when sqlstate 'PT423' then null; end $$;
-- Nor anything else that somebody else would see.
do $$
declare ask text;
begin
  foreach ask in array array[
    'update public.profiles set bio = ''buy this'' where id = auth.uid()',
    'insert into public.follows (follower_id, following_id) values (auth.uid(), ''00000000-0000-0000-0000-00000000000a'')',
    'insert into public.post_reactions (user_id, post_id, type) values (auth.uid(), ''00000000-0000-0000-0000-0000000000c2'', ''props'')',
    'select public.open_chat(''00000000-0000-0000-0000-00000000000a'')',
    'insert into public.live_rooms (title, room_type, is_public, host_id) values (''mine'', ''group'', false, auth.uid())'] loop
    begin
      execute ask;
      raise exception 'a banned person could: %', ask;
    exception when sqlstate 'PT423' then null; end;
  end loop;
  begin
    insert into realtime.messages (topic, extension) values ('live', 'broadcast');
    raise exception 'a banned person could send something live';
  exception when insufficient_privilege then null; end;
  insert into public.entries (user_id, symbol, direction, pnl, reflection, is_public) values (auth.uid(), 'MNQ', 'long', 1, 'my own journal still works', false);
end $$;
rollback;

-- Community Needs: what the owner can do, and what somebody who is banned can't.
begin;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'a@example.com', '{"username":"owner_test_a"}'), ('00000000-0000-0000-0000-00000000000b', 'b@example.com', '{"username":"owner_test_b"}');
insert into public.app_admins (user_id) values ('00000000-0000-0000-0000-00000000000a');
insert into public.feature_requests (id, user_id, title) values ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-00000000000a', 'one'), ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-00000000000b', 'two');
insert into public.feature_request_votes (request_id, user_id) values ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-00000000000b');
insert into public.resources (id, user_id, title, url) values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-00000000000b', 'old', 'javascript:alert(1)');
update public.profiles set goal_text = 'rude' where id = '00000000-0000-0000-0000-00000000000b';
insert into public.reports (reporter_id, kind, target_id, reason) values ('00000000-0000-0000-0000-00000000000a', 'person', '00000000-0000-0000-0000-00000000000b', 'hateful');
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true) \g /dev/null
do $$ begin
  assert (public.needs_list()->>'owner')::boolean, 'the owner is told so';
  update public.feature_requests set status = 'building' where id = '00000000-0000-0000-0000-0000000000d2';
  assert (select status = 'building' from public.feature_requests where id = '00000000-0000-0000-0000-0000000000d2'), 'the owner sets a status';
  assert public.floor_extras('00000000-0000-0000-0000-00000000000b')->'links' = '[]', 'an old link that is a script is never sent to the app';
  assert public.needs_list()->'needs' @> '[{"title": "one", "votes": 1}]', 'a vote counts';
end $$;
reset role;
do $$ begin
  assert (select copy like '%rude%' from public.reports where kind = 'person'), 'a report on a person carries their why';
  perform public.handle_report(id, take_down => true, ban => true) from public.reports where kind = 'person';
  assert (select goal_text = '' from public.profiles where id = '00000000-0000-0000-0000-00000000000b'), 'taken down';
end $$;
set local role authenticated;
do $$ begin
  assert not public.needs_list()->'needs' @> '[{"title": "two"}]', 'a banned person''s requests are hidden';
  assert public.needs_list()->'needs' @> '[{"title": "one", "votes": 0}]', 'and their votes stop counting';
end $$;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000b","role":"authenticated"}', true) \g /dev/null
do $$
declare ask text;
begin
  foreach ask in array array[
    'select public.ask_need(''buy this'')',
    'insert into public.feature_request_votes (request_id, user_id) values (''00000000-0000-0000-0000-0000000000d2'', auth.uid())',
    'insert into public.resources (user_id, title, url) values (auth.uid(), ''buy this'', ''https://example.com'')',
    'update public.profiles set goal_text = ''buy this'' where id = auth.uid()'] loop
    begin
      execute ask;
      raise exception 'a banned person could: %', ask;
    exception when sqlstate 'PT423' then null; end;
  end loop;
end $$;
rollback;
