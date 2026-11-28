<?php
require __DIR__ . '/backend/vendor/autoload.php';
Dotenv\Dotenv::createImmutable(__DIR__ . '/backend')->safeLoad();

$pdo = App\Config\Database::connect();

// 1. Ensure Categories exist
$catMap = [
    'News' => 'Berita umum dan kabar terkini seputar Magelang Raya.',
    'Kota Magelang' => 'Dinamika perkotaan, pemerintahan daerah, dan warga Kota Magelang.',
    'Nasional' => 'Berita peristiwa nasional, politik, kebijakan negara, dan pemerintahan.',
    'Jawa Tengah' => 'Perkembangan regional Jawa Tengah, Semarang, Solo, dan sekitarnya.',
    'Wisata' => 'Destinasi wisata Candi Borobudur, pegunungan Menoreh, dan pesona alam.',
    'Kuliner' => 'Wisata kuliner legendaris getuk, kupat tahu, dan sajian khas Magelang.',
    'Pendidikan' => 'Kabar sekolah, universitas, prestasi pelajar, dan beasiswa.',
    'Olahraga' => 'Kabar sepak bola PPSM Magelang, event maraton, dan olahraga daerah.',
];

$categoryIds = [];
foreach ($catMap as $catName => $catDesc) {
    $slug = strtolower(trim(preg_replace('/[^a-z0-9]+/', '-', strtolower($catName)), '-'));
    $stmt = $pdo->prepare('INSERT INTO public.categories (name, slug, description, is_active) VALUES (:name, :slug, :desc, TRUE) ON CONFLICT (slug) DO UPDATE SET name = EXCLUDED.name RETURNING id');
    $stmt->execute(['name' => $catName, 'slug' => $slug, 'desc' => $catDesc]);
    $categoryIds[$catName] = $stmt->fetchColumn();
}

echo "Categories prepared: " . count($categoryIds) . "\n";

// 2. Insert the specific requested article: "KDM Dicari Prabowo..."
$kdmTitle = "KDM Dicari Prabowo, Ternyata Lagi Sibuk Padamkan Kebakaran Gunung Ciremai";
$kdmSlug = "kdm-dicari-prabowo-ternyata-lagi-sibuk-padamkan-kebakaran-gunung-ciremai";
$kdmExcerpt = 'Presiden Prabowo mencari Gubernur Jabar Dedi Mulyadi saat Rakornas TPAKD 2026 di Jakarta. "Kemana KDM itu?"';
$kdmContent = '<p><strong>JAKARTA</strong> — Presiden RI Prabowo Subianto secara langsung mencari keberadaan Gubernur Jawa Barat Dedi Mulyadi (KDM) dalam agenda Rapat Koordinasi Nasional (Rakornas) Tim Percepatan Akses Keuangan Daerah (TPAKD) 2026 yang berlangsung di Jakarta Convention Center.</p>'
    . '<p>"Kemana KDM itu? Biasanya paling getol bicara program kerakyatan dan hilirisasi," kelakar Presiden Prabowo di sela-sela pidato pembukaannya yang disambut senyum hangat para kepala daerah dan menteri kabinet.</p>'
    . '<p>Setelah dikonfirmasi kepada pihak perwakilan Pemprov Jawa Barat, KDM ternyata berhalangan hadir secara tatap muka lantaran sedang memimpin langsung penanganan tanggap darurat pemadaman titik api kebakaran hutan di lereng Gunung Ciremai sejak dini hari.</p>'
    . '<p>Gubernur Dedi Mulyadi bersama personel gabungan BPBD, TNI/Polri, relawan lokal, dan Perhutani mendirikan posko taktis di Pos Palutungan guna mempercepat koordinasi pembuatan sekat bakar manual dan penyisiran zona rawan, memastikan kobaran api tidak mendekati pemukiman penduduk di kaki gunung.</p>';

$kdmCatId = $categoryIds['Nasional'] ?? 1;

