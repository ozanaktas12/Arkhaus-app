-- Etkinlik: herkese onaylı katılımcı sayısını gösterme (isim yok)
-- Supabase SQL Editor'da çalıştırın.

ALTER TABLE public.events
  ADD COLUMN IF NOT EXISTS show_public_attendee_count boolean NOT NULL DEFAULT false;

-- RLS'i aşmadan sadece sayı döner (isim listesi yok)
CREATE OR REPLACE FUNCTION public.event_approved_count(p_event_id uuid)
RETURNS TABLE(approved_count integer)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT count(*)::integer AS approved_count
  FROM public.event_registrations
  WHERE event_id = p_event_id AND status = 'approved';
$$;

GRANT EXECUTE ON FUNCTION public.event_approved_count(uuid) TO anon;
GRANT EXECUTE ON FUNCTION public.event_approved_count(uuid) TO authenticated;

SELECT pg_notify('pgrst', 'reload schema');
