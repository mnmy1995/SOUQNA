-- Create a PRIVATE bucket named ad-images in Supabase Storage dashboard first.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('ad-images','ad-images',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;

-- Expected object path: <authenticated-user-uuid>/<random-file-name>
create policy "users upload own ad images" on storage.objects
for insert to authenticated with check(bucket_id='ad-images' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "owners read own ad images" on storage.objects
for select to authenticated using(bucket_id='ad-images' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "owners delete own ad images" on storage.objects
for delete to authenticated using(bucket_id='ad-images' and (storage.foldername(name))[1]=auth.uid()::text);
