<?php
require_once __DIR__ . '/../vendor/autoload.php';
\Dotenv\Dotenv::createImmutable(__DIR__ . '/..')->safeLoad();

use App\Config\Database;

try {
    $pdo = Database::connect();
    echo "Connected to database.\n";

    // 1. Remove Ahmad Apriyono and reassign articles to Wiwid Arif
    $pdo->exec("UPDATE public.articles SET author_name = 'Wiwid Arif' WHERE author_name ILIKE '%ahmad apriyono%'");
    $pdo->exec("DELETE FROM public.reporters WHERE slug = 'ahmad-apriyono' OR full_name ILIKE '%ahmad apriyono%'");
    $pdo->exec("DELETE FROM public.admin_users WHERE username = 'ahmad' OR full_name ILIKE '%ahmad apriyono%'");
    echo "Removed Ahmad Apriyono.\n";

    // 2. Add last_seen column to admin_users for real-time online status
    $pdo->exec("ALTER TABLE public.admin_users ADD COLUMN IF NOT EXISTS last_seen TIMESTAMP WITH TIME ZONE DEFAULT NOW()");
    $pdo->exec("ALTER TABLE public.admin_users ADD COLUMN IF NOT EXISTS is_online BOOLEAN DEFAULT FALSE");
    $pdo->exec("ALTER TABLE public.reporters ADD COLUMN IF NOT EXISTS last_seen TIMESTAMP WITH TIME ZONE DEFAULT NOW()");
    $pdo->exec("ALTER TABLE public.reporters ADD COLUMN IF NOT EXISTS is_online BOOLEAN DEFAULT FALSE");

    // 3. Ensure 14 official staff members are present
    $staffList = [
        ['full_name' => 'Gatot Setia Budi', 'username' => 'gatot', 'role' => 'super_admin', 'position' => 'Super Admin', 'skills' => ['Manajemen Redaksi', 'Kebijakan Media', 'Investigasi']],
        ['full_name' => 'Wiwid Arif', 'username' => 'wiwid', 'role' => 'admin', 'position' => 'Admin/Wartawan', 'skills' => ['Berita Utama', 'Politik', 'Breaking News']],
        ['full_name' => 'Sutarjo', 'username' => 'sutarjo', 'role' => 'admin', 'position' => 'Admin', 'skills' => ['Administrasi Portal', 'Distribusi', 'Sirkulasi']],
        ['full_name' => 'Malik Salman', 'username' => 'malik', 'role' => 'editor', 'position' => 'Admin/Redaktur', 'skills' => ['Penyuntingan', 'Tajuk Rencana', 'Liputan Kedu']],
        ['full_name' => 'Rokhim', 'username' => 'rokhim', 'role' => 'admin', 'position' => 'Admin (pengunggah konten)', 'skills' => ['Upload Konten', 'Media Sosial', 'Layout E-Paper']],
        ['full_name' => 'Rifki', 'username' => 'rifki', 'role' => 'admin', 'position' => 'Admin (pengunggah konten)', 'skills' => ['Upload Konten', 'Desain Grafis', 'Video Shorts']],
        ['full_name' => 'Nur Imron Rosadi', 'username' => 'nurimron', 'role' => 'editor', 'position' => 'Redaktur', 'skills' => ['Redaksi Kota', 'Hukum & Pemerintahan', 'Opini']],
        ['full_name' => 'Joko Suroso', 'username' => 'joko', 'role' => 'editor', 'position' => 'Redaktur', 'skills' => ['Redaksi Daerah', 'Ekonomi Bisnis', 'Kedu Raya']],
        ['full_name' => 'Heni Agusningtyas', 'username' => 'heni', 'role' => 'reporter', 'position' => 'Wartawan', 'skills' => ['Human Interest', 'Pendidikan', 'Kesehatan']],
        ['full_name' => 'Setyo Wuwuh', 'username' => 'setyo', 'role' => 'reporter', 'position' => 'Wartawan', 'skills' => ['Kriminal', 'Hukum & Pengadilan', 'Peristiwa']],
        ['full_name' => 'Eko Sutopo', 'username' => 'eko', 'role' => 'reporter', 'position' => 'Wartawan', 'skills' => ['Olahraga', 'Komunitas Magelang', 'Kepemudaan']],
        ['full_name' => 'Agus Supriyadi', 'username' => 'agus', 'role' => 'reporter', 'position' => 'Wartawan', 'skills' => ['Kabupaten Magelang', 'Pertanian & UMKM', 'Lingkungan']],
        ['full_name' => 'Denisa Putri', 'username' => 'denisa', 'role' => 'reporter', 'position' => 'Wartawan', 'skills' => ['Wisata & Budaya', 'Kuliner Magelang', 'Lifestyle']],
        ['full_name' => 'Septiana Syakira', 'username' => 'septiana', 'role' => 'reporter', 'position' => 'Wartawan', 'skills' => ['Tata Ruang', 'Kebijakan Publik', 'Perkotaan']]
    ];

    $hash = password_hash('Admin123!', PASSWORD_BCRYPT);

    foreach ($staffList as $s) {
        $slug = strtolower(trim(preg_replace('/[^A-Za-z0-9-]+/', '-', $s['full_name'])));
        $email = $s['username'] . '@magelangexpres.id';
        $photo = "https://ui-avatars.com/api/?name=" . urlencode($s['full_name']) . "&background=102A43&color=ffffff&size=200";

        // Admin Users
        $stmtA = $pdo->prepare("
            INSERT INTO public.admin_users (full_name, username, email, password_hash, role, position, photo_url, is_active, created_at, updated_at)
            VALUES (:fn, :u, :e, :ph, :r, :pos, :photo, true, NOW(), NOW())
            ON CONFLICT (username) DO UPDATE SET
                full_name = EXCLUDED.full_name,
                role = EXCLUDED.role,
                position = EXCLUDED.position,
                is_active = true
        ");
        $stmtA->execute([
            'fn' => $s['full_name'],
            'u' => $s['username'],
            'e' => $email,
            'ph' => $hash,
            'r' => $s['role'],
            'pos' => $s['position'],
            'photo' => $photo
        ]);

        // Reporters
        $skillsPg = '{' . implode(',', array_map(function($x) { return '"' . str_replace('"', '\"', $x) . '"'; }, $s['skills'])) . '}';
        $stmtR = $pdo->prepare("
            INSERT INTO public.reporters (full_name, slug, position, role, bio, photo_url, skills, email, is_active, created_at, updated_at)
            VALUES (:fn, :slug, :pos, :r, :bio, :photo, :skills::text[], :e, true, NOW(), NOW())
            ON CONFLICT (slug) DO UPDATE SET
                full_name = EXCLUDED.full_name,
                position = EXCLUDED.position,
                role = EXCLUDED.role,
                skills = EXCLUDED.skills,
                photo_url = COALESCE(public.reporters.photo_url, EXCLUDED.photo_url),
                is_active = true
        ");
        $stmtR->execute([
            'fn' => $s['full_name'],
            'slug' => $slug,
            'pos' => $s['position'],
            'r' => $s['role'],
            'bio' => 'Jurnalis & staf resmi Magelang Ekspres mengabarkan fakta dari wilayah Magelang dan sekitarnya.',
            'photo' => $photo,
            'skills' => $skillsPg,
            'e' => $email
        ]);
    }
    echo "14 Official staff synchronized.\n";

    // 4. Rubrics & Categories
    $categories = [
        ['name' => 'Magelang Kota', 'slug' => 'magelang-kota', 'desc' => 'Dinamika, peristiwa, pembangunan, dan berita warga Kota Magelang.'],
        ['name' => 'Magelang Kabupaten', 'slug' => 'magelang-kabupaten', 'desc' => 'Kabar dari lereng Merapi, Merbabu, Sumbing, Menoreh hingga Borobudur.'],
        ['name' => 'Kabar Daerah', 'slug' => 'kabar-daerah', 'desc' => 'Seputar wilayah Kedu Raya, Purworejo, Temanggung, Wonosobo, dan Kebumen.'],
        ['name' => 'Nasional', 'slug' => 'nasional', 'desc' => 'Berita politik nasional, kebijakan pemerintah pusat, dan kabar Nusantara.'],
        ['name' => 'Politik & Pemerintahan', 'slug' => 'politik-pemerintahan', 'desc' => 'DPRD, Pilkada, kebijakan Pemda, dan kabar partai politik.'],
        ['name' => 'Ekonomi & Bisnis', 'slug' => 'ekonomi-bisnis', 'desc' => 'Pasar tradisional, UMKM, investasi, perbankan, dan pariwisata ekonomi.'],
        ['name' => 'Majalah Kampus & Pendidikan', 'slug' => 'majalah-kampus', 'desc' => 'Dunia perkuliahan, sekolah, prestasi pelajar, dan beasiswa.'],
        ['name' => 'Olahraga & Komunitas', 'slug' => 'olahraga', 'desc' => 'PPSM Magelang, liga lokal, turnamen, dan komunitas kreatif pemuda.'],
        ['name' => 'Wisata & Kuliner', 'slug' => 'wisata-kuliner', 'desc' => 'Destinasi wisata Magelang, spot foto baru, kuliner kupat tahu, dan senopati.'],
        ['name' => 'Opini & Tajuk', 'slug' => 'opini', 'desc' => 'Ulasan redaksi, kolom opini pakar, dan suara pembaca Magelang Ekspres.']
    ];

    foreach ($categories as $cat) {
        $stmtC = $pdo->prepare("
            INSERT INTO public.categories (name, slug, description, created_at)
            VALUES (:name, :slug, :desc, NOW())
            ON CONFLICT (slug) DO UPDATE SET
                name = EXCLUDED.name,
                description = EXCLUDED.description
        ");
        $stmtC->execute(['name' => $cat['name'], 'slug' => $cat['slug'], 'desc' => $cat['desc']]);
    }
    echo "Categories synchronized.\n";

    // 5. Ensure permanent news articles exist for each rubric
    $realArticles = [
        [
            'title' => 'KDM Dicari Prabowo, Ternyata Lagi Sibuk Padamkan Kebakaran Gunung Ciremai',
            'slug' => 'kdm-dicari-prabowo-padamkan-kebakaran-ciremai',
            'category_slug' => 'nasional',
            'author_name' => 'Wiwid Arif',
            'excerpt' => 'Presiden Prabowo Subianto mencari Gubernur Jabar Dedi Mulyadi saat Rakornas TPAKD 2026 di Jakarta. "Kemana KDM itu?" tanyanya.',
            'content' => '<p class="lead font-medium text-slate-700">Presiden Prabowo Subianto sempat menanyakan keberadaan Gubernur Jawa Barat Dedi Mulyadi (KDM) dalam agenda Rapat Koordinasi Nasional (Rakornas) Tim Percepatan Akses Keuangan Daerah (TPAKD) 2026 di Jakarta Convention Center.</p><p>Presiden yang mengabsen para kepala daerah tiba-tiba berseloroh mencari KDM yang tidak tampak di kursi barisan depan gubernur se-Indonesia. "Kemana KDM itu? Biasanya suaranya paling keras," ujar Presiden Prabowo disambut tawa hadirin.</p><p>Belakangan terkonfirmasi bahwa KDM izin mendadak karena memimpin langsung koordinasi pemadaman kebakaran hutan lindung lereng Gunung Ciremai yang sempat meluas sejak Kamis malam. Aksi cepat tanggap ini diapresiasi oleh BNPB dan warga setempat yang bahu membahu membuat sekat bakar buatan.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => false,
            'source_url' => 'https://magelangekspres.disway.id'
        ],
        [
            'title' => 'Revitalisasi Alun-Alun Magelang Selesai, Trotoar Ramah Disabilitas Kini Siap Digunakan Warga',
            'slug' => 'revitalisasi-alun-alun-magelang-selesai',
            'category_slug' => 'magelang-kota',
            'author_name' => 'Septiana Syakira',
            'excerpt' => 'Pemerintah Kota Magelang meresmikan jalur pejalan kaki terintegrasi dengan guiding block kuning ramah disabilitas di sekeliling Alun-Alun.',
            'content' => '<p>Pemerintah Kota Magelang resmi merampungkan proyek penataan trotoar dan ruang terbuka publik di kawasan jantung Alun-Alun Kota Magelang. Jalur pejalan kaki ini kini dilengkapi paving anti slip, guiding block berstandar internasional, serta bangku taman berornamen khas Water Torn.</p><p>Wali Kota Magelang menyampaikan bahwa revitalisasi ini adalah komitmen menjadikan Magelang sebagai kota yang inklusif, ramah pejalan kaki, dan bersih. Warga maupun wisatawan dapat menikmati suasana sejuk dengan pencahayaan tematik pada malam hari.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1519501025264-65ba15a82390?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => false,
            'source_url' => 'https://magelangekspres.disway.id'
        ],
        [
            'title' => 'Petani Sayur Lereng Gunung Sumbing Panen Raya Bawang Putih Varietas Lokal',
            'slug' => 'petani-sayur-sumbing-panen-raya-bawang-putih',
            'category_slug' => 'magelang-kabupaten',
            'author_name' => 'Agus Supriyadi',
            'excerpt' => 'Kelompok tani di Kecamatan Kaliangkrik Kabupaten Magelang merayakan hasil panen bawang putih lokal dengan produktivitas mencapai 9 ton per hektare.',
            'content' => '<p>Senyum semringah terpancar dari wajah para petani di lereng Gunung Sumbing, tepatnya di kawasan Kaliangkrik. Cuaca yang bersahabat pada musim tanam kali ini membuahkan hasil panen bawang putih varietas Lumbu Putih yang sangat melimpah.</p><p>Dinas Pertanian dan Pangan Kabupaten Magelang memberikan pendampingan pupuk organik cair dan teknologi irigasi tetes kabut yang terbukti menghemat air sekaligus menekan hama ulat daun.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1500937386664-56d1dfef3854?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => false,
            'source_url' => 'https://magelangekspres.disway.id'
        ],
        [
            'title' => 'Universitas Tidar Gelar Expo Riset Kampus, Ratusan Mahasiswa Unjuk Inovasi Energi Terbarukan',
            'slug' => 'untidar-gelar-expo-riset-kampus-2026',
            'category_slug' => 'majalah-kampus',
            'author_name' => 'Heni Agusningtyas',
            'excerpt' => 'Edisi Khusus Majalah Kampus: Gelaran pameran riset inovasi civitas akademika menghadirkan pembangkit listrik mikrohidro portabel untuk desa pelosok.',
            'content' => '<p>Civitas akademika Universitas Tidar (Untidar) Magelang kembali membuktikan taji akademis melalui gelaran tahunan Expo Riset & Inovasi Teknologi 2026 di Auditorium Kampus Tuguran.</p><p>Salah satu karya yang menyedot perhatian dewan juri adalah prototipe mikrohidro portabel rancangan mahasiswa Teknik Mesin yang mampu memanfaatkan aliran selokan irigasi desa untuk menyalakan penerangan jalan umum tanpa baterai mahal.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1523240795612-9a054b0db644?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => false,
            'source_url' => 'https://magelangekspres.disway.id'
        ],
        [
            'title' => 'Jalur Kereta Api Reaktivasi Semarang - Magelang - Yogyakarta Masuk Tahap Studi Kelayakan Akhir',
            'slug' => 'jalur-ka-semarang-magelang-jogja-studi-akhir',
            'category_slug' => 'kabar-daerah',
            'author_name' => 'Joko Suroso',
            'excerpt' => 'Kementerian Perhubungan bersama PT KAI mematangkan trase jalur rel baru yang akan menghubungkan kawasan aglomerasi Kedu Raya dengan pusat pariwisata Borobudur.',
            'content' => '<p>Kabar gembira bagi masyarakat Kedu Raya dan Jawa Tengah. Rencana reaktivasi dan pembangunan trase kereta api cepat rute Semarang - Ambarawa - Secang - Magelang - Borobudur - Sleman - Yogyakarta kini telah merampungkan analisis dampak lingkungan (Amdal) dan studi kelayakan jalur.</p><p>Proyek strategis nasional ini diharapkan mampu memangkas waktu tempuh Magelang ke Semarang menjadi kurang dari 45 menit, sekaligus mengurai kemacetan jalan protokol Secang.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1474487548417-781cb71495f3?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => true,
            'source_url' => 'https://magelangekspres.disway.id'
        ],
        [
            'title' => 'PPSM Magelang Siapkan Skuad Emas Jelang Putaran Liga Nusantara Musim 2026',
            'slug' => 'ppsm-magelang-siapkan-skuad-emas-liga-nusantara',
            'category_slug' => 'olahraga',
            'author_name' => 'Eko Sutopo',
            'excerpt' => 'Laskar Macan Tidar memanggil 22 pemain muda berbakat asli Magelang untuk menjalani pemusatan latihan intensif di Stadion dr. H. Moch. Soebroto.',
            'content' => '<p>Semangat kebangkitan sepak bola Magelang kembali bergelora. Manajemen PPSM Magelang secara resmi mengumumkan komposisi tim kepelatihan baru serta memanggil putra-putra daerah terbaik untuk memperkuat klub kebanggaan warga Kota Sejuta Bunga.</p><p>Suporter setia Simolodro menyambut antusias laga uji coba perdana yang direncanakan berlangsung akhir pekan ini dengan tiket terjangkau dan keamanan ramah keluarga.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1508098682722-e99c43a406b2?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => false,
            'source_url' => 'https://magelangekspres.disway.id'
        ],
        [
            'title' => 'Legenda Kuliner Kupat Tahu Pojok Magelang Tetap Ramai Jadi Jujugan Tokoh Nasional',
            'slug' => 'legenda-kuliner-kupat-tahu-pojok-magelang',
            'category_slug' => 'wisata-kuliner',
            'author_name' => 'Denisa Putri',
            'excerpt' => 'Perpaduan bumbu kacang gurih manis, tahu goreng lembut, dan bakwan hangat menjadikannya santapan wajib saat pelesir ke Magelang.',
            'content' => '<p>Berdiri sejak puluhan tahun silam, Kupat Tahu Pojok yang terletak di Jalan Tentara Pelajar tetap mempertahankan cita rasa autentik warisan leluhur. Kuah gula aren kecap yang dipadukan dengan tumbukan cabai rawit segar selalu menggugah selera setiap pengunjung.</p><p>Tak heran, sederet tokoh nasional, mulai dari mantan presiden, menteri, hingga seniman terkemuka kerap mampir untuk menikmati sepiring kupat tahu hangat khas Magelang.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => false,
            'source_url' => 'https://magelangekspres.disway.id'
        ],
        [
            'title' => 'Operasi Patuh Candi 2026: Polres Magelang Kota Kedepankan Edukasi Humanis Tilang ETLE',
            'slug' => 'operasi-patuh-candi-polres-magelang-kota-edukasi-etle',
            'category_slug' => 'politik-pemerintahan',
            'author_name' => 'Setyo Wuwuh',
            'excerpt' => 'Satlantas Polres Magelang Kota menegaskan tidak ada razia stasioner di satu titik melainkan patroli mobile dengan teknologi kamera tilang elektronik.',
            'content' => '<p>Kapolres Magelang Kota melalui Kasat Lantas menyampaikan bahwa pelaksanaan Operasi Patuh Candi difokuskan pada ketertiban berkendara, helm standar SNI, dan pencegahan knalpot brong yang mengganggu kenyamanan masyarakat.</p><p>Petugas juga membagikan helm gratis dan bunga kepada para pengendara yang tertib berlalu lintas di Simpang Artos Mall.</p>',
            'cover_url' => 'https://images.unsplash.com/photo-1506521781263-d8422e82f27a?w=1200&auto=format&fit=crop&q=80',
            'is_premium' => false,
            'source_url' => 'https://magelangekspres.disway.id'
        ]
    ];

    foreach ($realArticles as $art) {
        $stmtCat = $pdo->prepare("SELECT id FROM public.categories WHERE slug = :s LIMIT 1");
        $stmtCat->execute(['s' => $art['category_slug']]);
        $catId = $stmtCat->fetchColumn() ?: 1;

        $stmtArt = $pdo->prepare("
            INSERT INTO public.articles (title, slug, excerpt, content, cover_url, category_id, is_premium, status, published_at, author_name, source_url, created_at, updated_at)
            VALUES (:title, :slug, :excerpt, :content, :cover, :cat_id, :is_prem, 'published', NOW(), :author, :source, NOW(), NOW())
            ON CONFLICT (slug) DO UPDATE SET
                title = EXCLUDED.title,
                excerpt = EXCLUDED.excerpt,
                content = EXCLUDED.content,
                cover_url = EXCLUDED.cover_url,
                category_id = EXCLUDED.category_id,
                author_name = EXCLUDED.author_name,
                source_url = EXCLUDED.source_url,
                is_premium = EXCLUDED.is_premium
        ");
        $stmtArt->execute([
            'title' => $art['title'],
            'slug' => $art['slug'],
            'excerpt' => $art['excerpt'],
            'content' => $art['content'],
            'cover' => $art['cover_url'],
            'cat_id' => $catId,
            'is_prem' => $art['is_premium'] ? 'true' : 'false',
            'author' => $art['author_name'],
            'source' => $art['source_url']
        ]);
    }
    echo "News articles synchronized.\n";

    // 6. Ensure Publications (E-Paper) has rich readable samples
    $sampleEpapers = [
        [
            'title' => 'Magelang Ekspres Edisi 24 Oktober 2026: Geliat Borobudur & Kota Sejuta Bunga',
            'publication_date' => '2026-10-24',
            'is_premium' => false,
            'cover_url' => 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600&auto=format&fit=crop&q=80',
            'pdf_url' => 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf'
        ],
        [
            'title' => 'Magelang Ekspres Edisi 23 Oktober 2026: Rekor Panen Tembakau & Agribisnis Kedu',
            'publication_date' => '2026-10-23',
            'is_premium' => true,
            'cover_url' => 'https://images.unsplash.com/photo-1504711434969-e33886168f5c?w=600&auto=format&fit=crop&q=80',
            'pdf_url' => 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf'
        ],
        [
            'title' => 'Magelang Ekspres Edisi Khusus Akhir Pekan: Jelajah Wisata Menoreh & Kuliner Legendaris',
            'publication_date' => '2026-10-22',
            'is_premium' => false,
            'cover_url' => 'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?w=600&auto=format&fit=crop&q=80',
            'pdf_url' => 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf'
        ],
        [
            'title' => 'Majalah Kampus Magelang Ekspres Edisi Oktober 2026: Generasi Emas Inovator Tidar',
            'publication_date' => '2026-10-20',
            'is_premium' => true,
            'cover_url' => 'https://images.unsplash.com/photo-1523240795612-9a054b0db644?w=600&auto=format&fit=crop&q=80',
            'pdf_url' => 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf'
        ]
    ];

    foreach ($sampleEpapers as $ep) {
        $chk = $pdo->prepare("SELECT id FROM public.publications WHERE title = :t LIMIT 1");
        $chk->execute(['t' => $ep['title']]);
        $existId = $chk->fetchColumn();

        if ($existId) {
            $pdo->prepare("UPDATE public.publications SET pdf_url = :pu, cover_url = :cu, publication_date = :pd WHERE id = :id")
                ->execute(['pu' => $ep['pdf_url'], 'cu' => $ep['cover_url'], 'pd' => $ep['publication_date'], 'id' => $existId]);
        } else {
            $pdo->prepare("
                INSERT INTO public.publications (title, publisher, publication_date, is_premium, status, cover_url, pdf_url, created_at)
                VALUES (:t, 'Magelang Ekspres', :pd, :ip, 'published', :cu, :pu, NOW())
            ")->execute([
                't' => $ep['title'],
                'pd' => $ep['publication_date'],
                'ip' => $ep['is_premium'] ? 'true' : 'false',
                'cu' => $ep['cover_url'],
                'pu' => $ep['pdf_url']
            ]);
        }
    }
    echo "E-paper publications synchronized.\n";

    echo "ALL DATA SYNCHRONIZATION COMPLETED SUCCESSFULLY.\n";

} catch (\Throwable $e) {
    echo "ERROR: " . $e->getMessage() . " in " . $e->getFile() . ":" . $e->getLine() . "\n";
}
