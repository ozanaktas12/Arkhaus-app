-- Puan yeniden dengeleme (mevcut projede policies zaten varsa bunu çalıştırın)
-- Tam kurulum için: supabase_points_system.sql
-- Etkinlik onayı +100 | günlük giriş +5 (UTC günde 1) | aktif oturum +15 / 5 dk | günlük oyun +10 (günde 1)

CREATE OR REPLACE FUNCTION public.trg_points_on_event_approved()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  pts integer := 100;
  should_award boolean := false;
BEGIN
  IF TG_OP = 'INSERT' THEN
    should_award := (NEW.status = 'approved');
  ELSIF TG_OP = 'UPDATE' THEN
    should_award := (NEW.status = 'approved' AND (OLD.status IS DISTINCT FROM 'approved'));
  END IF;

  IF should_award THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.points_ledger pl
      WHERE pl.user_id = NEW.user_id
        AND pl.reason = 'event_approved'
        AND (pl.meta->>'registration_id')::uuid = NEW.id
    ) THEN
      INSERT INTO public.points_ledger (user_id, delta, reason, meta)
      VALUES (
        NEW.user_id,
        pts,
        'event_approved',
        jsonb_build_object(
          'registration_id', NEW.id::text,
          'event_id', NEW.event_id::text
        )
      );
      UPDATE public.profiles SET points = COALESCE(points, 0) + pts WHERE id = NEW.user_id;
    END IF;
  END IF;

  RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE OR REPLACE FUNCTION public.claim_points_daily_login()
RETURNS TABLE(ok boolean, points_awarded int, total_points int)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  pts int := 5;
  new_total int;
BEGIN
  IF uid IS NULL THEN
    RETURN QUERY SELECT false, 0, 0;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.points_ledger pl
    WHERE pl.user_id = uid
      AND pl.reason = 'daily_login'
      AND (pl.created_at AT TIME ZONE 'UTC')::date = (now() AT TIME ZONE 'UTC')::date
  ) THEN
    SELECT p.points INTO new_total FROM public.profiles p WHERE p.id = uid;
    RETURN QUERY SELECT false, 0, COALESCE(new_total, 0);
    RETURN;
  END IF;

  INSERT INTO public.points_ledger (user_id, delta, reason, meta)
  VALUES (uid, pts, 'daily_login', jsonb_build_object('day', to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD')));

  UPDATE public.profiles SET points = COALESCE(points, 0) + pts WHERE id = uid RETURNING profiles.points INTO new_total;

  RETURN QUERY SELECT true, pts, COALESCE(new_total, 0);
END;
$$;

GRANT EXECUTE ON FUNCTION public.claim_points_daily_login() TO authenticated;

CREATE OR REPLACE FUNCTION public.claim_points_session()
RETURNS TABLE(ok boolean, points_awarded int, total_points int)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  last_ts timestamptz;
  pts int := 15;
  min_interval interval := interval '5 minutes';
  new_total int;
BEGIN
  IF uid IS NULL THEN
    RETURN QUERY SELECT false, 0, 0;
    RETURN;
  END IF;

  SELECT max(created_at) INTO last_ts
  FROM public.points_ledger
  WHERE user_id = uid AND reason = 'session_active';

  IF last_ts IS NOT NULL AND last_ts > now() - min_interval THEN
    SELECT p.points INTO new_total FROM public.profiles p WHERE p.id = uid;
    RETURN QUERY SELECT false, 0, COALESCE(new_total, 0);
    RETURN;
  END IF;

  INSERT INTO public.points_ledger (user_id, delta, reason, meta)
  VALUES (uid, pts, 'session_active', '{}'::jsonb);

  UPDATE public.profiles SET points = COALESCE(points, 0) + pts WHERE id = uid RETURNING profiles.points INTO new_total;

  RETURN QUERY SELECT true, pts, COALESCE(new_total, 0);
END;
$$;

CREATE OR REPLACE FUNCTION public.claim_points_daily_game()
RETURNS TABLE(ok boolean, points_awarded int, total_points int)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  uid uuid := auth.uid();
  pts int := 10;
  new_total int;
BEGIN
  IF uid IS NULL THEN
    RETURN QUERY SELECT false, 0, 0;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.points_ledger pl
    WHERE pl.user_id = uid
      AND pl.reason = 'daily_game'
      AND (pl.created_at AT TIME ZONE 'UTC')::date = (now() AT TIME ZONE 'UTC')::date
  ) THEN
    SELECT p.points INTO new_total FROM public.profiles p WHERE p.id = uid;
    RETURN QUERY SELECT false, 0, COALESCE(new_total, 0);
    RETURN;
  END IF;

  INSERT INTO public.points_ledger (user_id, delta, reason, meta)
  VALUES (uid, pts, 'daily_game', jsonb_build_object('day', to_char(now() AT TIME ZONE 'UTC', 'YYYY-MM-DD')));

  UPDATE public.profiles SET points = COALESCE(points, 0) + pts WHERE id = uid RETURNING profiles.points INTO new_total;

  RETURN QUERY SELECT true, pts, COALESCE(new_total, 0);
END;
$$;

SELECT pg_notify('pgrst', 'reload schema');
