-- ======================================================
-- Oylama ve Duyuru Sistemi - Supabase SQL Kurulumu
-- ======================================================
-- Bu dosyayı Supabase SQL Editor'da çalıştırın
-- Tüm tabloları sıfırdan oluşturur
-- Eski kodlarla uyumlu (storage policies, events vb.)
-- ======================================================

-- ======================================================
-- 0) Uzantılar
-- ======================================================
create extension if not exists "pgcrypto";
create extension if not exists "uuid-ossp";

-- ======================================================
-- 1) Eski Tabloları ve İlişkili Nesneleri Temizle
-- ======================================================
-- Önce bağımlılıkları kaldıralım (storage policies hariç)
-- poll_votes tablosu için policy'leri sadece tablo varsa kaldır
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'poll_votes') then
    drop policy if exists "pv_select_after_vote" on public.poll_votes;
    drop policy if exists "pv_insert_auth" on public.poll_votes;
    drop policy if exists "pv_update_owner" on public.poll_votes;
    drop policy if exists "pv_delete_owner" on public.poll_votes;
    drop policy if exists "pv_read_all" on public.poll_votes;
    drop trigger if exists trg_pv_set_user on public.poll_votes;
    drop trigger if exists trg_pv_update_at on public.poll_votes;
  end if;
end $$;

-- announcements tablosu için policy'ler (tablo varsa)
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'announcements') then
    drop policy if exists "ann_read_all" on public.announcements;
    drop policy if exists "ann_insert_auth" on public.announcements;
    drop policy if exists "ann_insert_poll_admin" on public.announcements;
    drop policy if exists "ann_owner_update" on public.announcements;
    drop policy if exists "ann_owner_delete" on public.announcements;
    drop policy if exists "announcements_select_all" on public.announcements;
    drop policy if exists "announcements_crud_admin" on public.announcements;
    drop trigger if exists trg_ann_set_created_by on public.announcements;
  end if;
end $$;

-- Function'ları kaldır (is_admin'ı dikkatli kaldıralım - storage policies kullanıyor)
drop function if exists public.has_voted_in_poll(uuid) cascade;
drop function if exists public.set_vote_user_id() cascade;
drop function if exists public.update_updated_at() cascade;
drop function if exists public.set_created_by() cascade;

-- is_admin fonksiyonlarını kaldır (yeniden oluşturacağız)
drop function if exists public.is_admin() cascade;
drop function if exists public.is_admin(uuid) cascade;

-- Tabloları kaldır (CASCADE ile bağımlılıkları da kaldırır)
-- Sadece poll_votes'i kaldır, announcements'i eski kod yönetiyor olabilir
drop table if exists public.poll_votes cascade;

-- announcements tablosunu kaldırmıyoruz çünkü eski kodda var
-- Ama yapısını kontrol edip güncelliyoruz
do $$
begin
  -- Eğer announcements tablosu varsa ve kind kolonu yoksa ekle
  if exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'announcements') then
    -- kind kolonu yoksa ekle
    if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'announcements' and column_name = 'kind') then
      alter table public.announcements add column kind text check (kind in ('standard','poll')) default 'standard';
      -- Mevcut kayıtları standard olarak işaretle
      update public.announcements set kind = 'standard' where kind is null;
      alter table public.announcements alter column kind set not null;
    end if;
    
    -- summary kolonu yoksa ekle (body yerine veya body'yi summary'ye dönüştür)
    if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'announcements' and column_name = 'summary') then
      -- Eğer body varsa, onu summary'ye kopyala
      if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'announcements' and column_name = 'body') then
        alter table public.announcements add column summary text;
        update public.announcements set summary = body where summary is null;
      else
        alter table public.announcements add column summary text;
      end if;
    end if;
    
    -- options kolonu yoksa ekle (poll için)
    if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'announcements' and column_name = 'options') then
      alter table public.announcements add column options jsonb;
    end if;
    
    -- created_by kolonunu auth.users'a referans verecek şekilde güncelle (eğer profiles'e referans veriyorsa)
    -- Bu işlem biraz riskli, o yüzden sadece constraint yoksa ekliyoruz
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'announcements' and column_name = 'created_by') then
      -- Foreign key constraint'i kontrol et ve gerekirse değiştir
      if exists (
        select 1 from information_schema.table_constraints tc
        join information_schema.key_column_usage kcu on tc.constraint_name = kcu.constraint_name
        where tc.table_schema = 'public' and tc.table_name = 'announcements' 
        and kcu.column_name = 'created_by' and tc.constraint_type = 'FOREIGN KEY'
      ) then
        -- Foreign key var, değiştirmiyoruz
        null;
      else
        -- Foreign key yok, auth.users'a ekle
        alter table public.announcements 
        add constraint announcements_created_by_fkey 
        foreign key (created_by) references auth.users(id) on delete set null;
      end if;
    end if;
  else
    -- announcements tablosu yoksa oluştur
    create table public.announcements (
      id uuid primary key default gen_random_uuid(),
      kind text not null check (kind in ('standard','poll')) default 'standard',
      title text not null,
      summary text,
      options jsonb,
      created_by uuid references auth.users(id) on delete set null,
      created_at timestamptz not null default now()
    );
  end if;
