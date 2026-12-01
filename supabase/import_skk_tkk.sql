-- SI PRAM: impor SKK secara atomik dari Excel
-- Jalankan sekali di Supabase SQL Editor.

create or replace function public.import_skk_tkk(p_rows jsonb)
returns integer
language plpgsql
security invoker
set search_path = public
as $$
declare
  item jsonb;
  v_count integer := 0;
  v_participant uuid;
  v_name text;
  v_level public.tkk_level;
  v_notes text;
begin
  if auth.uid() is null then
    raise exception 'Sesi pengguna tidak valid.';
  end if;

  if jsonb_typeof(p_rows) <> 'array' then
    raise exception 'Data impor harus berupa array.';
  end if;

  if jsonb_array_length(p_rows) < 1 or jsonb_array_length(p_rows) > 500 then
    raise exception 'Jumlah baris impor harus 1 sampai 500.';
  end if;

  for item in select value from jsonb_array_elements(p_rows)
  loop
    begin
      v_participant := (item->>'participant_id')::uuid;
    exception when others then
      raise exception 'ID peserta pada data impor tidak valid.';
    end;

    v_name := btrim(coalesce(item->>'tkk_name',''));
    v_level := lower(btrim(coalesce(item->>'level','')))::public.tkk_level;
    v_notes := nullif(btrim(coalesce(item->>'notes','')), '');

    if v_name = '' or length(v_name) > 150 then
      raise exception 'Nama TKK wajib diisi dan maksimal 150 karakter.';
    end if;

    if not exists (select 1 from public.participants p where p.id = v_participant) then
      raise exception 'Peserta tidak ditemukan.';
    end if;

    if exists (
      select 1 from public.skk_tkk s
      where s.participant_id = v_participant
        and lower(btrim(s.tkk_name)) = lower(v_name)
        and s.level = v_level
    ) then
      raise exception 'Duplikasi TKK terdeteksi: % (%).', v_name, v_level;
    end if;

    insert into public.skk_tkk
      (participant_id, tkk_name, level, notes, recorded_by)
    values
      (v_participant, v_name, v_level, v_notes, auth.uid());

    v_count := v_count + 1;
  end loop;

  return v_count;
end;
$$;

grant execute on function public.import_skk_tkk(jsonb) to authenticated;
