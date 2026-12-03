-- Arsip Angkatan SI PRAM
alter table public.participants
  add column if not exists is_archived boolean not null default false,
  add column if not exists archived_at timestamptz,
  add column if not exists archived_by uuid references auth.users(id) on delete set null;

create index if not exists participants_active_cohort_idx
  on public.participants (cohort_year)
  where is_archived = false;

create index if not exists participants_archived_cohort_idx
  on public.participants (cohort_year)
  where is_archived = true;

create or replace function public.archive_participant_cohort(p_cohort_year integer)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_role text;
  v_count integer;
begin
  select role into v_role
  from public.profiles
  where id = auth.uid() and is_active = true;

  if coalesce(v_role, '') not in ('admin', 'admin_utama') then
    raise exception 'Hanya Admin dan Admin Utama yang dapat mengarsipkan angkatan.';
  end if;

  update public.participants
  set is_archived = true,
      archived_at = now(),
      archived_by = auth.uid()
  where cohort_year = p_cohort_year
    and is_archived = false;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

create or replace function public.restore_participant_cohort(p_cohort_year integer)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_role text;
  v_count integer;
begin
  select role into v_role
  from public.profiles
  where id = auth.uid() and is_active = true;

  if coalesce(v_role, '') not in ('admin', 'admin_utama') then
    raise exception 'Hanya Admin dan Admin Utama yang dapat memulihkan angkatan.';
  end if;

  update public.participants
  set is_archived = false,
      archived_at = null,
      archived_by = null
  where cohort_year = p_cohort_year
    and is_archived = true;

  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.archive_participant_cohort(integer) from public;
revoke all on function public.restore_participant_cohort(integer) from public;
grant execute on function public.archive_participant_cohort(integer) to authenticated;
grant execute on function public.restore_participant_cohort(integer) to authenticated;

-- Menjaga agar peserta arsip tidak menerima penilaian atau sertifikat baru.
create or replace function public.reject_archived_participant_activity()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if exists (
    select 1
    from public.participants
    where id = new.participant_id
      and is_archived = true
  ) then
    raise exception 'Peserta sudah diarsipkan. Pulihkan angkatan terlebih dahulu untuk menambah penilaian atau sertifikat.';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_sku_assessments_reject_archived on public.sku_assessments;
create trigger trg_sku_assessments_reject_archived
before insert or update of participant_id on public.sku_assessments
for each row execute function public.reject_archived_participant_activity();

drop trigger if exists trg_skk_tkk_reject_archived on public.skk_tkk;
create trigger trg_skk_tkk_reject_archived
before insert or update of participant_id on public.skk_tkk
for each row execute function public.reject_archived_participant_activity();

drop trigger if exists trg_certificates_reject_archived on public.certificates;
create trigger trg_certificates_reject_archived
before insert or update of participant_id on public.certificates
for each row execute function public.reject_archived_participant_activity();
