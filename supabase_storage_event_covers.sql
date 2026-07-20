-- event-covers bucket için Storage RLS (kapak yükleme / okuma)
-- 1) Dashboard > Storage: "event-covers" adında bucket oluşturun, mümkünse "Public bucket" açın.
-- 2) Bu dosyayı SQL Editor'da çalıştırın.

-- Mevcut politikaları güncelliyorsanız önce kaldırın (isim çakışırsa)
DROP POLICY IF EXISTS "event_covers_select_public" ON storage.objects;
DROP POLICY IF EXISTS "event_covers_insert_authenticated" ON storage.objects;
DROP POLICY IF EXISTS "event_covers_update_authenticated" ON storage.objects;
DROP POLICY IF EXISTS "event_covers_delete_authenticated" ON storage.objects;

-- Herkes okuyabilsin (public URL ile liste/detayda görünsün)
CREATE POLICY "event_covers_select_public"
  ON storage.objects FOR SELECT
  TO public
  USING (bucket_id = 'event-covers');

-- Giriş yapmış kullanıcılar yükleyebilsin (admin uygulaması)
CREATE POLICY "event_covers_insert_authenticated"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (bucket_id = 'event-covers');

-- İsteğe bağlı: sil/güncelle (etkinlik silinirken kapak temizliği)
CREATE POLICY "event_covers_update_authenticated"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (bucket_id = 'event-covers')
  WITH CHECK (bucket_id = 'event-covers');

CREATE POLICY "event_covers_delete_authenticated"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (bucket_id = 'event-covers');
