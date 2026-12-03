-- Menghubungkan Kabar Terbaru dengan kartu Kegiatan Ambalan di Beranda.
-- Data lama otomatis masuk kategori umum (none), tanpa mengubah isi publikasi.
alter table public.announcements
  add column if not exists homepage_section text not null default 'none';

alter table public.announcements
  drop constraint if exists announcements_homepage_section_check;

alter table public.announcements
  add constraint announcements_homepage_section_check
  check (homepage_section in ('none', 'latihan_rutin', 'kegiatan_lapangan'));

create index if not exists announcements_published_homepage_section_idx
  on public.announcements (homepage_section, published_at desc)
  where is_published = true;