end $$;

-- ======================================================
-- 2) POLL_VOTES TABLOSU (YENİ)
-- ======================================================
create table if not exists public.poll_votes (
  id uuid primary key default gen_random_uuid(),
  announcement_id uuid not null references public.announcements(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  option_index int not null check (option_index >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (announcement_id, user_id)         -- Her kullanıcı bir ankete sadece bir oy verebilir
);

-- İndeksler
create index if not exists idx_pv_ann on public.poll_votes (announcement_id);
create index if not exists idx_pv_user on public.poll_votes (user_id);
create index if not exists idx_pv_ann_user on public.poll_votes (announcement_id, user_id);

-- announcements tablosu için indeksler (yoksa ekle)
create index if not exists idx_ann_created_at on public.announcements (created_at desc);
create index if not exists idx_ann_kind on public.announcements (kind);
create index if not exists idx_ann_created_by on public.announcements (created_by);

-- ======================================================
-- 3) HELPER FUNCTIONS
-- ======================================================

-- Function: Kullanıcının admin olup olmadığını kontrol et
-- İki versiyon: parametresiz (auth.uid() kullanır) ve parametreli (uid alır)
-- Storage policies parametreli versiyonu kullanıyor: is_admin(auth.uid())

-- Parametresiz versiyon (auth.uid() kullanır)
create or replace function public.is_admin()
returns boolean language plpgsql security definer stable as $$
declare
  user_role text;
begin
  select role into user_role
  from public.profiles
  where id = auth.uid();
  
  return coalesce(user_role = 'admin', false);
end $$;

-- Parametreli versiyon (storage policies için)
create or replace function public.is_admin(uid uuid)
returns boolean language sql stable security definer as $$
  select exists(
    select 1 from public.profiles p
    where p.id = uid and p.role = 'admin'
  );
$$;

-- Function: Kullanıcının bir ankete oy verip vermediğini kontrol et
-- SECURITY DEFINER ile RLS'i bypass eder (recursive sorunu önler)
create or replace function public.has_voted_in_poll(poll_announcement_id uuid)
returns boolean language plpgsql security definer volatile as $$
declare
  vote_exists boolean;
begin
  -- SECURITY DEFINER ile function sahibi (postgres) olarak çalışır
  -- Bu sayede RLS policy'leri bypass edilir ve recursive sorun çözülür
  select exists (
    select 1
    from public.poll_votes
    where announcement_id = poll_announcement_id
      and user_id = auth.uid()
  ) into vote_exists;
  
  return vote_exists;
end $$;

-- ======================================================
-- 4) TRIGGERS
-- ======================================================

create or replace function public.set_created_by()
returns trigger language plpgsql as $$
begin
  if new.created_by is null then
    new.created_by := auth.uid();
  end if;
  return new;
end $$;

drop trigger if exists trg_ann_set_created_by on public.announcements;
create trigger trg_ann_set_created_by
before insert on public.announcements
for each row execute function public.set_created_by();

-- Trigger: poll_votes.user_id ve timestamp'leri otomatik ayarla
create or replace function public.set_vote_user_id()
returns trigger language plpgsql security definer as $$
begin
  -- user_id'yi her zaman auth.uid() ile ayarla (güvenlik için)
  new.user_id := auth.uid();
  
  -- Timestamp'leri işleme
  if TG_OP = 'INSERT' then
    -- INSERT için: created_at ve updated_at'i ayarla
    if new.created_at is null then
      new.created_at := now();
    end if;
    new.updated_at := now();
  elsif TG_OP = 'UPDATE' then
    -- UPDATE için: sadece updated_at'i güncelle, created_at'i koru
    new.updated_at := now();
  end if;
  
  return new;
