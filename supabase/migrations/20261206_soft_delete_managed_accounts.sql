-- Arsip lunak akun Admin/Admin Utama yang dihapus dari Daftar Akun.
-- Profil dan data historis tetap dipertahankan; akun ditandai nonaktif oleh Edge Function.

CREATE TABLE IF NOT EXISTS public.account_deletions (
  user_id uuid PRIMARY KEY
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  deleted_by uuid NOT NULL
    REFERENCES auth.users(id) ON DELETE RESTRICT,
  deleted_at timestamptz NOT NULL DEFAULT now(),
  reason text NOT NULL DEFAULT 'Dihapus oleh Admin Utama'
);

ALTER TABLE public.account_deletions ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.account_deletions FROM anon, authenticated;
GRANT ALL ON TABLE public.account_deletions TO service_role;
