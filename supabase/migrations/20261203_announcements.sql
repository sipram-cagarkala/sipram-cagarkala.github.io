-- SI PRAM: tabel Kabar Terbaru
-- Jalankan sekali melalui Supabase Dashboard > SQL Editor.
create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 5 and 180),
  content text not null check (char_length(trim(content)) between 10 and 10000),
  category text not null default 'Informasi' check (char_length(trim(category)) between 2 and 40),
  is_published boolean not null default false,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null
);

create index if not exists announcements_publication_idx
  on public.announcements (is_published, published_at desc);

alter table public.announcements enable row level security;

grant select on public.announcements to anon, authenticated;
grant insert, update, delete on public.announcements to authenticated;

drop policy if exists "Public can read published announcements" on public.announcements;
create policy "Public can read published announcements"
on public.announcements for select
to anon, authenticated
using (is_published = true);

drop policy if exists "Admin Utama can read all announcements" on public.announcements;
create policy "Admin Utama can read all announcements"
on public.announcements for select
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin_utama'
      and p.is_active = true
  )
);

drop policy if exists "Admin Utama can insert announcements" on public.announcements;
create policy "Admin Utama can insert announcements"
on public.announcements for insert
to authenticated
with check (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin_utama'
      and p.is_active = true
  )
  and (created_by is null or created_by = auth.uid())
);

drop policy if exists "Admin Utama can update announcements" on public.announcements;
create policy "Admin Utama can update announcements"
on public.announcements for update
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin_utama'
      and p.is_active = true
  )
)
with check (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin_utama'
      and p.is_active = true
  )
);

drop policy if exists "Admin Utama can delete announcements" on public.announcements;
create policy "Admin Utama can delete announcements"
on public.announcements for delete
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin_utama'
      and p.is_active = true
  )
);

create or replace function public.set_announcement_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  if new.is_published and new.published_at is null then
    new.published_at = now();
  end if;
  return new;
end;
$$;

drop trigger if exists announcements_set_updated_at on public.announcements;
create trigger announcements_set_updated_at
before update on public.announcements
for each row execute function public.set_announcement_updated_at();

-- Hak eksekusi fungsi trigger tidak perlu diberikan kepada pengguna aplikasi.