end $$;

drop trigger if exists trg_pv_set_user on public.poll_votes;
create trigger trg_pv_set_user
before insert or update on public.poll_votes
for each row execute function public.set_vote_user_id();

-- ======================================================
-- 5) RLS POLICIES - ANNOUNCEMENTS
-- ======================================================
alter table public.announcements enable row level security;

-- Eski policy'leri temizle (varsa)
drop policy if exists "ann_read_all" on public.announcements;
drop policy if exists "ann_insert_auth" on public.announcements;
drop policy if exists "ann_insert_poll_admin" on public.announcements;
drop policy if exists "ann_owner_update" on public.announcements;
drop policy if exists "ann_owner_delete" on public.announcements;

-- Okuma: Herkes görebilir (eski kodla uyumlu)
-- Eğer eski "announcements_select_all" policy'si varsa, onu koruyoruz
-- Yoksa yeni policy oluşturuyoruz
do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='announcements' and policyname='announcements_select_all'
  ) then
    create policy "ann_read_all"
    on public.announcements
    for select
    to public
    using (true);
  end if;
end $$;

-- Ekleme: Standard duyurular için authenticated kullanıcılar
create policy "ann_insert_auth"
on public.announcements
for insert
to authenticated
with check (kind = 'standard');

-- Ekleme: Oylama (poll) için sadece admin'ler
create policy "ann_insert_poll_admin"
on public.announcements
for insert
to authenticated
with check (kind = 'poll' AND public.is_admin());

-- Güncelleme: Sadece sahibi (eski "announcements_crud_admin" ile çakışabilir)
-- Eğer eski policy varsa, onu koruyoruz ama yeni policy'yi de ekliyoruz
-- Admin'ler her şeyi güncelleyebilir, sahipler sadece kendi duyurularını
do $$
begin
  -- Önce sahip kontrolü policy'sini ekle
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='announcements' and policyname='ann_owner_update'
  ) then
    create policy "ann_owner_update"
    on public.announcements
    for update
    to authenticated
    using (created_by = auth.uid())
    with check (created_by = auth.uid());
  end if;
  
  -- Eğer eski "announcements_crud_admin" policy'si varsa, onu koruyoruz
  -- Bu policy admin'lere tüm CRUD işlemlerine izin veriyor
end $$;

-- Silme: Sadece sahibi
create policy "ann_owner_delete"
on public.announcements
for delete
to authenticated
using (created_by = auth.uid());

-- ======================================================
-- 6) RLS POLICIES - POLL_VOTES
-- ======================================================
alter table public.poll_votes enable row level security;

-- Okuma: Sadece oy veren kullanıcılar oyları görebilir (sonuçlar gizli)
create policy "pv_select_after_vote"
on public.poll_votes
for select
to authenticated
using (public.has_voted_in_poll(announcement_id));

-- Ekleme (oy atma): Authenticated kullanıcılar
create policy "pv_insert_auth"
on public.poll_votes
for insert
to authenticated
with check (user_id = auth.uid());

-- Güncelleme (oy değiştirme): Kendi oyunu güncelleyebilir
create policy "pv_update_owner"
on public.poll_votes
for update
to authenticated
using (user_id = auth.uid())
with check (user_id = auth.uid());

-- Silme: Kendi oyunu silebilir
create policy "pv_delete_owner"
on public.poll_votes
for delete
to authenticated
using (user_id = auth.uid());

-- ======================================================
-- 7) PostgREST schema cache yenile
-- ======================================================
select pg_notify('pgrst', 'reload schema');

-- ======================================================
-- KURULUM TAMAMLANDI
-- ======================================================
-- Tablolar ve politikalar başarıyla oluşturuldu!
-- 
-- ÖZET:
-- 1. announcements tablosu: Mevcut tablo korundu, yeni alanlar eklendi (kind, summary, options)
-- 2. poll_votes tablosu: Yeni oluşturuldu
-- 3. RLS politikaları: Eski kodlarla uyumlu
-- 4. Triggers: Otomatik alan güncellemeleri
-- 5. Functions: is_admin() hem parametreli hem parametresiz (storage policies için uyumlu)
-- ======================================================
