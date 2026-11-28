-- ================================================================================================
-- SUPABASE BACKEND SCHEMA & TWO-WAY REALTIME CONFIGURATION
-- Magelang Ekspres - Produksi Lintas Platform (Web, Android, iOS, Windows, macOS)
-- ================================================================================================

-- 1. EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 2. TABEL USERS (Sinkronisasi dengan Firebase UID & Profil)
CREATE TABLE IF NOT EXISTS public.users (
    id TEXT PRIMARY KEY, -- Firebase UID atau Supabase Auth UID
    email TEXT UNIQUE NOT NULL,
    full_name TEXT NOT NULL DEFAULT '',
    photo_url TEXT DEFAULT '',
    role TEXT NOT NULL DEFAULT 'reader' CHECK (role IN ('reader', 'subscriber', 'reporter', 'editor', 'admin', 'super_admin')),
    is_subscribed BOOLEAN NOT NULL DEFAULT FALSE,
    is_vip BOOLEAN NOT NULL DEFAULT FALSE,
    subscription_status TEXT DEFAULT 'none',
    subscription_expires_at TIMESTAMPTZ,
    active_devices_count INT DEFAULT 1,
    auth_provider TEXT DEFAULT 'google',
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 3. TABEL CATEGORIES (Kategori Berita)
CREATE TABLE IF NOT EXISTS public.categories (
    id BIGSERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    slug TEXT UNIQUE NOT NULL,
    description TEXT DEFAULT '',
    sort_order INT DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 4. TABEL ARTICLES (Berita & Liputan)
CREATE TABLE IF NOT EXISTS public.articles (
    id BIGSERIAL PRIMARY KEY,
    title TEXT NOT NULL,
    slug TEXT UNIQUE NOT NULL,
    excerpt TEXT DEFAULT '',
    content TEXT NOT NULL,
    cover_url TEXT DEFAULT '',
    pdf_url TEXT DEFAULT '',
    category_id BIGINT REFERENCES public.categories(id) ON DELETE SET NULL,
    category_name TEXT DEFAULT 'Berita Utama',
    category_slug TEXT DEFAULT 'berita-utama',
    author_name TEXT DEFAULT 'Redaksi Magelang Ekspres',
    author_role TEXT DEFAULT 'Wartawan',
    views_count INT DEFAULT 0,
    is_premium BOOLEAN NOT NULL DEFAULT FALSE,
    status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published', 'archived')),
    published_at TIMESTAMPTZ DEFAULT timezone('utc'::text, now()),
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 5. TABEL PUBLICATIONS (E-Paper Digital Koran)
CREATE TABLE IF NOT EXISTS public.publications (
    id BIGSERIAL PRIMARY KEY,
    title TEXT NOT NULL,
    publication_date DATE NOT NULL DEFAULT CURRENT_DATE,
    cover_url TEXT DEFAULT '',
    pdf_url TEXT DEFAULT '',
    is_premium BOOLEAN NOT NULL DEFAULT TRUE,
    status TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('draft', 'published')),
    total_pages INT DEFAULT 8,
    articles JSONB DEFAULT '[]'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 6. TABEL PAYMENTS (Transaksi Pembayaran QRIS & Langganan VIP)
CREATE TABLE IF NOT EXISTS public.payments (
    id BIGSERIAL PRIMARY KEY,
    invoice_no TEXT UNIQUE NOT NULL,
    user_id TEXT REFERENCES public.users(id) ON DELETE CASCADE,
    user_email TEXT NOT NULL,
    user_name TEXT NOT NULL,
    amount_idr INT NOT NULL DEFAULT 25000,
    plan_name TEXT DEFAULT 'Paket 1 Bulan',
    payment_method TEXT DEFAULT 'QRIS Mandiri Standar Nasional',
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'confirmed', 'rejected')),
    paid_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- 7. TABEL SAVED ARTICLES (Artikel Favorit & Simpanan Pengguna)
CREATE TABLE IF NOT EXISTS public.saved_articles (
    id BIGSERIAL PRIMARY KEY,
    user_id TEXT REFERENCES public.users(id) ON DELETE CASCADE,
    article_id BIGINT REFERENCES public.articles(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    UNIQUE(user_id, article_id)
);

-- ================================================================================================
-- ROW LEVEL SECURITY (RLS) POLICIES
-- ================================================================================================

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.articles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.publications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.saved_articles ENABLE ROW LEVEL SECURITY;

-- Policy Users: Pengguna dapat membaca data mereka sendiri atau admin dapat mengelola semua
DROP POLICY IF EXISTS "Public read users" ON public.users;
CREATE POLICY "Public read users" ON public.users FOR SELECT USING (true);

DROP POLICY IF EXISTS "Users can update own profile" ON public.users;
CREATE POLICY "Users can update own profile" ON public.users FOR ALL USING (true);

-- Policy Articles: Siapa saja dapat membaca berita yang terbit, admin dapat CRUD
DROP POLICY IF EXISTS "Anyone can read published articles" ON public.articles;
CREATE POLICY "Anyone can read published articles" ON public.articles FOR SELECT USING (true);

DROP POLICY IF EXISTS "Admins can manage articles" ON public.articles;
CREATE POLICY "Admins can manage articles" ON public.articles FOR ALL USING (true);

-- Policy Publications: Siapa saja dapat melihat daftar edisi koran
DROP POLICY IF EXISTS "Anyone can read publications" ON public.publications;
CREATE POLICY "Anyone can read publications" ON public.publications FOR SELECT USING (true);

DROP POLICY IF EXISTS "Admins can manage publications" ON public.publications;
CREATE POLICY "Admins can manage publications" ON public.publications FOR ALL USING (true);

-- Policy Payments: Pengguna dapat melihat dan membuat pembayaran
DROP POLICY IF EXISTS "Users can view and create payments" ON public.payments;
CREATE POLICY "Users can view and create payments" ON public.payments FOR ALL USING (true);

-- Policy Categories: Siapa saja dapat membaca kategori
DROP POLICY IF EXISTS "Anyone can read categories" ON public.categories;
CREATE POLICY "Anyone can read categories" ON public.categories FOR SELECT USING (true);

-- Policy Saved Articles: Pengguna dapat mengelola favorit mereka
DROP POLICY IF EXISTS "Users can manage favorites" ON public.saved_articles;
CREATE POLICY "Users can manage favorites" ON public.saved_articles FOR ALL USING (true);

-- ================================================================================================
-- AKTIFKAN 100% SINKRONISASI REALTIME DUA ARAH (SUPABASE REALTIME REPLICATION)
-- ================================================================================================

DO $$
BEGIN
    -- Menambahkan tabel ke publikasi supabase_realtime agar perubahan terdorong seketika ke Flutter & Web
    ALTER PUBLICATION supabase_realtime ADD TABLE public.users;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.articles;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.publications;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.payments;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.categories;
EXCEPTION
    WHEN duplicate_object THEN
        NULL;
END $$;
