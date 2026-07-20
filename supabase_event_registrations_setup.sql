-- ======================================================
-- Etkinlik QR Katılım Sistemi - Supabase SQL Kurulumu
-- ======================================================
-- Bu dosyayı Supabase SQL Editor'da çalıştırın
-- event_registrations tablosu: Kullanıcılar etkinliklere katılım talebi oluşturur,
-- admin QR okutarak veya manuel listeden kabul/red eder.
-- ======================================================

-- ======================================================
-- 1) EVENT_REGISTRATIONS TABLOSU
-- ======================================================
create table if not exists public.event_registrations (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null check (status in ('pending', 'approved', 'rejected')) default 'pending',
  qr_token text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (event_id, user_id)
);

-- İndeksler
create index if not exists idx_er_event on public.event_registrations (event_id);
create index if not exists idx_er_user on public.event_registrations (user_id);
create index if not exists idx_er_status on public.event_registrations (status);
create index if not exists idx_er_event_user on public.event_registrations (event_id, user_id);

-- ======================================================
-- 2) TRIGGER: updated_at otomatik güncelleme
-- ======================================================
create or replace function public.update_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists trg_er_update_at on public.event_registrations;
create trigger trg_er_update_at
before update on public.event_registrations
for each row execute function public.update_updated_at();

-- ======================================================
-- 3) RLS POLICIES
-- ======================================================
alter table public.event_registrations enable row level security;

-- Kullanıcı kendi kaydını ekleyebilir (INSERT, user_id = auth.uid())
create policy "er_insert_own"
on public.event_registrations
for insert
to authenticated
with check (user_id = auth.uid());

-- Kullanıcı kendi kayıtlarını okuyabilir
create policy "er_select_own"
on public.event_registrations
for select
to authenticated
using (user_id = auth.uid());

-- Admin tüm kayıtları okuyabilir (event_id ile filtreleme yapılacak)
create policy "er_select_admin"
on public.event_registrations
for select
to authenticated
using (public.is_admin());

-- Admin status güncelleyebilir (approve/reject)
create policy "er_update_admin"
on public.event_registrations
for update
to authenticated
using (public.is_admin())
with check (public.is_admin());

-- ======================================================
-- 4) PostgREST schema cache yenile
-- ======================================================
select pg_notify('pgrst', 'reload schema');

-- ======================================================
-- KURULUM TAMAMLANDI
-- ======================================================
-- event_registrations tablosu ve politikalar oluşturuldu.
-- QR token: INSERT sırasında uygulama tarafından gönderilir (örn. gen_random_uuid()::text veya kısa random string).
-- ======================================================
