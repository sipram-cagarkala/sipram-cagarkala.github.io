-- SI PRAM: penyimpanan gambar opsional untuk Kabar Terbaru.
-- Jalankan sekali melalui Supabase Dashboard > SQL Editor.

alter table public.announcements
  add column if not exists image_url text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pengumuman', 'pengumuman', true, 1048576, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Public can view announcement images" on storage.objects;
create policy "Public can view announcement images"
on storage.objects for select
using (bucket_id = 'pengumuman');

drop policy if exists "Admins can upload announcement images" on storage.objects;
create policy "Admins can upload announcement images"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'pengumuman'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('admin', 'admin_utama')
      and p.is_active = true
  )
);

drop policy if exists "Admins can update announcement images" on storage.objects;
create policy "Admins can update announcement images"
on storage.objects for update to authenticated
using (
  bucket_id = 'pengumuman'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('admin', 'admin_utama')
      and p.is_active = true
  )
)
with check (
  bucket_id = 'pengumuman'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('admin', 'admin_utama')
      and p.is_active = true
  )
);

drop policy if exists "Admins can delete announcement images" on storage.objects;
create policy "Admins can delete announcement images"
on storage.objects for delete to authenticated
using (
  bucket_id = 'pengumuman'
  and (storage.foldername(name))[1] = auth.uid()::text
  and exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('admin', 'admin_utama')
      and p.is_active = true
  )
);
