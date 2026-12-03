-- SI PRAM: apresiasi otomatis setelah sertifikat diterbitkan
-- Jalankan sekali melalui Supabase Dashboard > SQL Editor.

create table if not exists public.member_appreciations (
  id uuid primary key default gen_random_uuid(),
  certificate_id uuid not null unique references public.certificates(id) on delete cascade,
  participant_name text not null,
  ambalan text,
  achievement text not null,
  issued_at timestamptz not null default now(),
  is_published boolean not null default true,
  created_at timestamptz not null default now()
);

create index if not exists member_appreciations_public_idx
  on public.member_appreciations (is_published, issued_at desc);

alter table public.member_appreciations enable row level security;
grant select on public.member_appreciations to anon, authenticated;
grant update (is_published) on public.member_appreciations to authenticated;

drop policy if exists "Public can read published appreciations" on public.member_appreciations;
create policy "Public can read published appreciations"
on public.member_appreciations for select
to anon, authenticated
using (is_published = true);

drop policy if exists "Admin Utama can read all appreciations" on public.member_appreciations;
create policy "Admin Utama can read all appreciations"
on public.member_appreciations for select
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin_utama'
      and p.is_active = true
  )
);

drop policy if exists "Admin Utama can moderate appreciations" on public.member_appreciations;
create policy "Admin Utama can moderate appreciations"
on public.member_appreciations for update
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

create or replace function public.create_member_appreciation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.member_appreciations (
    certificate_id,
    participant_name,
    ambalan,
    achievement,
    issued_at
  )
  select
    new.id,
    coalesce(p.full_name, 'Anggota Pramuka'),
    p.ambalan,
    case new.type
      when 'sku_bantara' then 'SKU Bantara'
      when 'sku_laksana' then 'SKU Laksana'
      when 'skk' then 'Syarat Kecakapan Khusus (SKK)'
      else 'Sertifikat Kepramukaan'
    end,
    coalesce(new.issued_at, new.created_at, now())
  from public.participants p
  where p.id = new.participant_id
  on conflict (certificate_id) do nothing;

  return new;
end;
$$;

drop trigger if exists certificates_create_member_appreciation on public.certificates;
create trigger certificates_create_member_appreciation
after insert on public.certificates
for each row execute function public.create_member_appreciation();

-- Isi apresiasi untuk sertifikat yang sudah terbit sebelum fitur ini diaktifkan.
insert into public.member_appreciations (
  certificate_id,
  participant_name,
  ambalan,
  achievement,
  issued_at
)
select
  c.id,
  coalesce(p.full_name, 'Anggota Pramuka'),
  p.ambalan,
  case c.type
    when 'sku_bantara' then 'SKU Bantara'
    when 'sku_laksana' then 'SKU Laksana'
    when 'skk' then 'Syarat Kecakapan Khusus (SKK)'
    else 'Sertifikat Kepramukaan'
  end,
  coalesce(c.issued_at, c.created_at, now())
from public.certificates c
join public.participants p on p.id = c.participant_id
on conflict (certificate_id) do nothing;
