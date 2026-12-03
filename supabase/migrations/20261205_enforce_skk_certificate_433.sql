-- SI PRAM: tegakkan standar penerbitan sertifikat SKK 4-3-3 di sisi basis data.
-- Standar: minimal 4 TKK Purwa, 3 TKK Madya, dan 3 TKK Utama.
-- Trigger ini melengkapi RPC issue_certificate_atomic tanpa mengubah mekanisme nomor
-- sertifikat, QR token, audit log, atau penerbitan SKU yang sudah berjalan.

create or replace function public.validate_skk_certificate_433()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_purwa integer := 0;
  v_madya integer := 0;
  v_utama integer := 0;
begin
  if new.type::text <> 'skk' then
    return new;
  end if;

  select
    count(distinct lower(btrim(s.tkk_name))) filter (where s.level::text = 'purwa'),
    count(distinct lower(btrim(s.tkk_name))) filter (where s.level::text = 'madya'),
    count(distinct lower(btrim(s.tkk_name))) filter (where s.level::text = 'utama')
  into v_purwa, v_madya, v_utama
  from public.skk_tkk s
  where s.participant_id = new.participant_id
    and nullif(btrim(s.tkk_name), '') is not null;

  if v_purwa < 4 or v_madya < 3 or v_utama < 3 then
    raise exception
      'Sertifikat SKK belum memenuhi ketentuan 4-3-3. Purwa: %/4, Madya: %/3, Utama: %/3.',
      v_purwa, v_madya, v_utama
      using errcode = '23514';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_validate_skk_certificate_433 on public.certificates;

create trigger trg_validate_skk_certificate_433
before insert on public.certificates
for each row
execute function public.validate_skk_certificate_433();
