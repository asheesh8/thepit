-- Chart and avatar files. Safe to re-run.
-- People manage files in their own folder only. Pictures still open by their
-- full link, because both buckets are public; nobody can list another folder.
--
-- This replaces every policy on storage.objects. ThePit has only these two
-- buckets; if the project has others, add their policies back below.

begin;

insert into storage.buckets (id, name, public) values
  ('avatars', 'avatars', true),
  ('charts', 'charts', true)
on conflict (id) do nothing;

update storage.buckets set
  file_size_limit = 5 * 1024 * 1024,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif', 'image/avif']
where id = 'avatars';

update storage.buckets set
  file_size_limit = 50 * 1024 * 1024,
  allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic', 'image/heif', 'image/avif',
    'video/mp4', 'video/webm', 'video/quicktime']
where id = 'charts';

do $$
declare p record;
begin
  for p in
    select policyname from pg_policies where schemaname = 'storage' and tablename = 'objects'
  loop
    execute format('drop policy %I on storage.objects', p.policyname);
  end loop;
end $$;

-- avatars/<user id>/..., charts/<user id>/..., charts/posts/<user id>/...
create policy "Own files: read"
  on storage.objects for select to authenticated
  using (
    (bucket_id in ('avatars', 'charts') and (storage.foldername(name))[1] = auth.uid()::text)
    or (bucket_id = 'charts' and (storage.foldername(name))[1] = 'posts'
        and (storage.foldername(name))[2] = auth.uid()::text)
  );

create policy "Own files: add"
  on storage.objects for insert to authenticated
  with check (
    (bucket_id in ('avatars', 'charts') and (storage.foldername(name))[1] = auth.uid()::text)
    or (bucket_id = 'charts' and (storage.foldername(name))[1] = 'posts'
        and (storage.foldername(name))[2] = auth.uid()::text)
  );

create policy "Own files: delete"
  on storage.objects for delete to authenticated
  using (
    (bucket_id in ('avatars', 'charts') and (storage.foldername(name))[1] = auth.uid()::text)
    or (bucket_id = 'charts' and (storage.foldername(name))[1] = 'posts'
        and (storage.foldername(name))[2] = auth.uid()::text)
  );

commit;
