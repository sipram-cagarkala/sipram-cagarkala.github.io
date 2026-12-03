-- SI PRAM: Admin dan Admin Utama dapat mengelola publikasi.
-- Jalankan sekali melalui Supabase Dashboard > SQL Editor.

-- Kabar Terbaru / Pengumuman
drop policy if exists "Admins can read all announcements" on public.announcements;
create policy "Admins can read all announcements"
on public.announcements for select to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));

drop policy if exists "Admins can insert announcements" on public.announcements;
create policy "Admins can insert announcements"
on public.announcements for insert to authenticated
with check (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));

drop policy if exists "Admins can update announcements" on public.announcements;
create policy "Admins can update announcements"
on public.announcements for update to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
))
with check (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));

drop policy if exists "Admins can delete announcements" on public.announcements;
create policy "Admins can delete announcements"
on public.announcements for delete to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));

-- Apresiasi Anggota
drop policy if exists "Admins can read all manual appreciations" on public.manual_appreciations;
create policy "Admins can read all manual appreciations"
on public.manual_appreciations for select to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));

drop policy if exists "Admins can insert manual appreciations" on public.manual_appreciations;
create policy "Admins can insert manual appreciations"
on public.manual_appreciations for insert to authenticated
with check (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));

drop policy if exists "Admins can update manual appreciations" on public.manual_appreciations;
create policy "Admins can update manual appreciations"
on public.manual_appreciations for update to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
))
with check (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));

drop policy if exists "Admins can delete manual appreciations" on public.manual_appreciations;
create policy "Admins can delete manual appreciations"
on public.manual_appreciations for delete to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid()
    and p.role in ('admin', 'admin_utama')
    and p.is_active = true
));
