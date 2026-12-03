-- SI PRAM: nama ambalan resmi dan apresiasi prestasi manual
-- Jalankan sekali melalui Supabase Dashboard > SQL Editor.

-- Normalisasi nama ambalan pada apresiasi sertifikat yang sudah tercatat.
update public.member_appreciations
set ambalan = case
  when lower(coalesce(ambalan,'')) like '%putri%' or lower(coalesce(ambalan,'')) like '%cempaka%' then 'Cempaka Larang'
  when lower(coalesce(ambalan,'')) like '%putra%' or lower(coalesce(ambalan,'')) like '%sanca%' then 'Sanca Rangga Nurgaha'
  else ambalan
end;

-- Pastikan sertifikat yang diterbitkan berikutnya menyimpan nama ambalan resmi.
create or replace function public.create_member_appreciation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.member_appreciations (certificate_id,participant_name,ambalan,achievement,issued_at)
  select new.id,coalesce(p.full_name,'Anggota Pramuka'),
    case
      when lower(coalesce(p.ambalan,'')) like '%putri%' or lower(coalesce(p.ambalan,'')) like '%cempaka%' then 'Cempaka Larang'
      when lower(coalesce(p.ambalan,'')) like '%putra%' or lower(coalesce(p.ambalan,'')) like '%sanca%' then 'Sanca Rangga Nurgaha'
      else p.ambalan
    end,
    case new.type
      when 'sku_bantara' then 'SKU Bantara'
      when 'sku_laksana' then 'SKU Laksana'
      when 'skk' then 'Syarat Kecakapan Khusus (SKK)'
      else 'Sertifikat Kepramukaan'
    end,
    coalesce(new.issued_at,new.created_at,now())
  from public.participants p where p.id=new.participant_id
  on conflict (certificate_id) do nothing;
  return new;
end;
$$;

create table if not exists public.manual_appreciations (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  participant_name text not null,
  ambalan text,
  achievement text not null,
  description text,
  achieved_at date not null,
  is_published boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists manual_appreciations_public_idx
  on public.manual_appreciations (is_published, achieved_at desc);

alter table public.manual_appreciations enable row level security;
grant select on public.manual_appreciations to anon, authenticated;
grant insert, update, delete on public.manual_appreciations to authenticated;

drop policy if exists "Public can read published manual appreciations" on public.manual_appreciations;
create policy "Public can read published manual appreciations"
on public.manual_appreciations for select to anon, authenticated
using (is_published = true);

drop policy if exists "Admin Utama can read all manual appreciations" on public.manual_appreciations;
create policy "Admin Utama can read all manual appreciations"
on public.manual_appreciations for select to authenticated
using (exists (select 1 from public.profiles p where p.id=auth.uid() and p.role='admin_utama' and p.is_active=true));

drop policy if exists "Admin Utama can insert manual appreciations" on public.manual_appreciations;
create policy "Admin Utama can insert manual appreciations"
on public.manual_appreciations for insert to authenticated
with check (exists (select 1 from public.profiles p where p.id=auth.uid() and p.role='admin_utama' and p.is_active=true));

drop policy if exists "Admin Utama can update manual appreciations" on public.manual_appreciations;
create policy "Admin Utama can update manual appreciations"
on public.manual_appreciations for update to authenticated
using (exists (select 1 from public.profiles p where p.id=auth.uid() and p.role='admin_utama' and p.is_active=true))
with check (exists (select 1 from public.profiles p where p.id=auth.uid() and p.role='admin_utama' and p.is_active=true));

drop policy if exists "Admin Utama can delete manual appreciations" on public.manual_appreciations;
create policy "Admin Utama can delete manual appreciations"
on public.manual_appreciations for delete to authenticated
using (exists (select 1 from public.profiles p where p.id=auth.uid() and p.role='admin_utama' and p.is_active=true));
