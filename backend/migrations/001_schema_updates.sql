-- ============================================================
-- Magelang Expres - Schema Migration 001
-- ============================================================

-- 1. Add columns to profiles
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS bio TEXT;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS photo_url TEXT;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS position TEXT;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS skills TEXT[];

-- Update existing super_admin profile to Gatot Setia Budi
UPDATE public.profiles 
SET full_name = 'Gatot Setia Budi', 
    position = 'Super Admin',
    updated_at = NOW()
WHERE role = 'super_admin';

-- 2. Create portal_settings table
CREATE TABLE IF NOT EXISTS public.portal_settings (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    key TEXT UNIQUE NOT NULL,
    value TEXT,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Insert default settings
INSERT INTO public.portal_settings (key, value) VALUES
    ('site_name', 'Magelang Expres'),
    ('tagline', 'Portal Berita & E-Paper Digital Magelang'),
    ('logo_url', ''),
    ('address', 'Jl. Ahmad Yani No.348, Kedungsari, Kec. Magelang Utara, Kota Magelang, Jawa Tengah 59155'),
    ('phone', '(0293) 310846'),
    ('email', 'redaksi@magelangekspres.id'),
    ('instagram', 'https://www.instagram.com/magelangekspres.id?psln=MWlldzV0bzhvdjQ3MQ=='),
    ('operating_hours', 'Senin – Jumat pukul 09.00 – 16.00 WIB (Sabtu – Minggu tutup)'),
    ('subscription_price', '25000'),
    ('qris_merchant_name', 'PT Wahana Semesta Magelang Digital'),
    ('qris_bank_account', '185-00-0396800-2'),
    ('qris_bank_name', 'Mandiri Magelang')
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;

-- 4. Update subscription_plans - set price to 25000
UPDATE public.subscription_plans SET price_idr = 25000, name = 'Langganan Bulanan', billing_period = 'monthly', duration_days = 30 WHERE id = 1;
INSERT INTO public.subscription_plans (name, billing_period, duration_days, price_idr, is_active)
SELECT 'Langganan Bulanan', 'monthly', 30, 25000, true
WHERE NOT EXISTS (SELECT 1 FROM public.subscription_plans WHERE price_idr = 25000);

-- 5. Dedicated reporters table for the editorial team
CREATE TABLE IF NOT EXISTS public.reporters (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name TEXT NOT NULL,
    slug TEXT UNIQUE,
    position TEXT NOT NULL,
    role TEXT DEFAULT 'reporter',
    email TEXT,
    phone TEXT,
    photo_url TEXT,
    bio TEXT,
    skills TEXT[],
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Seed editorial team / wartawan
INSERT INTO public.reporters (full_name, slug, position, role, bio, skills, photo_url) VALUES
    ('Gatot Setia Budi', 'gatot-setia-budi', 'Super Admin', 'super_admin', 'Pimpinan Redaksi dan Penanggung Jawab Magelang Expres.', ARRAY['Manajemen Media', 'Jurnalistik Investigasi', 'Editorial'], 'https://images.unsplash.com/photo-1472099645785-5658abf4ff4e?w=400&auto=format&fit=crop&q=80'),
    ('Wiwid Arif', 'wiwid-arif', 'Admin / Wartawan', 'admin', 'Jurnalis senior peliput isu daerah, politik lokal, dan tata kelola Magelang.', ARRAY['Liputan Daerah', 'Politik', 'Berita Utama'], 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=400&auto=format&fit=crop&q=80'),
    ('Sutarjo', 'sutarjo', 'Admin', 'admin', 'Administrator operasional dan pengelolaan sistem publikasi digital Magelang Expres.', ARRAY['Administrasi', 'Sistem Digital', 'Manajemen Data'], 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=400&auto=format&fit=crop&q=80'),
    ('Malik Salman', 'malik-salman', 'Admin / Redaktur', 'editor', 'Redaktur berita rubrik metropolitan dan peristiwa seputar Magelang Raya.', ARRAY['Penyuntingan Berita', 'Fact Checking', 'Jurnalistik Hukum'], 'https://images.unsplash.com/photo-1519085360753-af0119f7cbe7?w=400&auto=format&fit=crop&q=80'),
    ('Rokhim', 'rokhim', 'Admin (Pengunggah Konten)', 'admin', 'Pengelola distribusi konten online, e-paper harian, dan kanal multimedia.', ARRAY['Digital Publishing', 'E-Paper Management', 'SEO Konten'], 'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=400&auto=format&fit=crop&q=80'),
    ('Rifki', 'rifki', 'Admin (Pengunggah Konten)', 'admin', 'Spesialis kurasi konten visual, tata letak digital, dan optimasi artikel portal.', ARRAY['Content Distribution', 'Media Sosial', 'Layout E-Paper'], 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=400&auto=format&fit=crop&q=80'),
    ('Nur Imron Rosadi', 'nur-imron-rosadi', 'Redaktur', 'editor', 'Redaktur pelaksana fokus isu ekonomi, bisnis daerah, dan pariwisata Candi Borobudur.', ARRAY['Ekonomi & Bisnis', 'Editorial Budaya', 'Pariwisata'], 'https://images.unsplash.com/photo-1522075469751-3a6694fb2f61?w=400&auto=format&fit=crop&q=80'),
    ('Joko Suroso', 'joko-suroso', 'Redaktur', 'editor', 'Redaktur rubrik opini, seni budaya, serta rubrik pembaca dan interaktif.', ARRAY['Opini Publik', 'Sastra & Seni', 'Penulisan Feature'], 'https://images.unsplash.com/photo-1492562080023-ab3db95bfbce?w=400&auto=format&fit=crop&q=80'),
    ('Heni Agusningtyas', 'heni-agusningtyas', 'Wartawan', 'reporter', 'Wartawan lapangan fokus isu human interest, pendidikan, dan kesehatan masyarakat.', ARRAY['Human Interest', 'Pendidikan', 'Wawancara Eksklusif'], 'https://images.unsplash.com/photo-1573496359142-b8d87734a5a2?w=400&auto=format&fit=crop&q=80'),
    ('Setyo Wuwuh', 'setyo-wuwuh', 'Wartawan', 'reporter', 'Wartawan liputan kriminal, pengadilan, dan dinamika kepolisian di wilayah hukum Magelang.', ARRAY['Hukum & Kriminal', 'Liputan Khusus', 'Investigasi'], 'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?w=400&auto=format&fit=crop&q=80'),
    ('Eko Sutopo', 'eko-sutopo', 'Wartawan', 'reporter', 'Wartawan olahraga daerah, event komunitas, dan kegiatan kepemudaan.', ARRAY['Olahraga', 'Komunitas Magelang', 'Live Report'], 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=400&auto=format&fit=crop&q=80'),
    ('Agus Supriyadi', 'agus-supriyadi', 'Wartawan', 'reporter', 'Wartawan fokus wilayah Kabupaten Magelang, pertanian, dan lingkungan hidup Menoreh.', ARRAY['Pertanian & UMKM', 'Lingkungan Hidup', 'Kabupaten Magelang'], 'https://images.unsplash.com/photo-1463453091185-61582044d556?w=400&auto=format&fit=crop&q=80'),
    ('Denisa Putri', 'denisa-putri', 'Wartawan', 'reporter', 'Wartawan gaya hidup, kuliner legendaris Magelang, dan destinasi wisata baru.', ARRAY['Kuliner & Budaya', 'Lifestyle', 'Foto Jurnalistik'], 'https://images.unsplash.com/photo-1580489944761-15a19d654956?w=400&auto=format&fit=crop&q=80'),
    ('Septiana Syakira', 'septiana-syakira', 'Wartawan', 'reporter', 'Jurnalis investigasi isu perkotaan, tata ruang, dan kebijakan Pemkot Magelang.', ARRAY['Tata Kota', 'Kebijakan Publik', 'Jurnalisme Data'], 'https://images.unsplash.com/photo-1567532939604-b6b5b0db2604?w=400&auto=format&fit=crop&q=80')
ON CONFLICT (slug) DO UPDATE SET 
    full_name = EXCLUDED.full_name,
    position = EXCLUDED.position,
    bio = EXCLUDED.bio,
    skills = EXCLUDED.skills,
    photo_url = EXCLUDED.photo_url;

-- 6. Add source_url and author_name column to articles
ALTER TABLE public.articles ADD COLUMN IF NOT EXISTS source_url TEXT;
ALTER TABLE public.articles ADD COLUMN IF NOT EXISTS author_name TEXT;

-- 7. Add foreign key or index if needed
CREATE INDEX IF NOT EXISTS idx_articles_published_at ON public.articles(published_at DESC);
CREATE INDEX IF NOT EXISTS idx_articles_status ON public.articles(status);
