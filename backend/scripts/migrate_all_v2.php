<?php
require_once __DIR__ . '/../vendor/autoload.php';
$dotenv = Dotenv\Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->safeLoad();
require_once __DIR__ . '/../src/Config/Database.php';

try {
    $pdo = App\Config\Database::connect();
    echo "Connected to database successfully.\n";

    // 1. Create or ensure table admin_users for dashboard authentication
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS public.admin_users (
            id SERIAL PRIMARY KEY,
            full_name TEXT NOT NULL,
            username TEXT UNIQUE NOT NULL,
            email TEXT UNIQUE NOT NULL,
            password_hash TEXT NOT NULL,
            role TEXT NOT NULL DEFAULT 'reporter',
            position TEXT NOT NULL,
            photo_url TEXT,
            skills TEXT[],
            is_active BOOLEAN NOT NULL DEFAULT true,
            created_at TIMESTAMPTZ DEFAULT NOW(),
            updated_at TIMESTAMPTZ DEFAULT NOW()
        );
    ");
    echo "- Table admin_users ensured.\n";

    // 2. Ensure table readers (for public users / subscribers)
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS public.readers (
            id SERIAL PRIMARY KEY,
            full_name TEXT NOT NULL,
            email TEXT UNIQUE NOT NULL,
            password_hash TEXT NOT NULL,
            phone TEXT,
            is_subscribed BOOLEAN NOT NULL DEFAULT false,
            subscription_expires_at TIMESTAMPTZ,
            created_at TIMESTAMPTZ DEFAULT NOW(),
            updated_at TIMESTAMPTZ DEFAULT NOW()
        );
    ");
    echo "- Table readers ensured.\n";

    // 3. Ensure table saved_articles (for bookmarks)
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS public.saved_articles (
            id SERIAL PRIMARY KEY,
            user_email TEXT NOT NULL,
            article_id BIGINT REFERENCES public.articles(id) ON DELETE CASCADE,
            created_at TIMESTAMPTZ DEFAULT NOW(),
            UNIQUE(user_email, article_id)
        );
    ");
    echo "- Table saved_articles ensured.\n";

    // 4. Ensure portal_settings table and default entries (including YouTube & Short video)
    $pdo->exec("
        CREATE TABLE IF NOT EXISTS public.portal_settings (
            id SERIAL PRIMARY KEY,
            key TEXT UNIQUE NOT NULL,
            value TEXT,
            updated_at TIMESTAMPTZ DEFAULT NOW()
        );
    ");

    $defaultSettings = [
        'site_name' => 'Magelang Ekspres',
        'site_tagline' => 'Portal Berita & E-Paper Digital Magelang Terdepan',
        'breaking_news' => 'Presiden Prabowo mencari Gubernur Jabar Dedi Mulyadi saat Rakornas TPAKD 2026 di Jakarta',
        'youtube_main_url' => 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
        'youtube_main_title' => 'Liputan Khusus: Pesona Wisata & Pembangunan Magelang Raya',
        'youtube_short_1' => 'https://www.youtube.com/shorts/dQw4w9WgXcQ',
        'youtube_short_2' => 'https://www.youtube.com/shorts/dQw4w9WgXcQ',
        'youtube_short_3' => 'https://www.youtube.com/shorts/dQw4w9WgXcQ',
        'contact_email' => 'redaksi@magelangexpres.id',
        'contact_phone' => '+62 293 362000',
        'instagram_url' => 'https://www.instagram.com/magelangekspres.id?psln=MWlldzV0bzhvdjQ3MQ==',
        'qris_merchant' => 'PT Wahana Semesta Magelang Digital',
        'qris_bank' => 'Mandiri Magelang',
        'qris_account' => '185-00-0396800-2',
        'subscription_price' => '25000'
    ];

    $stmtSet = $pdo->prepare("INSERT INTO public.portal_settings (key, value, updated_at) VALUES (:k, :v, NOW()) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = NOW()");
    foreach ($defaultSettings as $k => $v) {
        $stmtSet->execute(['k' => $k, 'v' => $v]);
    }
    echo "- Table portal_settings seeded.\n";

    // 5. Seed the 14 Staff Members into admin_users with jobdesks
    $staffList = [
        [
            'full_name' => 'Gatot Setia Budi',
            'username' => 'gatot',
            'email' => 'gatot@magelangexpres.id',
            'role' => 'super_admin',
            'position' => 'Super Admin',
            'photo_url' => 'https://images.unsplash.com/photo-1472099645785-5658abf4ff4e?w=200',
            'skills' => ['Manajemen Media', 'Kepemimpinan Redaksi', 'Kebijakan Strategis']
        ],
        [
            'full_name' => 'Wiwid Arif',
            'username' => 'wiwid',
            'email' => 'wiwid@magelangexpres.id',
            'role' => 'admin',
            'position' => 'Admin / Wartawan',
            'photo_url' => 'https://images.unsplash.com/photo-1519085360753-af0119f7cbe7?w=200',
            'skills' => ['Liputan Lapangan', 'Administrasi Berita', 'Jurnalistik Investigasi']
        ],
        [
            'full_name' => 'Sutarjo',
            'username' => 'sutarjo',
            'email' => 'sutarjo@magelangexpres.id',
            'role' => 'admin',
            'position' => 'Admin',
            'photo_url' => 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=200',
            'skills' => ['Operasional Sistem', 'Manajemen Pengguna', 'Verifikasi Dokumen']
        ],
        [
            'full_name' => 'Malik Salman',
            'username' => 'malik',
            'email' => 'malik@magelangexpres.id',
            'role' => 'admin',
            'position' => 'Admin / Redaktur',
            'photo_url' => 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=200',
            'skills' => ['Penyuntingan Berita', 'Tata Letak Redaksi', 'Manajemen Rubrik']
        ],
        [
            'full_name' => 'Rokhim',
            'username' => 'rokhim',
            'email' => 'rokhim@magelangexpres.id',
            'role' => 'admin',
            'position' => 'Admin (Pengunggah Konten)',
            'photo_url' => 'https://images.unsplash.com/photo-1492562080023-ab3db95bfbce?w=200',
            'skills' => ['Penerbitan Konten', 'Manajemen Media Sosial', 'SEO Berita']
        ],
        [
            'full_name' => 'Rifki',
            'username' => 'rifki',
            'email' => 'rifki@magelangexpres.id',
            'role' => 'admin',
            'position' => 'Admin (Pengunggah Konten)',
            'photo_url' => 'https://images.unsplash.com/photo-1522075469751-3a6694fb2f61?w=200',
            'skills' => ['Publikasi E-Paper', 'Desain Grafis Konten', 'Editing Cepat']
        ],
        [
            'full_name' => 'Nur Imron Rosadi',
            'username' => 'nurimron',
            'email' => 'nurimron@magelangexpres.id',
            'role' => 'editor',
            'position' => 'Redaktur',
            'photo_url' => 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=200',
            'skills' => ['Editorial Utama', 'Tajuk Rencana', 'Verifikasi Fakta']
        ],
        [
            'full_name' => 'Joko Suroso',
            'username' => 'joko',
            'email' => 'joko@magelangexpres.id',
            'role' => 'editor',
            'position' => 'Redaktur',
            'photo_url' => 'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=200',
            'skills' => ['Redaksi Politik', 'Hukum & Kriminalitas', 'Bahasa Jurnalistik']
        ],
        [
            'full_name' => 'Heni Agusningtyas',
            'username' => 'heni',
            'email' => 'heni@magelangexpres.id',
            'role' => 'reporter',
            'position' => 'Wartawan',
            'photo_url' => 'https://images.unsplash.com/photo-1573496359142-b8d87734a5a2?w=200',
            'skills' => ['Pendidikan', 'Kesehatan', 'Liputan Human Interest']
        ],
        [
            'full_name' => 'Setyo Wuwuh',
            'username' => 'setyo',
            'email' => 'setyo@magelangexpres.id',
            'role' => 'reporter',
            'position' => 'Wartawan',
            'photo_url' => 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=200',
            'skills' => ['Pemerintahan Daerah', 'Pilkada', 'Kebijakan Publik']
        ],
        [
            'full_name' => 'Eko Sutopo',
            'username' => 'eko',
            'email' => 'eko@magelangexpres.id',
            'role' => 'reporter',
            'position' => 'Wartawan',
            'photo_url' => 'https://images.unsplash.com/photo-1496345875659-11f7dd282d1d?w=200',
            'skills' => ['Ekonomi Bisnis', 'Pertanian', 'UMKM Magelang']
        ],
        [
            'full_name' => 'Agus Supriyadi',
            'username' => 'agus',
            'email' => 'agus@magelangexpres.id',
            'role' => 'reporter',
            'position' => 'Wartawan',
            'photo_url' => 'https://images.unsplash.com/photo-1501196354995-cbb51c65aaea?w=200',
            'skills' => ['Pariwisata', 'Seni & Budaya', 'Komunitas']
        ],
        [
            'full_name' => 'Denisa Putri',
            'username' => 'denisa',
            'email' => 'denisa@magelangexpres.id',
            'role' => 'reporter',
            'position' => 'Wartawan',
            'photo_url' => 'https://images.unsplash.com/photo-1544005313-94ddf0286df2?w=200',
            'skills' => ['Gaya Hidup', 'Teknologi', 'Pemberitaan Milenial']
        ],
        [
            'full_name' => 'Septiana Syakira',
            'username' => 'septiana',
            'email' => 'septiana@magelangexpres.id',
            'role' => 'reporter',
            'position' => 'Wartawan',
            'photo_url' => 'https://images.unsplash.com/photo-1531746020798-e6953c6e8e04?w=200',
            'skills' => ['Olahraga', 'Kriminal', 'Kejadian Lapangan']
        ]
    ];

    $defaultHash = password_hash('Admin123!', PASSWORD_BCRYPT);

    $stmtAdmin = $pdo->prepare("
        INSERT INTO public.admin_users (full_name, username, email, password_hash, role, position, photo_url, skills, is_active, updated_at)
        VALUES (:fn, :un, :em, :pw, :ro, :pos, :ph, :sk, true, NOW())
        ON CONFLICT (username) DO UPDATE SET
            full_name = EXCLUDED.full_name,
            email = EXCLUDED.email,
            role = EXCLUDED.role,
            position = EXCLUDED.position,
            photo_url = EXCLUDED.photo_url,
            skills = EXCLUDED.skills,
            updated_at = NOW()
    ");

    foreach ($staffList as $s) {
        $skillsPg = '{' . implode(',', array_map(function($sk) { return '"' . addslashes($sk) . '"'; }, $s['skills'])) . '}';
        $stmtAdmin->execute([
            'fn' => $s['full_name'],
            'un' => $s['username'],
            'em' => $s['email'],
            'pw' => $defaultHash,
            'ro' => $s['role'],
            'pos' => $s['position'],
            'ph' => $s['photo_url'],
            'sk' => $skillsPg
        ]);
    }
    echo "- All 14 staff accounts inserted/updated in admin_users.\n";

    // 6. Update reporters table to match the 14 staff perfectly
    $pdo->exec("TRUNCATE TABLE public.reporters RESTART IDENTITY CASCADE");
    $stmtRep = $pdo->prepare("
        INSERT INTO public.reporters (full_name, slug, position, role, email, photo_url, bio, skills, is_active, created_at, updated_at)
        VALUES (:fn, :sl, :pos, :ro, :em, :ph, :bio, :sk, true, NOW(), NOW())
    ");

    foreach ($staffList as $s) {
        $slug = strtolower(trim(preg_replace('/[^A-Za-z0-9-]+/', '-', $s['full_name'])));
        $bio = "Bertugas aktif di redaksi Magelang Ekspres sebagai {$s['position']} dengan fokus pelaporan akurat, terpercaya, dan berimbang untuk masyarakat Magelang Raya.";
        $skillsPg = '{' . implode(',', array_map(function($sk) { return '"' . addslashes($sk) . '"'; }, $s['skills'])) . '}';
        $stmtRep->execute([
            'fn' => $s['full_name'],
            'sl' => $slug,
            'pos' => $s['position'],
            'ro' => $s['role'],
            'em' => $s['email'],
            'ph' => $s['photo_url'],
            'bio' => $bio,
            'sk' => $skillsPg
        ]);
    }
    echo "- Table reporters updated with 14 staff.\n";

    // 7. Check if we have sample publications (e-paper)
    $pubCount = $pdo->query("SELECT COUNT(*) FROM public.publications")->fetchColumn();
    if ($pubCount == 0) {
        $pdo->exec("
            INSERT INTO public.publications (title, publisher, cover_url, pdf_url, publication_date, is_premium, status, created_at)
            VALUES 
            ('Edisi 24 Oktober 2026', 'Magelang Ekspres', 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600', 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf', '2026-10-24', true, 'published', NOW()),
            ('Edisi 23 Oktober 2026', 'Magelang Ekspres', 'https://images.unsplash.com/photo-1504711434969-e33886168f5c?w=600', 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf', '2026-10-23', true, 'published', NOW()),
            ('Edisi 22 Oktober 2026', 'Magelang Ekspres', 'https://images.unsplash.com/photo-1586339949916-3e9457bef6d3?w=600', 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf', '2026-10-22', true, 'published', NOW())
        ");
        echo "- Sample publications seeded.\n";
    }

    echo "MIGRATION COMPLETED SUCCESSFULLY!\n";
} catch (Exception $e) {
    echo "MIGRATION FAILED: " . $e->getMessage() . "\n" . $e->getTraceAsString();
}