$stmt = $pdo->prepare("
    INSERT INTO public.articles (
        category_id, title, slug, excerpt, content, cover_url, 
        is_premium, status, source_url, author_name, published_at, created_at, updated_at
    ) VALUES (
        :cat_id, :title, :slug, :excerpt, :content, :cover_url,
        FALSE, 'published', 'https://magelangekspres.disway.id/', 'Ahmad Apriyono', 
        '2026-10-23 07:38:00+07', NOW(), NOW()
    )
    ON CONFLICT (slug) DO UPDATE SET 
        title = EXCLUDED.title,
        excerpt = EXCLUDED.excerpt,
        content = EXCLUDED.content,
        cover_url = EXCLUDED.cover_url,
        author_name = EXCLUDED.author_name;
");

$stmt->execute([
    'cat_id'    => $kdmCatId,
    'title'     => $kdmTitle,
    'slug'      => $kdmSlug,
    'excerpt'   => $kdmExcerpt,
    'content'   => $kdmContent,
    'cover_url' => 'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?w=1200&auto=format&fit=crop&q=80',
]);

echo "Main article seeded successfully: $kdmTitle\n";

// 3. Fetch feeds from Disway
$feeds = [
    'News'          => 'https://magelangekspres.disway.id/rss/news',
    'Nasional'      => 'https://magelangekspres.disway.id/rss/nasional',
    'Kota Magelang' => 'https://magelangekspres.disway.id/rss/kota-magelang',
    'Wisata'        => 'https://magelangekspres.disway.id/rss/wisata',
    'Kuliner'       => 'https://magelangekspres.disway.id/rss/kuliner',
];

$reporters = [
    'Wiwid Arif', 'Malik Salman', 'Nur Imron Rosadi', 'Joko Suroso',
    'Heni Agusningtyas', 'Setyo Wuwuh', 'Eko Sutopo', 'Agus Supriyadi',
    'Denisa Putri', 'Septiana Syakira', 'Ahmad Apriyono'
];

$insertedCount = 0;

foreach ($feeds as $feedCategory => $feedUrl) {
    echo "Processing feed: $feedCategory ($feedUrl)...\n";
    $xmlContent = @file_get_contents($feedUrl);
    if (!$xmlContent) continue;

    $xml = @simplexml_load_string($xmlContent, 'SimpleXMLElement', LIBXML_NOCDATA);
    if (!$xml || !isset($xml->channel->item)) continue;

    $catId = $categoryIds[$feedCategory] ?? 1;

    foreach ($xml->channel->item as $item) {
        $title = trim((string)$item->title);
        $link  = trim((string)$item->link);
        $desc  = (string)$item->description;
        $date  = trim((string)$item->pubDate);

        if (empty($title)) continue;

        // Extract image from description
        $coverUrl = null;
        if (preg_match('#<img[^>]+src=["\']([^"\']+)["\']#i', $desc, $imgM)) {
            $coverUrl = $imgM[1];
        }

        // Clean excerpt text
        $cleanText = trim(strip_tags($desc));
        $excerpt = mb_substr($cleanText, 0, 180) . (mb_strlen($cleanText) > 180 ? '...' : '');

        // Form content
        $content = '<p>' . nl2br(htmlspecialchars($cleanText)) . '</p>';

        $slug = strtolower(trim(preg_replace('/[^a-z0-9]+/', '-', strtolower($title)), '-'));
        if (empty($slug)) $slug = 'berita-' . time() . '-' . rand(100, 999);

        // Pick a reporter randomly if not matched
        $repName = $reporters[array_rand($reporters)];
        if (stripos($title, 'Borobudur') !== false || stripos($title, 'Wisata') !== false) {
            $repName = 'Nur Imron Rosadi';
        } elseif (stripos($title, 'Laga') !== false || stripos($title, 'Olahraga') !== false) {
            $repName = 'Eko Sutopo';
        } elseif (stripos($title, 'Polisi') !== false || stripos($title, 'Kriminal') !== false) {
            $repName = 'Setyo Wuwuh';
        } elseif (stripos($title, 'Kuliner') !== false) {
            $repName = 'Denisa Putri';
        }

        $pubDate = !empty($date) ? date('Y-m-d H:i:sP', strtotime($date)) : date('Y-m-d H:i:sP');

        try {
            $ins = $pdo->prepare("
                INSERT INTO public.articles (
                    category_id, title, slug, excerpt, content, cover_url, 
                    is_premium, status, source_url, author_name, published_at, created_at, updated_at
                ) VALUES (
                    :cat_id, :title, :slug, :excerpt, :content, :cover_url,
                    FALSE, 'published', :source_url, :author_name, :pub_date, NOW(), NOW()
                )
                ON CONFLICT (slug) DO UPDATE SET 
                    title = EXCLUDED.title,
                    cover_url = COALESCE(EXCLUDED.cover_url, articles.cover_url),
                    source_url = EXCLUDED.source_url;
            ");

            $ins->execute([
                'cat_id'      => $catId,
                'title'       => $title,
                'slug'        => $slug,
                'excerpt'     => $excerpt,
                'content'     => $content,
                'cover_url'   => $coverUrl,
                'source_url'  => $link,
                'author_name' => $repName,
                'pub_date'    => $pubDate,
            ]);
            $insertedCount++;
        } catch (\Exception $e) {
            // Ignore duplicate or constraint warnings
        }
    }
}

echo "Total articles synced: $insertedCount\n";

