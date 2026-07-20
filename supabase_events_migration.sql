-- ======================================================
-- events tablosu migration: subtitle ve ends_at
-- ======================================================
-- Supabase SQL Editor'da çalıştırın (events tablosu zaten varsa)
-- Bu kolonlar yoksa eklenir; varsa hata vermez (IF NOT EXISTS benzeri yok, 
-- bu yüzden ilk kez çalıştırın).
-- ======================================================

-- subtitle kolonu (varsa skip et - PostgreSQL'de ADD COLUMN IF NOT EXISTS 9.6+)
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS subtitle text;

-- ends_at kolonu
ALTER TABLE public.events ADD COLUMN IF NOT EXISTS ends_at timestamptz;

-- Schema cache yenile
SELECT pg_notify('pgrst', 'reload schema');
