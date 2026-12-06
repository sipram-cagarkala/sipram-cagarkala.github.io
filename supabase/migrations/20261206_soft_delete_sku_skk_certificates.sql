-- Soft delete sertifikat SKU/SKK khusus Admin Utama.
-- Baris sertifikat tidak dihapus secara fisik agar nomor, apresiasi,
-- penilaian, dan snapshot penanda tangan tetap terjaga.

CREATE TABLE IF NOT EXISTS public.certificate_deletions (
  certificate_id uuid PRIMARY KEY
    REFERENCES public.certificates(id) ON DELETE RESTRICT,
  deleted_by uuid NOT NULL REFERENCES auth.users(id),
  deleted_at timestamptz NOT NULL DEFAULT now(),
  reason text NOT NULL DEFAULT 'Dihapus oleh Admin Utama'
);

ALTER TABLE public.certificate_deletions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS certificate_deletions_staff_read
  ON public.certificate_deletions;

CREATE POLICY certificate_deletions_staff_read
  ON public.certificate_deletions
  FOR SELECT
  TO authenticated
  USING (public.is_active_staff());

GRANT SELECT ON public.certificate_deletions TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.certificate_deletions
  FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.soft_delete_sku_skk_certificate(
  p_certificate_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_certificate public.certificates%ROWTYPE;
BEGIN
  IF v_user_id IS NULL OR NOT public.is_admin_utama() THEN
    RAISE EXCEPTION 'Hanya Admin Utama yang dapat menghapus sertifikat.';
  END IF;

  SELECT *
    INTO v_certificate
    FROM public.certificates
   WHERE id = p_certificate_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sertifikat tidak ditemukan.';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.certificate_deletions
     WHERE certificate_id = p_certificate_id
  ) THEN
    RAISE EXCEPTION 'Sertifikat ini sudah dihapus.';
  END IF;

  IF v_certificate.status <> 'valid' THEN
    RAISE EXCEPTION 'Hanya sertifikat berstatus Valid yang dapat dihapus.';
  END IF;

  UPDATE public.certificates
     SET status = 'dibatalkan',
         cancelled_at = now(),
         cancellation_reason = 'Dihapus oleh Admin Utama'
   WHERE id = p_certificate_id;

  INSERT INTO public.certificate_deletions
    (certificate_id, deleted_by, reason)
  VALUES
    (p_certificate_id, v_user_id, 'Dihapus oleh Admin Utama');

  RETURN jsonb_build_object(
    'success', true,
    'certificate_id', p_certificate_id,
    'certificate_number', v_certificate.certificate_number
  );
END;
$$;

REVOKE ALL ON FUNCTION public.soft_delete_sku_skk_certificate(uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.soft_delete_sku_skk_certificate(uuid)
  TO authenticated;
