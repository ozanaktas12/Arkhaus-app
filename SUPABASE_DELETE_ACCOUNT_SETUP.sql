-- =====================================================
-- SUPABASE: HESAP SİLME AYARLARI
-- =====================================================
-- Bu SQL kodlarını Supabase Dashboard'da çalıştır:
-- 1. Supabase Dashboard → SQL Editor
-- 2. New Query
-- 3. Aşağıdaki kodu yapıştır ve "Run" bas
-- =====================================================

-- 1️⃣ Profiles tablosuna DELETE yetkisi ekle
-- (RLS Policy - Kullanıcılar sadece kendi profillerini silebilir)

DROP POLICY IF EXISTS "Users can delete their own profile" ON profiles;

CREATE POLICY "Users can delete their own profile"
ON profiles
FOR DELETE
USING (auth.uid() = id);


-- 2️⃣ (OPSİYONEL) Soft Delete için "deleted_at" kolonu ekle
-- Bu yöntemle kullanıcı verilerini kalıcı olarak silmek yerine "silinmiş" olarak işaretlersin

-- ALTER TABLE profiles ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMP WITH TIME ZONE;

-- CREATE OR REPLACE FUNCTION soft_delete_profile()
-- RETURNS TRIGGER AS $$
-- BEGIN
--   UPDATE profiles 
--   SET deleted_at = NOW()
--   WHERE id = OLD.id;
--   RETURN NULL; -- Prevent actual deletion
-- END;
-- $$ LANGUAGE plpgsql;

-- DROP TRIGGER IF EXISTS soft_delete_profile_trigger ON profiles;
-- CREATE TRIGGER soft_delete_profile_trigger
-- BEFORE DELETE ON profiles
-- FOR EACH ROW
-- EXECUTE FUNCTION soft_delete_profile();


-- 3️⃣ Auth User Silme İçin Edge Function (Gerekli!)
-- NOT: Auth.users tablosundan silme için SERVICE_ROLE_KEY gerekliyor
-- Bu işlem güvenlik nedeniyle client tarafında YAPILAMAZ!

-- Çözüm Seçenekleri:
-- A) Supabase Edge Function oluştur (önerilen)
-- B) Admin panelinden manuel sil
-- C) Soft delete kullan (yukarıdaki kodu aç)

-- =====================================================
-- EDGE FUNCTION OLUŞTURMA (Supabase Dashboard)
-- =====================================================
-- 1. Supabase Dashboard → Edge Functions
-- 2. New Function: "delete-user"
-- 3. Aşağıdaki kodu yapıştır:
-- =====================================================

/*
import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

serve(async (req) => {
  try {
    // Get the authorization header
    const authHeader = req.headers.get('Authorization')
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'No authorization header' }), {
        status: 401,
        headers: { 'Content-Type': 'application/json' },
      })
    }

    // Create a Supabase client with the user's token
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_ANON_KEY') ?? '',
      { global: { headers: { Authorization: authHeader } } }
    )

    // Get the user
    const { data: { user }, error: userError } = await supabaseClient.auth.getUser()
    if (userError || !user) {
      return new Response(JSON.stringify({ error: 'Unauthorized' }), {
        status: 401,
        headers: { 'Content-Type': 'application/json' },
      })
    }

    // Create admin client
    const supabaseAdmin = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    )

    // Delete user's profile first
    await supabaseAdmin
      .from('profiles')
      .delete()
      .eq('id', user.id)

    // Delete the user from auth.users
    const { error: deleteError } = await supabaseAdmin.auth.admin.deleteUser(user.id)
    
    if (deleteError) {
      return new Response(JSON.stringify({ error: deleteError.message }), {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      })
    }

    return new Response(JSON.stringify({ message: 'User deleted successfully' }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    })
  } catch (error) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    })
  }
})
*/

-- =====================================================
-- SWIFT KODUNDA DEĞİŞİKLİK (Edge Function kullanıyorsan)
-- =====================================================
-- SupabaseManager.swift dosyasında deleteAccount() fonksiyonunu güncelle:
-- 
-- func deleteAccount() async throws {
--     guard let userId = client.auth.currentUser?.id else {
--         throw URLError(.userAuthenticationRequired)
--     }
--     
--     // Call edge function to delete user
--     let response = try await client.functions.invoke(
--         "delete-user",
--         options: FunctionInvokeOptions(
--             headers: ["Authorization": "Bearer \(client.auth.session?.accessToken ?? "")"],
--             body: nil
--         )
--     )
--     
--     // Sign out locally
--     try await client.auth.signOut()
--     await MainActor.run {
--         self.session = nil
--         self.isAuthenticated = false
--         self.clearCachedProfile()
--     }
-- }

-- =====================================================
-- BASIT ÇÖZÜM: Sadece Sign Out (Önerilen)
-- =====================================================
-- Eğer Edge Function kurmak istemiyorsan:
-- 1. Kullanıcıyı sign out yap (mevcut kod)
-- 2. Admin panelinden manuel sil
-- 3. Veya soft delete kullan
-- =====================================================

-- Son olarak, DELETE yetkisini doğrula:
SELECT * FROM pg_policies WHERE tablename = 'profiles' AND cmd = 'DELETE';

