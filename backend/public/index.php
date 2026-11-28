<?php
declare(strict_types=1);

use App\Config\Database;
use App\Middleware\SupabaseAuth;
use Dotenv\Dotenv;

if (file_exists(dirname(__DIR__) . '/vendor/autoload.php')) {
    require_once dirname(__DIR__) . '/vendor/autoload.php';
    if (class_exists('Dotenv\Dotenv')) {
        Dotenv::createImmutable(dirname(__DIR__))->safeLoad();
    }
} else {
    // Fallback PSR-4 autoloader untuk namespace App\ agar backend tetap berjalan penuh tanpa folder vendor/
    spl_autoload_register(static function (string $class): void {
        $prefix = 'App\\';
        if (!str_starts_with($class, $prefix)) {
            return;
        }
        $relative = str_replace('\\', DIRECTORY_SEPARATOR, substr($class, strlen($prefix)));
        $file = dirname(__DIR__) . DIRECTORY_SEPARATOR . 'src' . DIRECTORY_SEPARATOR . $relative . '.php';
        if (is_file($file)) {
            require_once $file;
        }
    });

    // Fallback pembaca file .env sederhana bila tersedia
    $envPath = dirname(__DIR__) . DIRECTORY_SEPARATOR . '.env';
    if (is_file($envPath)) {
        $lines = @file($envPath, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
        if (is_array($lines)) {
            foreach ($lines as $line) {
                $trimmed = trim($line);
                if ($trimmed === '' || str_starts_with($trimmed, '#') || !str_contains($trimmed, '=')) {
                    continue;
                }
                [$k, $v] = explode('=', $trimmed, 2);
                $k = trim($k);
                $v = trim($v, " \t\n\r\0\x0B\"'");
                if ($k !== '' && !isset($_ENV[$k])) {
                    $_ENV[$k] = $v;
                }
            }
        }
    }
}

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization, apikey, X-Requested-With, X-Device-Id');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');

// Security headers
header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: SAMEORIGIN');
header('X-XSS-Protection: 1; mode=block');
header('Referrer-Policy: strict-origin-when-cross-origin');

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

/* ============================================================
 * HELPER FUNCTIONS & PERSISTENT LOCAL STORE
 * ============================================================ */

function respond(int $status, array $data): never
{
    header('Content-Type: application/json; charset=utf-8');
    http_response_code($status);
    $json = json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    if ($json !== false && strlen($json) > 1024 && function_exists('gzencode') && str_contains($_SERVER['HTTP_ACCEPT_ENCODING'] ?? '', 'gzip')) {
        $gz = gzencode($json, 6);
        if ($gz !== false) {
            header('Content-Encoding: gzip');
            header('Vary: Accept-Encoding');
            header('Content-Length: ' . strlen($gz));
            echo $gz;
            exit;
        }
    }
    echo $json;
    exit;
}

function getJsonInput(): array
{
    $raw = file_get_contents('php://input');
    if ($raw === false || trim($raw) === '') {
        if (!empty($_POST) && is_array($_POST)) {
            return $_POST;
        }
        return [];
    }
    $input = json_decode($raw, true);
    if (!is_array($input)) {
        return !empty($_POST) && is_array($_POST) ? $_POST : [];
    }
    return $input;
}

function getBearerToken(): ?string
{
    $header = SupabaseAuth::extractBearerHeader();
    if (preg_match('/^Bearer\s+(.+)$/i', $header, $m)) {
        return trim($m[1]);
    }
    if (!empty($_REQUEST['token']) && is_string($_REQUEST['token'])) {
        return trim($_REQUEST['token']);
    }
    return null;
}

function getAuthenticatedUser(): ?array
{
    $token = getBearerToken();
    if (!$token) return null;

    $appData = SupabaseAuth::verifyAppToken($token);
    if ($appData !== null) {
        return [
            'id' => (string)($appData['id'] ?? '1'),
            'username' => (string)($appData['username'] ?? ''),
            'email' => $appData['email'] ?? (($appData['username'] ?? 'user') . '@magelangexpres.id'),
            'role' => $appData['role'] ?? 'reader',
            'position' => $appData['position'] ?? '',
            'full_name' => $appData['full_name'] ?? 'Pengguna',
            'is_subscribed' => $appData['is_subscribed'] ?? false,
            'app_data' => $appData
        ];
    }

    return null;
}

function isValidEmailAddress(string $email): bool
{
    $email = strtolower(trim($email));
    if ($email === '' || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
        return false;
    }
    $parts = explode('@', $email);
    if (count($parts) !== 2) {
        return false;
    }
    [$local, $domain] = $parts;
    if (strlen($local) < 2 || !str_contains($domain, '.')) {
        return false;
    }
    // Reject common mistyped Gmail domains
    $invalidGmailTypos = ['gmai.com', 'gmail.co', 'gmail.c', 'gmial.com', 'gamil.com', 'gmail.con', 'yaho.com'];
    if (in_array($domain, $invalidGmailTypos, true)) {
        return false;
    }
    $tld = substr($domain, strrpos($domain, '.') + 1);
    if (strlen($tld) < 2) {
        return false;
    }
    return true;
}

function sanitizeRichHtml(string $html): string
{
    $clean = preg_replace('#<(script|iframe|object|embed|form|style)\b[^>]*>.*?</\1>#is', '', $html) ?? $html;
    $clean = preg_replace('/\son[a-z]+\s*=\s*("[^"]*"|\'[^\']*\'|[^\s>]+)/i', '', $clean) ?? $clean;
    $clean = preg_replace('/(href|src)\s*=\s*(["\'])\s*javascript:[^"\']*\2/i', '$1=$2#$2', $clean) ?? $clean;
    return $clean;
}

function streamPdfFileWithRanges(string $localFile, string $safeName, bool $inline): never
{
    $size = filesize($localFile);
    header('Access-Control-Allow-Origin: *');
    header('Access-Control-Allow-Methods: GET, HEAD, OPTIONS');
    header('Access-Control-Allow-Headers: Range, Content-Type, Authorization, X-Requested-With, X-Device-Id');
    header('Access-Control-Expose-Headers: Accept-Ranges, Content-Length, Content-Range, Content-Disposition');
    header('Accept-Ranges: bytes');
    header('Content-Type: application/pdf');
    header('Content-Disposition: ' . ($inline ? 'inline' : 'attachment') . '; filename="' . $safeName . '"');
    header('Cache-Control: public, max-age=300');

    $rangeHeader = $_SERVER['HTTP_RANGE'] ?? '';
    if ($size > 0 && preg_match('/bytes=(\d*)-(\d*)/i', $rangeHeader, $matches)) {
        $start = $matches[1] !== '' ? (int)$matches[1] : 0;
        $end = $matches[2] !== '' ? (int)$matches[2] : ($size - 1);
        if ($matches[1] === '' && $matches[2] !== '') {
            $start = max(0, $size - (int)$matches[2]);
            $end = $size - 1;
        }
        $end = min($end, $size - 1);
        if ($start > $end || $start >= $size) {
            http_response_code(416);
            header("Content-Range: bytes */{$size}");
            exit;
        }
        $length = $end - $start + 1;
        http_response_code(206);
        header("Content-Range: bytes {$start}-{$end}/{$size}");
        header("Content-Length: {$length}");
        $fp = @fopen($localFile, 'rb');
        if ($fp !== false) {
            fseek($fp, $start);
            $remaining = $length;
            while ($remaining > 0 && !feof($fp)) {
                $chunk = fread($fp, min(65536, $remaining));
                if ($chunk === false) break;
                echo $chunk;
                $remaining -= strlen($chunk);
            }
            fclose($fp);
        }
        exit;
    }

    header('Content-Length: ' . $size);
    readfile($localFile);
    exit;
}

function crc16_ccitt(string $data): string
{
    $crc = 0xFFFF;
    for ($i = 0; $i < strlen($data); $i++) {
        $x = (($crc >> 8) ^ ord($data[$i])) & 0xFF;
        $x ^= $x >> 4;
        $crc = (($crc << 8) ^ ($x << 12) ^ ($x << 5) ^ $x) & 0xFFFF;
    }
    return strtoupper(str_pad(dechex($crc), 4, '0', STR_PAD_LEFT));
}

function buildQrisPayload(string $merchantName = 'PT WAHANA SEMESTA MAGELANG DIGITAL', string $account = '185-00-0396800-2', string $amount = '25000'): string
{
    $payload = '000201010212';
    $accInner = '0014ID.CO.MANDIRI' . '01' . str_pad((string)strlen($account), 2, '0', STR_PAD_LEFT) . $account . '0215ID10200219830490303UMI';
    $payload .= '26' . str_pad((string)strlen($accInner), 2, '0', STR_PAD_LEFT) . $accInner;
    $sub51 = '0014ID.LINKAJA.WWW01189360091800219830490215ID10200219830490303UMI';
    $payload .= '51' . str_pad((string)strlen($sub51), 2, '0', STR_PAD_LEFT) . $sub51;
    $payload .= '520454115303360';
    if (!empty($amount) && $amount !== '0') {
        $payload .= '54' . str_pad((string)strlen($amount), 2, '0', STR_PAD_LEFT) . $amount;
    }
    $payload .= '5802ID';
    $mName = mb_substr(strtoupper($merchantName), 0, 25);
    $payload .= '59' . str_pad((string)strlen($mName), 2, '0', STR_PAD_LEFT) . $mName;
    $payload .= '6008MAGELANG61055915562110107KORAN256304';
    return $payload . crc16_ccitt($payload);
}

/* ============================================================
 * OFFICIAL 14 STAFF & DEFAULT DATA DEFINITIONS
 * ============================================================ */

function getOfficial14StaffDefaults(): array
{
    return [
        [
            'id' => 1,
            'full_name' => 'Gatot Setia Budi',
            'slug' => 'gatot-setia-budi',
            'username' => 'gatot',
            'email' => 'gatot@magelangexpres.id',
            'position' => 'Super Admin',
            'role' => 'super_admin',
            'skills' => ['Manajemen Redaksi', 'Kebijakan Publik', 'Investigasi Utama'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 2,
            'full_name' => 'Wiwid Arif',
            'slug' => 'wiwid-arif',
            'username' => 'wiwid',
            'email' => 'wiwid@magelangexpres.id',
            'position' => 'Admin/Wartawan',
            'role' => 'admin',
            'skills' => ['Liputan Utama', 'Investigasi Lapangan', 'Perkotaan'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 3,
            'full_name' => 'Sutarjo',
            'slug' => 'sutarjo',
            'username' => 'sutarjo',
            'email' => 'sutarjo@magelangexpres.id',
            'position' => 'Admin',
            'role' => 'admin',
            'skills' => ['Administrasi Portal', 'Manajemen E-Paper', 'Distribusi'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 4,
            'full_name' => 'Malik Salman',
            'slug' => 'malik-salman',
            'username' => 'malik',
            'email' => 'malik@magelangexpres.id',
            'position' => 'Admin/Redaktur',
            'role' => 'editor',
            'skills' => ['Penyuntingan Berita', 'Politik & Hukum', 'Opini'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 5,
            'full_name' => 'Rokhim',
            'slug' => 'rokhim',
            'username' => 'rokhim',
            'email' => 'rokhim@magelangexpres.id',
            'position' => 'Admin (pengunggah konten)',
            'role' => 'admin',
            'skills' => ['Publikasi Digital', 'E-Paper PDF', 'Multimedia'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 6,
            'full_name' => 'Rifki',
            'slug' => 'rifki',
            'username' => 'rifki',
            'email' => 'rifki@magelangexpres.id',
            'position' => 'Admin (pengunggah konten)',
            'role' => 'admin',
            'skills' => ['Manajemen Konten', 'Visual Grafis', 'Media Sosial'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 7,
            'full_name' => 'Nur Imron Rosadi',
            'slug' => 'nur-imron-rosadi',
            'username' => 'nurimron',
            'email' => 'nurimron@magelangexpres.id',
            'position' => 'Redaktur',
            'role' => 'editor',
            'skills' => ['Redaksi Kedu Raya', 'Ekonomi Daerah', 'Editorial'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 8,
            'full_name' => 'Joko Suroso',
            'slug' => 'joko-suroso',
            'username' => 'joko',
            'email' => 'joko@magelangexpres.id',
            'position' => 'Redaktur',
            'role' => 'editor',
            'skills' => ['Redaksi Nasional', 'Pendidikan', 'Budaya'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 9,
            'full_name' => 'Heni Agusningtyas',
            'slug' => 'heni-agusningtyas',
            'username' => 'heni',
            'email' => 'heni@magelangexpres.id',
            'position' => 'Wartawan',
            'role' => 'reporter',
            'skills' => ['Liputan Kota Magelang', 'Layanan Publik', 'Kesehatan'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 10,
            'full_name' => 'Setyo Wuwuh',
            'slug' => 'setyo-wuwuh',
            'username' => 'setyo',
            'email' => 'setyo@magelangexpres.id',
            'position' => 'Wartawan',
            'role' => 'reporter',
            'skills' => ['Liputan Kabupaten Magelang', 'Pertanian', 'Desa'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 11,
            'full_name' => 'Eko Sutopo',
            'slug' => 'eko-sutopo',
            'username' => 'eko',
            'email' => 'eko@magelangexpres.id',
            'position' => 'Wartawan',
            'role' => 'reporter',
            'skills' => ['Hukum & Kriminal', 'Peristiwa', 'Mitigasi Bencana'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 12,
            'full_name' => 'Agus Supriyadi',
            'slug' => 'agus-supriyadi',
            'username' => 'agus',
            'email' => 'agus@magelangexpres.id',
            'position' => 'Wartawan',
            'role' => 'reporter',
            'skills' => ['Ekonomi & UMKM', 'Olahraga', 'Komunitas'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 13,
            'full_name' => 'Denisa Putri',
            'slug' => 'denisa-putri',
            'username' => 'denisa',
            'email' => 'denisa@magelangexpres.id',
            'position' => 'Wartawan',
            'role' => 'reporter',
            'skills' => ['Wisata Borobudur', 'Kuliner Legendaris', 'Seni Budaya'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ],
        [
            'id' => 14,
            'full_name' => 'Septiana Syakira',
            'slug' => 'septiana-syakira',
            'username' => 'septiana',
            'email' => 'septiana@magelangexpres.id',
            'position' => 'Wartawan',
            'role' => 'reporter',
            'skills' => ['Pendidikan & Kampus', 'Generasi Muda', 'Gaya Hidup'],
            'photo_url' => '',
            'is_active' => true,
            'is_online' => false,
            'last_seen' => 0,
            'password_hash' => ''
        ]
    ];
}

function getDefaultArticlesList(): array
{
    return [
        [
            'id' => 1,
            'category_id' => 1,
            'title' => "KDM Dicari Prabowo, Ternyata Lagi Sibuk Padamkan Kebakaran Gunung Ciremai",
            'slug' => "kdm-dicari-prabowo-ternyata-lagi-sibuk-padamkan-kebakaran-gunung-ciremai",
            'category_name' => "Nasional",
            'category_slug' => "nasional",
            'excerpt' => 'Presiden Prabowo mencari Gubernur Jabar Dedi Mulyadi saat Rakornas TPAKD 2026 di Jakarta. "Kemana KDM itu?" tanya Prabowo. Ternyata KDM sedang memimpin langsung pemadaman kebakaran hutan.',
            'content' => "<p><strong>JAKARTA</strong> — Presiden RI Prabowo Subianto secara langsung mencari keberadaan Gubernur Jawa Barat Dedi Mulyadi (KDM) dalam agenda Rapat Koordinasi Nasional (Rakornas) Tim Percepatan Akses Keuangan Daerah (TPAKD) 2026 yang berlangsung di Jakarta Convention Center.</p><p>\"Kemana KDM itu? Biasanya paling getol bicara program kerakyatan dan hilirisasi daerah,\" kelakar Presiden Prabowo di sela-sela pidato pembukaannya yang disambut hangat para kepala daerah seluruh Indonesia.</p><p>Setelah dikonfirmasi kepada jajaran Pemprov Jawa Barat, KDM ternyata berhalangan hadir secara tatap muka lantaran sedang memimpin langsung penanganan tanggap darurat pemadaman titik api kebakaran hutan di lereng Gunung Ciremai sejak dini hari.</p><p>Gubernur Dedi Mulyadi bersama personel gabungan BPBD, TNI/Polri, relawan masyarakat peduli api, dan Perhutani mendirikan posko taktis guna mempercepat koordinasi pembuatan sekat bakar manual dan penyisiran zona rawan di kaki gunung agar api tidak merembet ke pemukiman warga.</p>",
            'cover_url' => "https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?w=1200",
            'pdf_url' => "",
            'author_name' => "Wiwid Arif",
            'author_role' => "Admin/Wartawan",
            'is_premium' => false,
            'status' => 'published',
            'published_at' => "2026-10-30 08:30:00+07",
            'created_at' => "2026-10-30 08:30:00+07"
        ],
        [
            'id' => 2,
            'category_id' => 2,
            'title' => "Pemkot Magelang Akselerasi Revitalisasi Kawasan Alun-Alun dan Jalur Heritage Menoreh",
            'slug' => "pemkot-magelang-akselerasi-revitalisasi-kawasan-alun-alun",
            'category_name' => "Kota Magelang",
            'category_slug' => "kota-magelang",
            'excerpt' => "Wajah baru pusat kota Magelang ditata lebih ramah pejalan kaki dengan penerangan antik dan penataan sentra UMKM kuliner malam.",
            'content' => "<p><strong>KOTA MAGELANG</strong> — Pemerintah Kota Magelang terus mempercepat proyek revitalisasi pedestrian di lingkar Alun-Alun Kota Magelang dan koridor Jalan Pemuda (Pecinan). Selain memperlebar trotoar ramah pejalan kaki dan penyandang disabilitas, pemkot juga memasang lampu taman bertema kolonial khas kota pusaka.</p><p>Penataan ini mengintegrasikan kantong parkir terpadu dan zona khusus UMKM kuliner malam Tuin van Java sehingga kenyamanan wisatawan maupun warga lokal semakin meningkat tanpa menimbulkan kemacetan lalu lintas.</p><p>Dinas Pekerjaan Umum dan Penataan Ruang (DPUPR) Kota Magelang menargetkan seluruh pengerjaan fisik rampung tepat waktu sebelum libur akhir tahun, diikuti penghijauan tabebuya di sepanjang jalur protokol.</p>",
            'cover_url' => "https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=800",
            'pdf_url' => "",
            'author_name' => "Heni Agusningtyas",
            'author_role' => "Wartawan",
            'is_premium' => false,
            'status' => 'published',
            'published_at' => "2026-10-30 07:15:00+07",
            'created_at' => "2026-10-30 07:15:00+07"
        ],
        [
            'id' => 3,
            'category_id' => 5,
            'title' => "Pesona Borobudur Highland: Magnet Baru Wisata Alam Terpadu Jawa Tengah 2026",
            'slug' => "pesona-borobudur-highland-magnet-baru-wisata-alam",
            'category_name' => "Wisata",
            'category_slug' => "wisata",
            'excerpt' => "Kawasan perbukitan Menoreh kini dilengkapi glamping ramah lingkungan dan jalur sepeda gunung dengan pemandangan kabut pagi Candi Borobudur.",
            'content' => "<p><strong>MAGELANG</strong> — Kawasan penyangga Candi Borobudur di perbukitan Menoreh kian diminati pelancong domestik maupun mancanegara. Konsep wisata ramah alam terpadu di Borobudur Highland mampu mendongkrak lama tinggal wisatawan (length of stay) di wilayah Magelang Raya.</p><p>Para pengunjung tidak hanya disuguhi panorama matahari terbit dari atas awan, tetapi juga paket wisata edukasi kopi lokal Menoreh, pertunjukan seni tradisional warga desa wisata, hingga jalur trekking hutan pinus yang asri.</p><p>Badan Otorita Borobudur bersama pelaku desa wisata setempat memastikan seluruh fasilitas menerapkan prinsip pariwisata berkelanjutan dan memberdayakan ekonomi warga sekitar.</p>",
            'cover_url' => "https://images.unsplash.com/photo-1506744038136-46273834b3fb?w=800",
            'pdf_url' => "",
            'author_name' => "Denisa Putri",
            'author_role' => "Wartawan",
            'is_premium' => false,
            'status' => 'published',
            'published_at' => "2026-10-29 16:00:00+07",
            'created_at' => "2026-10-29 16:00:00+07"
        ],
        [
            'id' => 4,
            'category_id' => 6,
            'title' => "Kupat Tahu Legendaris Pojok Magelang Dinobatkan Sebagai Warisan Kuliner Autentik Nusantara",
            'slug' => "kupat-tahu-legendaris-pojok-magelang-warisan-kuliner",
            'category_name' => "Kuliner",
            'category_slug' => "kuliner",
            'excerpt' => "Kombinasi bumbu kacang lembut, kecap lokal khas, dan tahu goreng hangat tetap mempertahankan resep autentik sejak tahun 1942.",
            'content' => "<p><strong>MAGELANG</strong> — Siapa tak kenal Kupat Tahu Magelang? Kuliner legendaris yang digemari dari generasi ke generasi sejak 1942 ini kembali meraih apresiasi warisan kuliner autentik tingkat nasional.</p><p>Rahasia kelezatan kupat tahu khas Magelang terletak pada pemilihan kacang tanah sangrai tumbuk kasar yang dipadukan dengan bawang putih segar, irisan kol renyah, tauge pendek, bakwan iris, serta siraman kecap manis racikan tradisional.</p><p>Sejumlah tokoh nasional, seniman, hingga wisatawan mancanegara menjadikannya agenda wajib setiap kali berkunjung ke Kota Sejuta Bunga.</p>",
            'cover_url' => "https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=800",
            'pdf_url' => "",
            'author_name' => "Malik Salman",
            'author_role' => "Admin/Redaktur",
            'is_premium' => false,
            'status' => 'published',
            'published_at' => "2026-10-29 12:00:00+07",
            'created_at' => "2026-10-29 12:00:00+07"
        ],
        [
            'id' => 5,
            'category_id' => 3,
            'title' => "Petani Lereng Gunung Sumbing Sukses Kembangkan Sayur Organik Berorientasi Pasar Modern",
            'slug' => "petani-lereng-sumbing-sukses-kembangkan-sayur-organik",
            'category_name' => "News",
            'category_slug' => "news",
            'excerpt' => "Pemanfaatan sistem irigasi kabut modern dan pupuk alami meningkatkan hasil panen kubis dan wortel hingga 40 persen.",
            'content' => "<p><strong>KALIANGKRIK</strong> — Para petani muda di lereng Gunung Sumbing, Kabupaten Magelang, membuktikan efektivitas pertanian organik presisi. Hasil panen sayur segar kini diserap langsung oleh jaringan ritel modern dan hotel berbintang di Jawa Tengah dan DIY.</p><p>Melalui koperasi tani mandiri, para petani mengolah kompos fermentasi mandiri dan menerapkan jadwal tanam terpadu sehingga harga jual komoditas sayur tetap stabil di tingkat petani.</p>",
            'cover_url' => "https://images.unsplash.com/photo-1500937386664-56d1dfef3854?w=800",
            'pdf_url' => "",
            'author_name' => "Setyo Wuwuh",
            'author_role' => "Wartawan",
            'is_premium' => false,
            'status' => 'published',
            'published_at' => "2026-10-28 10:00:00+07",
            'created_at' => "2026-10-28 10:00:00+07"
        ],
        [
            'id' => 6,
            'category_id' => 1,
            'title' => "Liputan Eksklusif: Analisis Kesiapan Magelang Menuju Simpul Logistik Strategis Joglosemar",
            'slug' => "liputan-eksklusif-analisis-kesiapan-magelang-simpul-logistik",
            'category_name' => "Nasional",
            'category_slug' => "nasional",
            'excerpt' => "Pembangunan akses tol Semarang-Bawen-Yogya menempatkan wilayah Magelang pada posisi paling krusial bagi pertumbuhan ekonomi Jawa Tengah.",
            'content' => "<p><strong>MAGELANG RAYA</strong> — Kehadiran jaringan tol strategis Joglosemar (Yogyakarta-Solo-Semarang) membuka peluang raksasa bagi Magelang Raya. Kesiapan kawasan ekonomi terpadu, sub-terminal agribisnis, dan kesiapan SDM vokasi menjadi faktor kunci keberhasilan daerah merebut momentum investasi.</p><p>Dalam laporan khusus tim redaksi Magelang Ekspres, sinergi antara Pemerintah Kota dan Kabupaten Magelang sangat diperlukan agar arus wisatawan serta logistik tidak sekadar melintas, melainkan memberi nilai tambah langsung bagi pelaku usaha lokal.</p>",
            'cover_url' => "https://images.unsplash.com/photo-1486406146926-c627a92ad1ab?w=800",
            'pdf_url' => "",
            'author_name' => "Gatot Setia Budi",
            'author_role' => "Super Admin",
            'is_premium' => true,
            'status' => 'published',
            'published_at' => "2026-10-28 09:00:00+07",
            'created_at' => "2026-10-28 09:00:00+07"
        ]
    ];
}

function getSampleCategoriesFallback(): array
{
    return [
        ['id' => 1, 'name' => 'Nasional', 'slug' => 'nasional', 'description' => 'Berita nasional', 'article_count' => 2],
        ['id' => 2, 'name' => 'Kota Magelang', 'slug' => 'kota-magelang', 'description' => 'Dinamika perkotaan Magelang', 'article_count' => 1],
        ['id' => 3, 'name' => 'News', 'slug' => 'news', 'description' => 'Kabar umum dan terkini', 'article_count' => 1],
        ['id' => 4, 'name' => 'Jawa Tengah', 'slug' => 'jawa-tengah', 'description' => 'Perkembangan regional Jawa Tengah', 'article_count' => 0],
        ['id' => 5, 'name' => 'Wisata', 'slug' => 'wisata', 'description' => 'Pesona Borobudur dan alam', 'article_count' => 1],
        ['id' => 6, 'name' => 'Kuliner', 'slug' => 'kuliner', 'description' => 'Wisata kuliner legendaris Magelang', 'article_count' => 1],
        ['id' => 7, 'name' => 'Pendidikan', 'slug' => 'pendidikan', 'description' => 'Inovasi pelajar dan kampus', 'article_count' => 0],
        ['id' => 8, 'name' => 'Olahraga', 'slug' => 'olahraga', 'description' => 'Kabar olahraga dan komunitas', 'article_count' => 0]
    ];
}

function getSamplePublicationsFallback(): array
{
    return [
        ['id' => 1, 'title' => "Harian Magelang Ekspres - Edisi Utama Terbitan Pagi", 'publication_date' => "2026-10-30", 'is_premium' => false, 'cover_url' => "https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600", 'pdf_url' => ""],
        ['id' => 2, 'title' => "Magelang Ekspres - Edisi Khusus Akhir Pekan", 'publication_date' => "2026-10-29", 'is_premium' => true, 'cover_url' => "https://images.unsplash.com/photo-1504711434969-e33886168f5c?w=600", 'pdf_url' => ""],
        ['id' => 3, 'title' => "Radar Kedu & Borobudur - Edisi Daerah Terlengkap", 'publication_date' => "2026-10-28", 'is_premium' => false, 'cover_url' => "https://images.unsplash.com/photo-1586339949916-3e9457bef6d3?w=600", 'pdf_url' => ""],
        ['id' => 4, 'title' => "Sorot Bisnis & Pendidikan - Edisi Mingguan Magelang", 'publication_date' => "2026-10-27", 'is_premium' => true, 'cover_url' => "https://images.unsplash.com/photo-1497633762265-9d179a990aa6?w=600", 'pdf_url' => ""]
    ];
}

function getLocalStorePath(): string
{
    $dir = dirname(__DIR__) . '/storage';
    if (!is_dir($dir)) {
        @mkdir($dir, 0777, true);
    }
    return $dir . '/db_store.json';
}

function getClientDeviceId(array $input = []): string
{
    $hdr = trim((string)($_SERVER['HTTP_X_DEVICE_ID'] ?? $input['device_id'] ?? $_GET['device_id'] ?? ''));
    if ($hdr !== '') {
        return substr(preg_replace('/[^a-zA-Z0-9_-]/', '', $hdr), 0, 64);
    }
    $ua = (string)($_SERVER['HTTP_USER_AGENT'] ?? 'unknown-agent');
    $ip = (string)($_SERVER['REMOTE_ADDR'] ?? '127.0.0.1');
    return 'dev_' . substr(hash('sha256', $ip . '|' . $ua), 0, 20);
}

/**
 * Enforces strict max 3 active devices per account.
 */
function enforceMaxThreeDevices(array &$accountRecord, string $deviceId): array
{
    $now = time();
    $devices = is_array($accountRecord['active_devices'] ?? null) ? $accountRecord['active_devices'] : [];

    // Remove devices inactive for > 30 days
    $devices = array_values(array_filter($devices, function ($d) use ($now) {
        return ($now - (int)($d['last_active_ts'] ?? $now)) < (30 * 86400);
    }));

    $foundIdx = null;
    foreach ($devices as $idx => $d) {
        if (($d['device_id'] ?? '') === $deviceId) {
            $foundIdx = $idx;
            break;
        }
    }

    if ($foundIdx === null && count($devices) >= 3) {
        $accountRecord['active_devices'] = $devices;
        return [
            'allowed' => false,
            'count' => count($devices),
            'max' => 3,
            'devices' => $devices
        ];
    }

    $ua = substr((string)($_SERVER['HTTP_USER_AGENT'] ?? 'Browser / Mobile Device'), 0, 90);
    $ip = (string)($_SERVER['REMOTE_ADDR'] ?? '127.0.0.1');
    $entry = [
        'device_id' => $deviceId,
        'user_agent' => $ua,
        'ip' => $ip,
        'last_active' => date('Y-m-d H:i:s', $now),
        'last_active_ts' => $now
    ];

    if ($foundIdx !== null) {
        $devices[$foundIdx] = $entry;
    } else {
        $devices[] = $entry;
    }

    $accountRecord['active_devices'] = array_values($devices);
    return [
        'allowed' => true,
        'count' => count($accountRecord['active_devices']),
        'max' => 3,
        'devices' => $accountRecord['active_devices']
    ];
}

function removeDeviceOnLogout(array &$accountRecord, string $deviceId): void
{
    $devices = is_array($accountRecord['active_devices'] ?? null) ? $accountRecord['active_devices'] : [];
    if ($deviceId !== '') {
        $devices = array_values(array_filter($devices, fn($d) => ($d['device_id'] ?? '') !== $deviceId));
    } else {
        array_pop($devices);
    }
    $accountRecord['active_devices'] = $devices;
}

/**
 * Moves any deleted item into the 30-day Recycle Bin (Sampah Daur Ulang 30 Hari).
 */
function moveToTrash(array &$store, string $collectionKey, string $typeLabel, array $item, string $titleKey = 'title'): array
{
    if (!isset($store['trash']) || !is_array($store['trash'])) {
        $store['trash'] = [];
    }
    $maxTrashId = 0;
    foreach ($store['trash'] as $t) {
        if ((int)($t['trash_id'] ?? 0) > $maxTrashId) {
            $maxTrashId = (int)$t['trash_id'];
        }
    }
    $now = time();
    $expiresTs = $now + (30 * 86400);
    $title = (string)($item[$titleKey] ?? $item['full_name'] ?? $item['name'] ?? $item['user_name'] ?? ('Item #' . ($item['id'] ?? '')));
    $trashItem = [
        'trash_id' => $maxTrashId + 1,
        'collection' => $collectionKey,
        'type_label' => $typeLabel,
        'original_id' => $item['id'] ?? 0,
        'title' => $title,
        'deleted_at' => date('Y-m-d H:i:s', $now),
        'deleted_at_ts' => $now,
        'expires_at' => date('Y-m-d H:i:s', $expiresTs),
        'expires_at_ts' => $expiresTs,
        'days_remaining' => 30,
        'payload' => $item
    ];
    array_unshift($store['trash'], $trashItem);
    return $trashItem;
}

function formatSubscriptionDuration(?string $startedAt, int $monthsCount = 1): string
{
    if (!$startedAt) {
        return $monthsCount > 0 ? "{$monthsCount} Bulan" : 'Belum berlangganan';
    }
    $startTs = strtotime($startedAt);
    if (!$startTs) {
        return "{$monthsCount} Bulan";
    }
    $days = max(1, (int)floor((time() - $startTs) / 86400) + 1);
    $sinceStr = date('d M Y', $startTs);
    return "{$monthsCount} Bulan ({$days} hari berjalan sejak {$sinceStr})";
}

function getOfficialCompanyProfile(): array
{
    return [
        'brand_name' => 'MAGELANG EKSPRES',
        'slogan' => 'Korane Wong Kedu',
        'tagline' => 'Akurat, Terpercaya, dan Menginspirasi',
        'legal_entity' => 'PT. Wahana Semesta Magelang',
        'parent_group' => 'Grup Jawa Pos',
        'established_date' => '5 Juli 2010',
        'description' => 'Magelang Ekspres berdiri pada tanggal 5 Juli 2010, dikelola oleh manajemen profesional di bawah naungan PT. Wahana Semesta Magelang (Grup Jawa Pos) yang telah terbukti berhasil mengelola lebih dari 200 perusahaan pers di seluruh Indonesia.',
        'publication_type' => 'Harian Umum Magelang Ekspres',
        'publisher' => 'PT. Wahana Semesta Magelang',
        'publish_time' => 'Pagi hari',
        'page_count_default' => 12,
        'publish_frequency' => '5 kali seminggu',
        'circulation' => '2.650 eksemplar per hari',
        'paper_size' => 'Lebar: 325 mm, Tinggi: 560 mm (Junior broadsheet)',
        'page_size' => 'Lebar: 300 mm, Tinggi: 540 mm',
        'column_info' => 'Jumlah kolom 7, jarak antar kolom 3 mm (hal dalam), 4 mm (hal luar)',
        'column_widths' => [
            '1 kolom' => '40 mm',
            '2 kolom' => '82 mm',
            '3 kolom' => '126 mm',
            '4 kolom' => '162 mm',
            '5 kolom' => '205 mm',
            '6 kolom' => '246 mm',
            '7 kolom' => '300 mm',
            '14 kolom' => '600 mm (center spread)',
        ],
        'distribution_areas' => [
            ['region' => 'Kota/Kab. Magelang', 'percent' => '45,3%'],
            ['region' => 'Wonosobo', 'percent' => '25,8%'],
            ['region' => 'Purworejo', 'percent' => '15,3%'],
            ['region' => 'Temanggung', 'percent' => '13,6%'],
        ],
        'office_name' => 'Harian Umum Magelang Ekspres',
        'office_address' => 'Jl. A. Yani No. 348 Kedungsari Kota Magelang',
        'phone' => '0293-310846',
        'editorial_email' => 'magelangekspres@yahoo.co.id',
        'advertising_email' => 'iklanmglekspres@gmail.com',
        'npwp_holder' => 'PT. Wahana Semesta Magelang',
        'npwp' => '02.840.142.0-524.000',
    ];
}

function getDefaultSocialLinks(): array
{
    return [
        [
            'id' => 1,
            'platform' => 'instagram',
            'label' => 'Instagram',
            'icon_class' => 'fa-brands fa-instagram',
            'url' => 'https://www.instagram.com/magelangekspres.id?psln=MWlldzV0bzhvdjQ3MQ==',
            'is_active' => true,
            'sort_order' => 1,
        ],
        [
            'id' => 2,
            'platform' => 'facebook',
            'label' => 'Facebook',
            'icon_class' => 'fa-brands fa-facebook-f',
            'url' => 'https://www.facebook.com/magelangekspres',
            'is_active' => true,
            'sort_order' => 2,
        ],
        [
            'id' => 3,
            'platform' => 'youtube',
            'label' => 'YouTube',
            'icon_class' => 'fa-brands fa-youtube',
            'url' => 'https://www.youtube.com/@magelangekspres',
            'is_active' => true,
            'sort_order' => 3,
        ],
        [
            'id' => 4,
            'platform' => 'x',
            'label' => 'X (Twitter)',
            'icon_class' => 'fa-brands fa-x-twitter',
            'url' => 'https://x.com/magelangekspres',
            'is_active' => true,
            'sort_order' => 4,
        ],
        [
            'id' => 5,
            'platform' => 'tiktok',
            'label' => 'TikTok',
            'icon_class' => 'fa-brands fa-tiktok',
            'url' => 'https://www.tiktok.com/@magelangekspres',
            'is_active' => true,
            'sort_order' => 5,
        ],
        [
            'id' => 6,
            'platform' => 'globe',
            'label' => 'Portal Disway ME',
            'icon_class' => 'fa-solid fa-globe',
            'url' => 'https://magelangekspres.disway.id/kategori/kota-magelang',
            'is_active' => true,
            'sort_order' => 6,
        ],
    ];
}

function resolveSocialIconClass(string $platform): string
{
    $map = [
        'instagram' => 'fa-brands fa-instagram',
        'facebook'  => 'fa-brands fa-facebook-f',
        'youtube'   => 'fa-brands fa-youtube',
        'tiktok'    => 'fa-brands fa-tiktok',
        'x'         => 'fa-brands fa-x-twitter',
        'twitter'   => 'fa-brands fa-x-twitter',
        'whatsapp'  => 'fa-brands fa-whatsapp',
        'telegram'  => 'fa-brands fa-telegram',
        'linkedin'  => 'fa-brands fa-linkedin-in',
        'threads'   => 'fa-brands fa-threads',
        'globe'     => 'fa-solid fa-globe',
        'website'   => 'fa-solid fa-globe',
    ];
    $key = strtolower(trim($platform));
    return $map[$key] ?? 'fa-solid fa-link';
}

/**
 * Kompresi PDF Lossless (tanpa menurunkan resolusi visual gambar, font, atau ketajaman teks):
 * 1) Menghapus metadata XML XMP tidak perlu & komentar berlebihan.
 * 2) Mengompresi stream objek tak terkompresi menggunakan FlateDecode (zlib level 9 lossless).
 * 3) Hanya menyimpan versi baru jika ukuran lebih kecil & tetap valid %PDF.
 */
function optimizePdfLossless(string $rawBytes): array
{
    $origSize = strlen($rawBytes);
    if ($origSize < 64 || substr($rawBytes, 0, 4) !== '%PDF') {
        return ['bytes' => $rawBytes, 'original_bytes' => $origSize, 'compressed_bytes' => $origSize, 'saved_percent' => 0.0];
    }

    $opt = $rawBytes;

    // 1. Hapus padding whitespace pada XMP packet (<?xpacket ...>) secara aman tanpa rusak xref
    $opt = preg_replace('/<\?xpacket begin=.*?\?>\s*/s', '', $opt) ?? $opt;
    $opt = preg_replace('/\n[ \t]{20,}\n/', "\n", $opt) ?? $opt;

    // 2. Kompresi stream konten non-filter dengan FlateDecode lossless bila tersedia gzcompress
    if (function_exists('gzcompress')) {
        $opt = preg_replace_callback(
            '/<<((?:(?!>>|\/Filter|\/Image|\/Subtype\s*\/Image).)*?)\/Length\s+(\d+)((?:(?!>>|\/Filter|\/Image|\/Subtype\s*\/Image).)*?)>>\s*stream\r?\n(.*?)\r?\nendstream/s',
            function (array $m): string {
                $streamData = $m[4];
                if (strlen($streamData) < 256) return $m[0];
                $compressed = @gzcompress($streamData, 9);
                if ($compressed === false || strlen($compressed) >= strlen($streamData) - 24) {
                    return $m[0];
                }
                $newLen = strlen($compressed);
                return '<<' . $m[1] . '/Filter /FlateDecode /Length ' . $newLen . $m[3] . ">>\nstream\n" . $compressed . "\nendstream";
            },
            $opt
        ) ?? $opt;
    }

    if (strlen($opt) >= $origSize || substr($opt, 0, 4) !== '%PDF') {
        return ['bytes' => $rawBytes, 'original_bytes' => $origSize, 'compressed_bytes' => $origSize, 'saved_percent' => 0.0];
    }

    $newSize = strlen($opt);
    $savedPct = $origSize > 0 ? round((($origSize - $newSize) / $origSize) * 100, 1) : 0.0;
    return [
        'bytes' => $opt,
        'original_bytes' => $origSize,
        'compressed_bytes' => $newSize,
        'saved_percent' => $savedPct,
    ];
}

function buildDefaultReadingModeForPublications(array $publications): array
{
    $templates = [
        [
            'slot_order' => 1,
            'page_number' => 1,
            'category_name' => 'Berita Utama',
            'title_prefix' => 'Akselerasi Ekonomi Digital & Ekosistem UMKM Kedu Raya',
            'cover_image' => 'https://images.unsplash.com/photo-1504711434969-e33886168f5c?w=900&q=80',
            'author_name' => 'Gatot Setia Budi',
            'content' => '<p><strong>MAGELANG</strong> — Transformasi ekosistem ekonomi digital di wilayah Kedu Raya menunjukkan tren pertumbuhan yang sangat positif sepanjang tahun ini. Pelaku UMKM di Kota dan Kabupaten Magelang, Temanggung, Wonosobo, hingga Purworejo kini aktif memperluas jangkauan pemasaran melalui katalog daring dan pembayaran nontunai terpadu.</p><p>Dukungan kolaborasi antara pemerintah daerah, perbankan, serta jaringan media lokal Harian Umum Magelang Ekspres memperkuat daya saing produk unggulan daerah di tingkat nasional.</p>',
        ],
        [
            'slot_order' => 2,
            'page_number' => 2,
            'category_name' => 'Kota Magelang',
            'title_prefix' => 'Revitalisasi Koridor Alun-Alun & Ruang Publik Ramah Pejalan Kaki',
            'cover_image' => 'https://images.unsplash.com/photo-1541872703-74c5e44368f9?w=900&q=80',
            'author_name' => 'Wiwid Arif',
            'content' => '<p><strong>KOTA MAGELANG</strong> — Penataan kawasan pusat Kota Magelang kembali mencuri perhatian warga maupun wisatawan. Jalur pedestrian yang lebih lebar, penerangan taman estetik, serta ruang terbuka hijau inklusif menjadikan Alun-Alun sebagai etalase kota jasa modern tanpa meninggalkan identitas sejarah.</p><p>Para pelaku kuliner dan ekonomi kreatif sekitar kawasan mencatat kenaikan kunjungan signifikan setiap akhir pekan.</p>',
        ],
        [
            'slot_order' => 3,
            'page_number' => 4,
            'category_name' => 'Wisata & Budaya',
            'title_prefix' => 'Daya Tarik Borobudur & Lereng Sumbing Dongkrak Kunjungan Wisatawan',
            'cover_image' => 'https://images.unsplash.com/photo-1596402184320-417e7178b2cd?w=900&q=80',
            'author_name' => 'Setyo Wuwuh',
            'content' => '<p><strong>KABUPATEN MAGELANG</strong> — Kawasan destinasi super prioritas Borobudur bersinergi dengan desa wisata lereng Sumbing dan Merbabu menghadirkan paket perjalanan budaya, kuliner tradisional, serta penginapan homestay berstandar tinggi.</p><p>Peningkatan kualitas akses transportasi dan promosi digital turut mendorong lama tinggal wisatawan di wilayah Kedu Raya.</p>',
        ],
        [
            'slot_order' => 4,
            'page_number' => 7,
            'category_name' => 'Pendidikan',
            'title_prefix' => 'Inovasi Riset Pertanian Cerdas Mahasiswa & Petani Milenial Kedu',
            'cover_image' => 'https://images.unsplash.com/photo-1497633762265-9d179a990aa6?w=900&q=80',
            'author_name' => 'Tim Redaksi ME',
            'content' => '<p><strong>MAGELANG</strong> — Kolaborasi perguruan tinggi dan kelompok petani muda di wilayah Magelang dan Temanggung melahirkan sistem irigasi otomatis berbasis sensor kelembapan tanah yang hemat air hingga 35 persen.</p><p>Teknologi tepat guna ini membantu menjaga mutu panen hortikultura dan kopi unggulan lereng pegunungan secara berkelanjutan.</p>',
        ],
        [
            'slot_order' => 5,
            'page_number' => 10,
            'category_name' => 'Bisnis & Ekonomi',
            'title_prefix' => 'Sentra Kerajinan & Industri Kreatif Kedu Tembus Pasar Ekspor',
            'cover_image' => 'https://images.unsplash.com/photo-1586339949916-3e9457bef6d3?w=900&q=80',
            'author_name' => 'Gatot Setia Budi',
            'content' => '<p><strong>MUNTILAN</strong> — Perajin pahat batu, anyaman bambu, dan furnitur kayu di wilayah Magelang Raya berhasil mempertahankan permintaan ekspor ke Eropa dan Asia Timur dengan standar kurasi kualitas internasional.</p><p>Pelatihan desain modern dan sertifikasi bahan ramah lingkungan menjadi kunci utama ekspansi pasar global.</p>',
        ],
    ];

    $items = [];
    $idCounter = 1;
    foreach ($publications as $pub) {
        $pubId = (int)($pub['id'] ?? 1);
        $pubTitle = (string)($pub['title'] ?? 'Edisi Magelang Ekspres');
        $pubDate = (string)($pub['publication_date'] ?? date('Y-m-d'));
        foreach ($templates as $tpl) {
            $slot = (int)$tpl['slot_order'];
            $slugBase = strtolower(trim(preg_replace('/[^a-z0-9]+/i', '-', $tpl['title_prefix']), '-'));
            $isFreeItem = ($idCounter === 1);
            $plainDesc = trim(preg_replace('/\s+/', ' ', strip_tags($tpl['content'])));
            $items[] = [
                'id' => $idCounter++,
                'publication_id' => $pubId,
                'publication_title' => $pubTitle,
                'article_id' => null,
                'slot_order' => $slot,
                'page_number' => min(8, (int)$tpl['page_number']),
                'category_name' => 'Mode Baca',
                'title' => $tpl['title_prefix'],
                'description' => mb_substr($plainDesc, 0, 155),
                'share_slug' => 'baca-ed' . $pubId . '-s' . $slot . '-' . substr($slugBase, 0, 32),
                'excerpt' => mb_substr($plainDesc, 0, 155),
                'content' => $tpl['content'],
                'cover_image' => $tpl['cover_image'],
                'cover_caption' => '',
                'cover_credit' => '',
                'cover_source' => '',
                'author_name' => $tpl['author_name'],
                'reporter_name' => $tpl['author_name'],
                'editor_name' => 'Gatot Setia Budi',
                'is_premium' => !$isFreeItem,
                'is_headline' => ($slot === 1),
                'status' => 'published',
                'sync_to_news' => true,
                'published_at' => $pubDate . ' 08:00:00',
                'created_at' => date('Y-m-d H:i:s'),
            ];
        }
    }
    return $items;
}

function syncReadingModeItemToArticles(array &$store, array &$rmItem): void
{
    if (empty($rmItem['sync_to_news'])) return;
    $articles = $store['articles'] ?? [];
    $linkedId = (int)($rmItem['article_id'] ?? 0);
    $foundIdx = null;
    foreach ($articles as $idx => $a) {
        if (($linkedId > 0 && (int)($a['id'] ?? 0) === $linkedId) ||
            (!empty($rmItem['share_slug']) && ($a['reading_mode_slug'] ?? '') === $rmItem['share_slug'])) {
            $foundIdx = $idx;
            break;
        }
    }

    $catName = 'Mode Baca';
    $catSlug = 'mode-baca';
    $cleanDesc = trim((string)($rmItem['description'] ?? $rmItem['excerpt'] ?? ''));
    if ($cleanDesc === '') {
        $plain = trim(preg_replace('/\s+/', ' ', strip_tags((string)($rmItem['content'] ?? ''))));
        $cleanDesc = mb_substr($plain, 0, 160);
    }
    $reporterName = trim((string)($rmItem['reporter_name'] ?? $rmItem['author_name'] ?? ''));
    $editorName = trim((string)($rmItem['editor_name'] ?? 'Redaksi Magelang Ekspres')) ?: 'Redaksi Magelang Ekspres';
    $authorDisplay = $reporterName !== '' ? $reporterName : $editorName;
    $isPremium = array_key_exists('is_premium', $rmItem) ? (bool)$rmItem['is_premium'] : true;
    $status = trim((string)($rmItem['status'] ?? 'published')) ?: 'published';
    $publishedAt = trim((string)($rmItem['published_at'] ?? date('Y-m-d H:i:s'))) ?: date('Y-m-d H:i:s');

    if ($foundIdx !== null) {
        $store['articles'][$foundIdx]['title'] = $rmItem['title'];
        $store['articles'][$foundIdx]['category'] = $catName;
        $store['articles'][$foundIdx]['category_name'] = $catName;
        $store['articles'][$foundIdx]['category_slug'] = $catSlug;
        $store['articles'][$foundIdx]['description'] = $cleanDesc;
        $store['articles'][$foundIdx]['excerpt'] = $cleanDesc;
        $store['articles'][$foundIdx]['summary'] = $cleanDesc;
        $store['articles'][$foundIdx]['content'] = $rmItem['content'];
        $store['articles'][$foundIdx]['cover_url'] = $rmItem['cover_image'];
        $store['articles'][$foundIdx]['cover_image'] = $rmItem['cover_image'];
        $store['articles'][$foundIdx]['cover_caption'] = (string)($rmItem['cover_caption'] ?? '');
        $store['articles'][$foundIdx]['cover_credit'] = (string)($rmItem['cover_credit'] ?? '');
        $store['articles'][$foundIdx]['cover_source'] = (string)($rmItem['cover_source'] ?? '');
        $store['articles'][$foundIdx]['author_name'] = $authorDisplay;
        $store['articles'][$foundIdx]['reporter_name'] = $reporterName;
        $store['articles'][$foundIdx]['editor_name'] = $editorName;
        $store['articles'][$foundIdx]['is_premium'] = $isPremium;
        $store['articles'][$foundIdx]['is_headline'] = !empty($rmItem['is_headline']);
        $store['articles'][$foundIdx]['status'] = $status;
        $store['articles'][$foundIdx]['published_at'] = $publishedAt;
        $store['articles'][$foundIdx]['reading_mode_id'] = (int)$rmItem['id'];
        $store['articles'][$foundIdx]['reading_mode_slug'] = $rmItem['share_slug'];
        $store['articles'][$foundIdx]['publication_id'] = (int)($rmItem['publication_id'] ?? 0);
        $store['articles'][$foundIdx]['updated_at'] = date('Y-m-d H:i:s');
        $rmItem['article_id'] = (int)$store['articles'][$foundIdx]['id'];
        return;
    }

    $maxId = 0;
    foreach ($articles as $a) {
        if ((int)($a['id'] ?? 0) > $maxId) $maxId = (int)$a['id'];
    }
    $newArtId = $maxId + 1;
    $newArt = [
        'id' => $newArtId,
        'category_id' => 1,
        'category' => $catName,
        'category_name' => $catName,
        'category_slug' => $catSlug,
        'title' => $rmItem['title'],
        'slug' => $rmItem['share_slug'] ?: ('mode-baca-' . $newArtId),
        'description' => $cleanDesc,
        'excerpt' => $cleanDesc,
        'summary' => $cleanDesc,
        'content' => $rmItem['content'],
        'cover_url' => $rmItem['cover_image'],
        'cover_image' => $rmItem['cover_image'],
        'cover_caption' => (string)($rmItem['cover_caption'] ?? ''),
        'cover_credit' => (string)($rmItem['cover_credit'] ?? ''),
        'cover_source' => (string)($rmItem['cover_source'] ?? ''),
        'author_name' => $authorDisplay,
        'reporter_name' => $reporterName,
        'editor_name' => $editorName,
        'author_role' => 'Redaksi Mode Baca',
        'is_premium' => $isPremium,
        'is_headline' => !empty($rmItem['is_headline']),
        'is_from_reading_mode' => true,
        'reading_mode_id' => (int)$rmItem['id'],
        'reading_mode_slug' => $rmItem['share_slug'],
        'publication_id' => (int)($rmItem['publication_id'] ?? 0),
        'status' => $status,
        'published_at' => $publishedAt,
        'created_at' => date('Y-m-d H:i:s'),
    ];
    array_unshift($store['articles'], $newArt);
    $rmItem['article_id'] = $newArtId;
}

function loadLocalStore(): array
{
    $path = getLocalStorePath();
    $defaultLogo = '';
    $logoDir = __DIR__ . '/uploads/logo';
    if (is_dir($logoDir)) {
        $files = glob($logoDir . '/*.{jpg,jpeg,png,webp,svg}', GLOB_BRACE);
        if (!empty($files)) {
            $validFiles = array_filter($files, function($f) {
                $bn = basename($f);
                return !str_contains($bn, 'a9aa44db') && !str_contains($bn, 'logo.jpeg');
            });
            if (!empty($validFiles)) {
                usort($validFiles, fn($a, $b) => filemtime($b) <=> filemtime($a));
                $latestLogoFile = basename($validFiles[0]);
                $assetsUploadLogoDir = dirname(__DIR__, 2) . '/assets/uploads/logo';
                if (!is_dir($assetsUploadLogoDir)) {
                    @mkdir($assetsUploadLogoDir, 0777, true);
                }
                if (!file_exists($assetsUploadLogoDir . '/' . $latestLogoFile)) {
                    @copy($validFiles[0], $assetsUploadLogoDir . '/' . $latestLogoFile);
                }
                $defaultLogo = '../assets/uploads/logo/' . $latestLogoFile;
            }
        }
    }

    $defaults = [
        'version' => 4,
        'settings' => [
            'site_name' => 'Magelang Ekspres',
            'site_tagline' => 'Akurat, Terpercaya, dan Menginspirasi',
            'site_logo' => $defaultLogo,
            'breaking_news' => 'Presiden Prabowo mencari Gubernur Jabar Dedi Mulyadi saat Rakornas TPAKD 2026 di Jakarta',
            'subscription_price' => '25000',
            'merchant_name' => 'PT Wahana Semesta Magelang Digital',
            'bank_account' => '185-00-0396800-2 (Mandiri Magelang)',
            'whatsapp_qris_number' => '6281226888846',
            'office_address' => 'Jl. Ahmad Yani No.348, Kedungsari, Kec. Magelang Utara, Kota Magelang, Jawa Tengah 59155',
            'office_phone' => '(0293) 310846',
            'office_hours' => 'Senin – Jumat pukul 09.00 – 16.00 WIB (Sabtu – Minggu libur)',
            'instagram_url' => 'https://www.instagram.com/magelangekspres.id?psln=MWlldzV0bzhvdjQ3MQ==',
            'youtube_main_url' => 'https://www.youtube.com/embed/dQw4w9WgXcQ',
            'youtube_main_title' => 'Liputan Khusus: Pesona Wisata & Pembangunan Magelang Raya',
            'short_1_title' => 'Penanganan Cepat Kebakaran Hutan di Lereng Gunung',
            'short_2_title' => 'Suasana Pagi di Alun-Alun Kota Magelang',
            'short_3_title' => 'Proses Cetak Edisi Cetak Harian Magelang Ekspres'
        ],
        'staff' => getOfficial14StaffDefaults(),
        'articles' => [],
        'categories' => getSampleCategoriesFallback(),
        'publications' => getSamplePublicationsFallback(),
        'social_links' => getDefaultSocialLinks(),
        'reading_mode_articles' => buildDefaultReadingModeForPublications(getSamplePublicationsFallback()),
        'company_profile' => getOfficialCompanyProfile(),
        // HONEST INITIAL STATE: Empty until real users register, read, or scan QRIS!
        'readers' => [],
        'payments' => [],
        'trash' => [],
        'analytics' => [
            'total_views' => 0,
            'unique_visitors' => [],
            'qris_scans' => 0,
            'recent_reads' => []
        ],
        'saved_articles' => []
    ];

    if (!file_exists($path)) {
        saveLocalStore($defaults);
        return $defaults;
    }

    $raw = @file_get_contents($path);
    $data = $raw ? json_decode($raw, true) : null;
    if (!is_array($data) || ($data['version'] ?? 0) < 4) {
        if (is_array($data)) {
            $defaults['settings'] = array_merge($defaults['settings'], $data['settings'] ?? []);
            if (isset($data['articles']) && is_array($data['articles'])) $defaults['articles'] = $data['articles'];
            if (!empty($data['staff'])) $defaults['staff'] = $data['staff'];
            if (!empty($data['categories'])) $defaults['categories'] = $data['categories'];
            if (!empty($data['publications'])) $defaults['publications'] = $data['publications'];
            // Filter out old dummy seed reader 'pembaca@gmail.com' so stats are 100% honest
            if (!empty($data['readers']) && is_array($data['readers'])) {
                $defaults['readers'] = array_values(array_filter($data['readers'], fn($r) => ($r['email'] ?? '') !== 'pembaca@gmail.com'));
            }
            if (!empty($data['payments']) && is_array($data['payments'])) {
                $defaults['payments'] = array_values(array_filter($data['payments'], fn($p) => ($p['user_email'] ?? '') !== 'pembaca@gmail.com'));
            }
            if (!empty($data['trash']) && is_array($data['trash'])) {
                $defaults['trash'] = $data['trash'];
            }
            if (!empty($data['analytics']) && is_array($data['analytics'])) {
                $defaults['analytics'] = array_merge($defaults['analytics'], $data['analytics']);
            }
        }
        saveLocalStore($defaults);
        return $defaults;
    }

    $now = time();
    $dirty = false;

    // 1. Expire online status if last_seen > 60 seconds ago
    if (!empty($data['staff']) && is_array($data['staff'])) {
        foreach ($data['staff'] as &$st) {
            $lastSeen = (int)($st['last_seen'] ?? 0);
            $shouldBeOnline = ($st['is_online'] ?? false) && ($lastSeen > 0) && (($now - $lastSeen) <= 60);
            if (($st['is_online'] ?? false) !== $shouldBeOnline) {
                $st['is_online'] = $shouldBeOnline;
                $dirty = true;
            }
        }
        unset($st);
    }

    // 2. Automatically purge Trash items older than 30 days (Sampah 30 Hari Hilang Otomatis)
    if (!empty($data['trash']) && is_array($data['trash'])) {
        $beforeCount = count($data['trash']);
        $keptTrash = [];
        foreach ($data['trash'] as $tItem) {
            $expTs = (int)($tItem['expires_at_ts'] ?? (($tItem['deleted_at_ts'] ?? $now) + 30 * 86400));
            if ($now < $expTs) {
                $tItem['days_remaining'] = max(1, (int)ceil(($expTs - $now) / 86400));
                $keptTrash[] = $tItem;
            }
        }
        if (count($keptTrash) !== $beforeCount) {
            $dirty = true;
        }
        $data['trash'] = $keptTrash;
    } else {
        $data['trash'] = [];
    }

    // 3. Automatically expire reader subscriptions whose end date has passed
    if (!empty($data['readers']) && is_array($data['readers'])) {
        foreach ($data['readers'] as &$r) {
            if (!empty($r['is_subscribed']) && !empty($r['subscription_expires_at'])) {
                $expTs = strtotime((string)$r['subscription_expires_at']);
                if ($expTs && $now >= $expTs) {
                    $r['is_subscribed'] = false;
                    $r['subscription_status'] = 'expired';
                    $dirty = true;
                }
            }
        }
        unset($r);
    } else {
        $data['readers'] = [];
    }

    if (!isset($data['analytics']) || !is_array($data['analytics'])) {
        $data['analytics'] = [
            'total_views' => 0,
            'unique_visitors' => [],
            'qris_scans' => 0,
            'recent_reads' => []
        ];
        $dirty = true;
    }

    // 4. Pastikan social_links, reading_mode_articles, dan company_profile selalu terisi
    if (empty($data['social_links']) || !is_array($data['social_links'])) {
        $data['social_links'] = getDefaultSocialLinks();
        $dirty = true;
    }
    if (empty($data['reading_mode_articles']) || !is_array($data['reading_mode_articles'])) {
        $data['reading_mode_articles'] = buildDefaultReadingModeForPublications($data['publications'] ?? getSamplePublicationsFallback());
        $dirty = true;
    }
    // Kebijakan satu kali: seluruh artikel Mode Baca & Berita dibuat Premium, sisakan 1 Free
    if (empty($data['meta']['reading_mode_premium_policy_v1'])) {
        if (!isset($data['meta']) || !is_array($data['meta'])) {
            $data['meta'] = [];
        }
        $rmIdx = 0;
        foreach ($data['reading_mode_articles'] as &$rmItem) {
            $rmItem['is_premium'] = ($rmIdx !== 0);
            if (!isset($rmItem['description'])) $rmItem['description'] = (string)($rmItem['excerpt'] ?? '');
            if (!isset($rmItem['reporter_name'])) $rmItem['reporter_name'] = (string)($rmItem['author_name'] ?? '');
            if (!isset($rmItem['editor_name'])) $rmItem['editor_name'] = 'Gatot Setia Budi';
            if (!isset($rmItem['status'])) $rmItem['status'] = 'published';
            $rmIdx++;
        }
        unset($rmItem);

        $artIdx = 0;
        foreach ($data['articles'] as &$artItem) {
            $artItem['is_premium'] = ($artIdx !== 0);
            if (!isset($artItem['description'])) $artItem['description'] = (string)($artItem['excerpt'] ?? '');
            if (!isset($artItem['reporter_name'])) $artItem['reporter_name'] = (string)($artItem['author_name'] ?? '');
            if (!isset($artItem['editor_name'])) $artItem['editor_name'] = 'Gatot Setia Budi';
            $artIdx++;
        }
        unset($artItem);

        $data['meta']['reading_mode_premium_policy_v1'] = true;
        $dirty = true;
    }
    if (empty($data['company_profile']) || !is_array($data['company_profile'])) {
        $data['company_profile'] = getOfficialCompanyProfile();
        $dirty = true;
    }

    if ($dirty) {
        saveLocalStore($data);
    }

    return $data;
}

function saveLocalStore(array $store): void
{
    $path = getLocalStorePath();
    @file_put_contents($path, json_encode($store, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), LOCK_EX);
}

/* ============================================================
 * DYNAMIC MULTI-PAGE PDF GENERATOR (%PDF-1.4)
 * ============================================================ */

function pdfEscapeText(string $text): string
{
    // Normalize UTF-8 characters to ASCII/WinAnsi safe equivalents
    $replacements = [
        "—" => "-", "–" => "-", "“" => '"', "”" => '"',
        "‘" => "'", "’" => "'", "•" => "*", "…" => "..."
    ];
    $text = strtr($text, $replacements);
    $text = @iconv('UTF-8', 'ISO-8859-1//TRANSLIT//IGNORE', $text) ?: $text;
    return str_replace(['\\', '(', ')', "\r", "\n"], ['\\\\', '\\(', '\\)', '', ' '], $text);
}

function generateValidPdfBinary(string $title, string $author, string $role, string $date, string $category, string $htmlContent): string
{
    $plain = html_entity_decode(strip_tags(str_replace(['</p>', '<br>', '<br/>'], ["\n\n", "\n", "\n"], $htmlContent)), ENT_QUOTES | ENT_HTML5, 'UTF-8');
    $paragraphs = array_values(array_filter(array_map('trim', preg_split("/\n+/", $plain))));
    if (empty($paragraphs)) {
        $paragraphs = [$title];
    }

    // Wrap text lines to fit A4 width (approx 78 chars per line at 11pt)
    $allLines = [];
    foreach ($paragraphs as $p) {
        $wrapped = explode("\n", wordwrap($p, 76, "\n", true));
        foreach ($wrapped as $wLine) {
            $allLines[] = $wLine;
        }
        $allLines[] = ''; // Blank line between paragraphs
    }

    // Paginate lines (approx 36 body lines per page)
    $pagesLines = array_chunk($allLines, 34);
    if (empty($pagesLines)) {
        $pagesLines = [['']];
    }

    // Repeat into at least 2 pages so Flipbook magazine always has multiple pages to flip
    if (count($pagesLines) === 1) {
        $pagesLines[] = [
            "--- HALAMAN LANJUTAN & REDAKSI MAGELANG EKSPRES ---",
            "",
            "Ringkasan Eksekutif & Catatan Redaksi:",
            "Berita berjudul \"" . $title . "\" ini ditulis dan dilaporkan oleh " . $author . " (" . $role . ") untuk pembaca setia Harian Pagi & E-Paper Magelang Ekspres.",
            "",
            "Susunan Dewan Redaksi Magelang Ekspres:",
            "1. Super Admin : Gatot Setia Budi",
            "2. Admin/Wartawan : Wiwid Arif",
            "3. Admin : Sutarjo",
            "4. Admin/Redaktur : Malik Salman",
            "5. Admin (Pengunggah Konten) : Rokhim & Rifki",
            "6. Redaktur : Nur Imron Rosadi & Joko Suroso",
            "7. Wartawan : Heni Agusningtyas, Setyo Wuwuh, Eko Sutopo, Agus Supriyadi, Denisa Putri, Septiana Syakira.",
            "",
            "Diterbitkan oleh PT Wahana Semesta Magelang Digital - Akurat, Terpercaya, dan Menginspirasi.",
            "Alamat Redaksi: Jl. Jenderal Sudirman, Magelang, Jawa Tengah."
        ];
    }

    $totalPages = count($pagesLines);
    $objects = [];
    // Object 1: Catalog, Object 2: Pages, Object 3: Font Regular, Object 4: Font Bold
    $nextObjId = 5;
    $pageObjIds = [];

    foreach ($pagesLines as $pageIdx => $lines) {
        $pageNum = $pageIdx + 1;
        $contentObjId = $nextObjId++;
        $pageObjId = $nextObjId++;
        $pageObjIds[] = $pageObjId;

        $stream = "q\n";
        // Top Masthead Navy Banner
        $stream .= "0.06 0.16 0.26 rg\n";
        $stream .= "40 765 515 45 re f\n";
        // Crimson Accent Line
        $stream .= "0.88 0.11 0.28 rg\n";
        $stream .= "40 760 515 4 re f\n";

        // Masthead Text
        $stream .= "BT\n/F2 16 Tf\n1 1 1 rg\n52 785 Td\n(" . pdfEscapeText("MAGELANG EKSPRES - AKURAT, TERPERCAYA, DAN MENGINSPIRASI") . ") Tj\nET\n";
        $stream .= "BT\n/F1 9 Tf\n0.85 0.9 0.95 rg\n52 771 Td\n(" . pdfEscapeText("Edisi Digital & Majalah Flip Resmi  |  Rubrik: " . strtoupper($category) . "  |  Halaman " . $pageNum . " dari " . $totalPages) . ") Tj\nET\n";

        $y = 730;
        if ($pageNum === 1) {
            // Title (wrapped to 55 chars at 15pt Bold)
            $titleLines = explode("\n", wordwrap($title, 54, "\n", true));
            $stream .= "0.06 0.16 0.26 rg\n";
            foreach ($titleLines as $tLine) {
                $stream .= "BT\n/F2 15 Tf\n45 {$y} Td\n(" . pdfEscapeText($tLine) . ") Tj\nET\n";
                $y -= 20;
            }
            $y -= 4;
            // Author & Date Metadata
            $meta = "Penulis / Wartawan: " . $author . " (" . $role . ")   |   Tanggal: " . $date;
            $stream .= "0.88 0.11 0.28 rg\n";
            $stream .= "BT\n/F2 10 Tf\n45 {$y} Td\n(" . pdfEscapeText($meta) . ") Tj\nET\n";
            $y -= 12;
            $stream .= "0.82 0.85 0.88 RG\n1 w\n45 {$y} m 550 {$y} l S\n";
            $y -= 20;
        }

        // Body Lines
        $stream .= "0.12 0.16 0.22 rg\n";
        foreach ($lines as $line) {
            if ($y < 65) break;
            if ($line === '') {
                $y -= 10;
                continue;
            }
            $isHeading = str_starts_with($line, '---') || str_ends_with($line, ':');
            $font = $isHeading ? '/F2 11 Tf' : '/F1 10.5 Tf';
            $stream .= "BT\n{$font}\n45 {$y} Td\n(" . pdfEscapeText($line) . ") Tj\nET\n";
            $y -= 15;
        }

        // Footer
        $stream .= "0.82 0.85 0.88 RG\n0.5 w\n45 48 m 550 48 l S\n";
        $stream .= "0.45 0.5 0.56 rg\n";
        $stream .= "BT\n/F1 8.5 Tf\n45 34 Td\n(" . pdfEscapeText("Dokumen Resmi Magelang Ekspres (PT Wahana Semesta Magelang Digital) - Halaman " . $pageNum . " / " . $totalPages) . ") Tj\nET\n";
        $stream .= "Q\n";

        $objects[$contentObjId] = "<< /Length " . strlen($stream) . " >>\nstream\n" . $stream . "endstream";
        $objects[$pageObjId] = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents {$contentObjId} 0 R >>";
    }

    $kidsStr = implode(' ', array_map(fn($id) => "{$id} 0 R", $pageObjIds));
    $objects[1] = "<< /Type /Catalog /Pages 2 0 R >>";
    $objects[2] = "<< /Type /Pages /Kids [ {$kidsStr} ] /Count {$totalPages} >>";
    $objects[3] = "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>";
    $objects[4] = "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>";

    ksort($objects);

    $pdf = "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n";
    $offsets = [];
    foreach ($objects as $id => $body) {
        $offsets[$id] = strlen($pdf);
        $pdf .= "{$id} 0 obj\n{$body}\nendobj\n";
    }

    $xrefOffset = strlen($pdf);
    $maxObj = max(array_keys($objects));
    $pdf .= "xref\n0 " . ($maxObj + 1) . "\n";
    $pdf .= "0000000000 65535 f \n";
    for ($i = 1; $i <= $maxObj; $i++) {
        $off = $offsets[$i] ?? 0;
        $pdf .= str_pad((string)$off, 10, '0', STR_PAD_LEFT) . " 00000 n \n";
    }
    $pdf .= "trailer\n<< /Size " . ($maxObj + 1) . " /Root 1 0 R >>\nstartxref\n{$xrefOffset}\n%%EOF";
    return $pdf;
}

/* ============================================================
 * ROUTING DISPATCHER
 * ============================================================ */

$method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
$path   = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
$path   = rtrim($path ?: '/', '/') ?: '/';

if (preg_match('#(/api.*)$#', $path, $m)) {
    $path = $m[1];
}

try {
    if (!in_array($method, ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'], true)) {
        header('Allow: GET, POST, PUT, DELETE, OPTIONS');
        respond(405, ['success' => false, 'message' => 'Metode request tidak didukung.']);
    }

    /* ------------------------------------------------------------
     * API ROOT & HEALTH CHECK
     * ------------------------------------------------------------ */
    if ($method === 'GET' && ($path === '/api' || $path === '/' || $path === '')) {
        respond(200, [
            'success' => true,
            'message' => 'API Magelang Ekspres aktif dan terhubung dengan lancar.',
            'version' => '3.0.0',
            'brand'   => 'Magelang Ekspres'
        ]);
    }

    if ($path === '/api/health') {
        respond(200, [
            'success'     => true,
            'message'     => 'Magelang Ekspres API berjalan super kilat.',
            'status'      => 'online',
            'timestamp'   => date('Y-m-d H:i:s'),
        ]);
    }

    /* ------------------------------------------------------------
     * PDF DOWNLOAD & MAGAZINE FLIP STREAM (/api/download-pdf)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && ($path === '/api/download-pdf' || preg_match('#^/api/publications/([0-9]+)/pdf$#', $path, $pubPdfMatch))) {
        $store = loadLocalStore();
        $type = strtolower(trim((string)($_GET['type'] ?? (isset($pubPdfMatch) ? 'epaper' : 'article'))));
        $id = isset($pubPdfMatch[1]) ? (int)$pubPdfMatch[1] : (int)($_GET['id'] ?? 1);
        $inline = !empty($_GET['inline']);

        $title = 'Edisi Digital Magelang Ekspres';
        $author = 'Gatot Setia Budi';
        $role = 'Super Admin';
        $date = date('d F Y');
        $category = 'E-Paper Utama';
        $content = '<p>Edisi Koran Digital Magelang Ekspres - Akurat, Terpercaya, dan Menginspirasi.</p>';
        $customPdfUrl = '';

        if ($type === 'epaper' || $type === 'publication') {
            foreach ($store['publications'] as $pub) {
                if ((int)$pub['id'] === $id) {
                    $title = $pub['title'];
                    $date = $pub['publication_date'] ?? date('Y-m-d');
                    $customPdfUrl = (string)($pub['pdf_url'] ?? '');
                    break;
                }
            }
            // Build rich newspaper digest from all articles for the E-Paper PDF
            $digestParts = [];
            foreach ($store['articles'] as $idx => $art) {
                $digestParts[] = "<p><strong>BERITA #" . ($idx + 1) . " [" . strtoupper($art['category_name'] ?? 'UTAMA') . "]: " . $art['title'] . "</strong></p>"
                    . "<p>Oleh: " . ($art['author_name'] ?? 'Redaksi') . " (" . ($art['author_role'] ?? 'Wartawan') . ")</p>"
                    . ($art['content'] ?? '<p>' . ($art['excerpt'] ?? '') . '</p>');
            }
            $content = implode("\n\n", $digestParts);
        } else {
            foreach ($store['articles'] as $art) {
                if ((int)$art['id'] === $id || ($art['slug'] ?? '') === (string)($_GET['slug'] ?? '')) {
                    $title = $art['title'];
                    $author = $art['author_name'] ?? 'Wiwid Arif';
                    $role = $art['author_role'] ?? 'Wartawan';
                    $date = substr((string)($art['published_at'] ?? date('Y-m-d')), 0, 10);
                    $category = $art['category_name'] ?? 'Berita Utama';
                    $content = $art['content'] ?? ('<p>' . ($art['excerpt'] ?? '') . '</p>');
                    $customPdfUrl = (string)($art['pdf_url'] ?? '');
                    break;
                }
            }
        }

        // Check if custom uploaded PDF file exists on disk
        if ($customPdfUrl !== '' && !str_contains($customPdfUrl, '/api/download-pdf')) {
            $cleanRel = preg_replace('#^(\.\./|/magelang_expres/backend/public/|/magelang_expres/)#', '', $customPdfUrl);
            $baseName = basename($customPdfUrl);
            $candidates = [
                __DIR__ . '/' . ltrim($cleanRel, '/'),
                dirname(__DIR__, 2) . '/' . ltrim($cleanRel, '/'),
                dirname(__DIR__, 2) . '/assets/uploads/epaper/' . $baseName,
                dirname(__DIR__, 2) . '/assets/uploads/pdf/' . $baseName,
                __DIR__ . '/uploads/epaper/' . $baseName,
                __DIR__ . '/uploads/pdf/' . $baseName,
                __DIR__ . '/uploads/articles/' . $baseName,
            ];
            foreach ($candidates as $localFile) {
                if (is_file($localFile) && strtolower(pathinfo($localFile, PATHINFO_EXTENSION)) === 'pdf') {
                    $safeName = (trim(preg_replace('/[^a-zA-Z0-9_-]+/', '-', strtolower($title)), '-') ?: 'magelang-ekspres') . '.pdf';
                    streamPdfFileWithRanges($localFile, $safeName, $inline);
                }
            }
        }

        // Generate valid multi-page PDF binary on the fly
        $pdfBytes = generateValidPdfBinary($title, $author, $role, $date, $category, $content);
        $safeName = trim(preg_replace('/[^a-zA-Z0-9_-]+/', '-', strtolower($title)), '-') ?: 'magelang-expres';
        header('Content-Type: application/pdf');
        header('Content-Disposition: ' . ($inline ? 'inline' : 'attachment') . '; filename="' . $safeName . '.pdf"');
        header('Content-Length: ' . strlen($pdfBytes));
        echo $pdfBytes;
        exit;
    }

    /* ------------------------------------------------------------
     * DYNAMIC QRIS GENERATION (WITH REAL-TIME SCAN TRACKING)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/qris/generate') {
        $store = loadLocalStore();
        $amount = trim((string)($_GET['amount'] ?? ($store['settings']['subscription_price'] ?? '25000')));
        $merchantName = strtoupper((string)($store['settings']['merchant_name'] ?? 'PT WAHANA SEMESTA MAGELANG DIGITAL'));
        $accountNo = '185-00-0396800-2';
        $bankName = 'Mandiri Magelang';

        if (!empty($_GET['track'])) {
            $store['analytics']['qris_scans'] = (int)($store['analytics']['qris_scans'] ?? 0) + 1;
            saveLocalStore($store);
        }

        $qrisString = buildQrisPayload($merchantName, $accountNo, $amount);
        $qrImageUrl = 'https://api.qrserver.com/v1/create-qr-code/?size=300x300&margin=10&data=' . rawurlencode($qrisString);

        respond(200, [
            'success' => true,
            'data'    => [
                'merchant_name' => $store['settings']['merchant_name'] ?? 'PT Wahana Semesta Magelang Digital',
                'bank_name'     => $bankName,
                'account_no'    => $accountNo,
                'amount'        => (int) $amount,
                'amount_formatted' => 'Rp ' . number_format((float)$amount, 0, ',', '.'),
                'qris_string'   => $qrisString,
                'qr_image_url'  => $qrImageUrl,
                'qris_scans'    => (int)($store['analytics']['qris_scans'] ?? 0),
                'timestamp'     => date('Y-m-d H:i:s'),
            ],
        ]);
    }

    /* ------------------------------------------------------------
     * REAL-TIME READER & VISITOR TRACKING (/api/analytics/track)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && $path === '/api/analytics/track') {
        $input = getJsonInput();
        $deviceId = getClientDeviceId($input);
        $eventType = trim((string)($input['event'] ?? 'page_view'));
        $articleId = (int)($input['article_id'] ?? 0);
        $articleTitle = trim((string)($input['article_title'] ?? ''));
        $readerEmail = strtolower(trim((string)($input['email'] ?? '')));
        $readerName = trim((string)($input['name'] ?? 'Pembaca Web/Mobile'));

        $store = loadLocalStore();
        $store['analytics']['total_views'] = (int)($store['analytics']['total_views'] ?? 0) + 1;

        $visitors = is_array($store['analytics']['unique_visitors'] ?? null) ? $store['analytics']['unique_visitors'] : [];
        $visitors[$deviceId] = [
            'device_id' => $deviceId,
            'name' => $readerName,
            'email' => $readerEmail,
            'last_event' => $eventType,
            'article_title' => $articleTitle,
            'last_seen' => date('Y-m-d H:i:s'),
            'last_seen_ts' => time()
        ];
        // Keep max 200 unique visitor records
        if (count($visitors) > 200) {
            $visitors = array_slice($visitors, -200, null, true);
        }
        $store['analytics']['unique_visitors'] = $visitors;

        if ($articleTitle !== '' || $eventType === 'read_article') {
            $recentReads = is_array($store['analytics']['recent_reads'] ?? null) ? $store['analytics']['recent_reads'] : [];
            array_unshift($recentReads, [
                'device_id' => $deviceId,
                'reader_name' => $readerName,
                'reader_email' => $readerEmail,
                'article_id' => $articleId,
                'article_title' => $articleTitle ?: 'Portal Berita Utama',
                'read_at' => date('Y-m-d H:i:s')
            ]);
            $store['analytics']['recent_reads'] = array_slice($recentReads, 0, 50);
        }

        saveLocalStore($store);
        respond(200, [
            'success' => true,
            'data' => [
                'total_views' => $store['analytics']['total_views'],
                'unique_readers' => count($store['analytics']['unique_visitors'])
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * ADMIN: LOGIN (FOR THE 14 OFFICIAL STAFF + MAX 3 DEVICES CHECK)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && ($path === '/api/admin/login' || $path === '/api/auth/admin-login')) {
        $input    = getJsonInput();
        $username = strtolower(trim((string)($input['username'] ?? $input['email'] ?? '')));
        $password = (string)($input['password'] ?? '');
        $deviceId = getClientDeviceId($input);

        if ($username === '' || $password === '') {
            respond(422, ['success' => false, 'message' => 'Username dan kata sandi wajib diisi.']);
        }

        $store = loadLocalStore();
        $matchedIndex = null;
        foreach ($store['staff'] as $idx => $rep) {
            $uName = strtolower($rep['username'] ?? '');
            $uSlug = strtolower($rep['slug'] ?? '');
            $uMail = strtolower($rep['email'] ?? '');
            $uFull = strtolower($rep['full_name'] ?? '');
            if (
                $username === $uName ||
                $username === $uMail ||
                $username === $uSlug ||
                $username === $uFull ||
                ($username === 'admin' && (int)$rep['id'] === 1)
            ) {
                $matchedIndex = $idx;
                break;
            }
        }

        if ($matchedIndex === null) {
            respond(401, ['success' => false, 'message' => 'Akun staf tidak ditemukan. Gunakan username staf resmi (contoh: gatot, wiwid, sutarjo, malik, rokhim, rifki, nurimron, joko, heni, setyo, eko, agus, denisa, septiana).']);
        }

        $staff = $store['staff'][$matchedIndex];
        if (!($staff['is_active'] ?? true)) {
            respond(403, ['success' => false, 'message' => 'Akun staf telah dinonaktifkan.']);
        }

        $pwMatches = !empty($staff['password_hash']) && password_verify($password, $staff['password_hash']);
        if (!$pwMatches) {
            respond(401, ['success' => false, 'message' => 'Kata sandi salah.']);
        }

        // Admin / Staf Redaksi is NOT restricted by the 3-device limit (only Pembaca/Pelanggan are restricted)
        // Honestly mark ONLY this logged-in staff member as online
        $store['staff'][$matchedIndex]['is_online'] = true;
        $store['staff'][$matchedIndex]['last_seen'] = time();
        saveLocalStore($store);
        $staff = $store['staff'][$matchedIndex];

        $token = SupabaseAuth::issueAppToken([
            'id' => $staff['id'],
            'username' => $staff['username'],
            'email' => $staff['email'],
            'full_name' => $staff['full_name'],
            'role' => $staff['role'],
            'position' => $staff['position'],
            'device_id' => $deviceId,
            'type' => 'admin'
        ]);

        respond(200, [
            'success' => true,
            'message' => "Login berhasil. Selamat bertugas, {$staff['full_name']} ({$staff['position']})!",
            'data' => [
                'token' => $token,
                'access_token' => $token,
                'user' => [
                    'id' => $staff['id'],
                    'full_name' => $staff['full_name'],
                    'username' => $staff['username'],
                    'email' => $staff['email'],
                    'role' => $staff['role'],
                    'position' => $staff['position'],
                    'photo_url' => $staff['photo_url'] ?? '',
                    'skills' => $staff['skills'] ?? []
                ]
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * ADMIN & READER LOGOUT (SETS ONLINE OFF & FREES DEVICE SLOT)
     * ------------------------------------------------------------ */
    if (($method === 'POST' || $method === 'GET') && ($path === '/api/admin/logout' || $path === '/api/auth/logout')) {
        $input = getJsonInput();
        $user = getAuthenticatedUser();
        $deviceId = getClientDeviceId($input);
        $username = strtolower(trim((string)($input['username'] ?? $_GET['username'] ?? ($user['username'] ?? ''))));
        $email = strtolower(trim((string)($input['email'] ?? $_GET['email'] ?? ($user['email'] ?? ''))));
        $userId = (int)($input['id'] ?? $_GET['id'] ?? ($user['id'] ?? 0));

        $store = loadLocalStore();
        foreach ($store['staff'] as &$st) {
            if (($userId > 0 && (int)$st['id'] === $userId) || ($username !== '' && strtolower($st['username']) === $username)) {
                $st['is_online'] = false;
                $st['last_seen'] = 0;
                removeDeviceOnLogout($st, $deviceId);
            }
        }
        unset($st);

        if ($email !== '') {
            foreach ($store['readers'] as &$rd) {
                if (strtolower($rd['email']) === $email) {
                    removeDeviceOnLogout($rd, $deviceId);
                }
            }
            unset($rd);
        }
        saveLocalStore($store);

        respond(200, ['success' => true, 'message' => 'Berhasil keluar dan slot perangkat telah dilepaskan.']);
    }

    /* ------------------------------------------------------------
     * ADMIN: CURRENT USER PROFILE (/api/admin/me)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/admin/me') {
        $user = SupabaseAuth::requireRole(['super_admin', 'admin', 'editor', 'reporter']);
        $store = loadLocalStore();
        $currentProfile = $user['profile'] ?? [];

        foreach ($store['staff'] as &$st) {
            if ((int)$st['id'] === (int)$user['id'] || strtolower($st['username']) === strtolower($user['username'] ?? '')) {
                $st['is_online'] = true;
                $st['last_seen'] = time();
                $currentProfile = $st;
                break;
            }
        }
        unset($st);
        saveLocalStore($store);

        respond(200, [
            'success' => true,
            'data'    => [
                'id'       => $currentProfile['id'] ?? $user['id'],
                'email'    => $currentProfile['email'] ?? ($user['email'] ?? null),
                'role'     => $currentProfile['role'] ?? ($user['role'] ?? 'admin'),
                'profile'  => $currentProfile,
            ],
        ]);
    }

    /* ------------------------------------------------------------
     * ADMIN: HEARTBEAT (REAL-TIME PRESENCE IN DASHBOARD ONLY)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && $path === '/api/admin/heartbeat') {
        $user = getAuthenticatedUser();
        $input = getJsonInput();
        $username = strtolower(trim((string)($user['username'] ?? $input['username'] ?? '')));
        $userId = (int)($user['id'] ?? $input['id'] ?? 0);

        if ($username !== '' || $userId > 0) {
            $store = loadLocalStore();
            foreach ($store['staff'] as &$st) {
                if (($userId > 0 && (int)$st['id'] === $userId) || ($username !== '' && strtolower($st['username']) === $username)) {
                    $st['is_online'] = true;
                    $st['last_seen'] = time();
                }
            }
            unset($st);
            saveLocalStore($store);
        }
        respond(200, ['success' => true, 'message' => 'Heartbeat updated.']);
    }

    /* ------------------------------------------------------------
     * ADMIN: CHANGE ACCOUNT CREDENTIALS & PASSWORD
     * ------------------------------------------------------------ */
    if (($method === 'PUT' || $method === 'POST') && ($path === '/api/admin/profile' || $path === '/api/admin/change-password')) {
        $user = SupabaseAuth::requireUser();
        $input = getJsonInput();

        $newUsername = !empty($input['username']) ? strtolower(trim((string)$input['username'])) : null;
        $newEmail = !empty($input['email']) ? strtolower(trim((string)$input['email'])) : null;
        $newPassword = !empty($input['password']) ? (string)$input['password'] : null;
        $fullName = !empty($input['full_name']) ? trim((string)$input['full_name']) : null;

        $store = loadLocalStore();
        $userId = (int)($user['id'] ?? 1);
        $updatedUser = null;

        foreach ($store['staff'] as &$st) {
            if ((int)$st['id'] === $userId) {
                if ($fullName) $st['full_name'] = $fullName;
                if ($newUsername) $st['username'] = $newUsername;
                if ($newEmail) $st['email'] = $newEmail;
                if ($newPassword) $st['password_hash'] = password_hash($newPassword, PASSWORD_BCRYPT);
                $updatedUser = $st;
                break;
            }
        }
        unset($st);
        saveLocalStore($store);

        respond(200, [
            'success' => true,
            'message' => 'Profil dan kredensial login berhasil diperbarui.',
            'data' => $updatedUser
        ]);
    }

    /* ------------------------------------------------------------
     * FILE UPLOAD (IMAGES, PDF BERITA, E-PAPER, LOGO)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && ($path === '/api/upload' || $path === '/api/admin/upload')) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor', 'reporter']);
        if (!isset($_FILES['file']) || $_FILES['file']['error'] !== UPLOAD_ERR_OK) {
            respond(400, ['success' => false, 'message' => 'Tidak ada file yang diunggah atau terjadi kesalahan upload.']);
        }

        $folder = preg_replace('/[^a-zA-Z0-9_-]/', '', (string)($_POST['folder'] ?? 'articles'));
        if (!in_array($folder, ['articles', 'staff', 'epaper', 'logo', 'qris', 'pdf'], true)) {
            $folder = 'articles';
        }

        $uploadDir = __DIR__ . '/uploads/' . $folder;
        if (!is_dir($uploadDir)) {
            @mkdir($uploadDir, 0777, true);
        }

        $assetsUploadDir = dirname(__DIR__, 2) . '/assets/uploads/' . $folder;
        if (!is_dir($assetsUploadDir)) {
            @mkdir($assetsUploadDir, 0777, true);
        }

        $fileInfo = pathinfo($_FILES['file']['name']);
        $ext = strtolower($fileInfo['extension'] ?? 'jpg');
        $allowed = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'pdf', 'svg', 'ico'];

        if (!in_array($ext, $allowed, true)) {
            respond(422, ['success' => false, 'message' => 'Format file tidak didukung. Gunakan JPG, PNG, WEBP, atau PDF.']);
        }

        $fileName = time() . '_' . bin2hex(random_bytes(4)) . '.' . $ext;
        $targetPath = $uploadDir . '/' . $fileName;

        if (move_uploaded_file($_FILES['file']['tmp_name'], $targetPath)) {
            $compressionMeta = null;
            if ($ext === 'pdf') {
                $rawPdf = @file_get_contents($targetPath);
                if (is_string($rawPdf) && $rawPdf !== '') {
                    $opt = optimizePdfLossless($rawPdf);
                    if ($opt['compressed_bytes'] < $opt['original_bytes']) {
                        @file_put_contents($targetPath, $opt['bytes']);
                    }
                    $compressionMeta = [
                        'original_bytes' => $opt['original_bytes'],
                        'compressed_bytes' => $opt['compressed_bytes'],
                        'saved_percent' => $opt['saved_percent'],
                        'mode' => 'lossless_smart_flate',
                    ];
                }
            }
            @copy($targetPath, $assetsUploadDir . '/' . $fileName);
            $relativeUrl = '../assets/uploads/' . $folder . '/' . $fileName;

            if ($folder === 'logo') {
                $store = loadLocalStore();
                $store['settings']['site_logo'] = $relativeUrl;
                saveLocalStore($store);
            }

            respond(200, [
                'success' => true,
                'message' => $compressionMeta
                    ? "File PDF diunggah & dikompresi lossless ({$compressionMeta['saved_percent']}% lebih hemat tanpa turunkan resolusi)."
                    : 'File berhasil diunggah dan disimpan.',
                'url' => $relativeUrl,
                'public_url' => '/uploads/' . $folder . '/' . $fileName,
                'file_name' => $fileName,
                'compression' => $compressionMeta,
            ]);
        } else {
            respond(500, ['success' => false, 'message' => 'Gagal menyimpan file ke direktori unggahan.']);
        }
    }

    /* ------------------------------------------------------------
     * ADMIN: LIST & MANAGE STAFF USERS (14 OFFICIAL STAFF)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/admin/users') {
        $store = loadLocalStore();
        $now = time();
        $staffList = array_map(function (array $r) use ($now) {
            $lastSeen = (int)($r['last_seen'] ?? 0);
            $isOnline = !empty($r['is_online']) && $lastSeen > 0 && (($now - $lastSeen) <= 60);
            $devices = is_array($r['active_devices'] ?? null) ? $r['active_devices'] : [];
            return [
                'id'        => (int)$r['id'],
                'full_name' => $r['full_name'],
                'slug'      => $r['slug'] ?? strtolower(preg_replace('/[^a-zA-Z0-9]+/', '-', $r['full_name'])),
                'username'  => $r['username'],
                'email'     => $r['email'],
                'role'      => $r['role'],
                'position'  => $r['position'],
                'photo_url' => $r['photo_url'] ?? '',
                'skills'    => is_array($r['skills'] ?? null) ? $r['skills'] : [],
                'is_active' => $r['is_active'] ?? true,
                'is_online' => $isOnline,
                'last_seen' => $lastSeen > 0 ? date('Y-m-d H:i:s', $lastSeen) : null,
                'active_devices_count' => count($devices),
                'max_devices' => 3
            ];
        }, $store['staff']);

        respond(200, ['success' => true, 'data' => array_values($staffList)]);
    }

    if ($method === 'POST' && preg_match('#^/api/admin/staff/([0-9]+)/reset-devices$#', $path, $rstDevMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $staffId = (int)$rstDevMatch[1];
        $store = loadLocalStore();
        foreach ($store['staff'] as &$st) {
            if ((int)$st['id'] === $staffId) {
                $st['active_devices'] = [];
                saveLocalStore($store);
                respond(200, ['success' => true, 'message' => "Batas 3 perangkat untuk {$st['full_name']} berhasil direset (0/3)."]);
            }
        }
        unset($st);
        respond(404, ['success' => false, 'message' => 'Staf tidak ditemukan.']);
    }

    if ($method === 'POST' && $path === '/api/admin/staff') {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $input = getJsonInput();
        $fullName = trim((string)($input['full_name'] ?? ''));
        $username = strtolower(trim((string)($input['username'] ?? '')));
        $role = trim((string)($input['role'] ?? 'reporter'));
        $position = trim((string)($input['position'] ?? 'Wartawan'));
        $photoUrl = trim((string)($input['photo_url'] ?? ''));
        $password = trim((string)($input['password'] ?? 'Admin123!'));
        $skillsRaw = $input['skills'] ?? ['Jurnalistik', 'Liputan Daerah'];
        $skills = is_array($skillsRaw)
            ? array_values(array_filter(array_map('trim', $skillsRaw)))
            : array_values(array_filter(array_map('trim', explode(',', (string)$skillsRaw))));

        if ($fullName === '' || $username === '') {
            respond(422, ['success' => false, 'message' => 'Nama lengkap dan username wajib diisi.']);
        }

        $store = loadLocalStore();
        $slug = strtolower(trim(preg_replace('/[^A-Za-z0-9-]+/', '-', $fullName), '-'));
        $email = str_contains($username, '@') ? $username : ($username . '@magelangexpres.id');

        $existingIdx = null;
        $maxId = 0;
        foreach ($store['staff'] as $idx => $st) {
            if ((int)$st['id'] > $maxId) $maxId = (int)$st['id'];
            if (strtolower($st['username']) === $username) {
                $existingIdx = $idx;
            }
        }

        if ($existingIdx !== null) {
            $store['staff'][$existingIdx]['full_name'] = $fullName;
            $store['staff'][$existingIdx]['slug'] = $slug;
            $store['staff'][$existingIdx]['role'] = $role;
            $store['staff'][$existingIdx]['position'] = $position;
            if ($photoUrl !== '') $store['staff'][$existingIdx]['photo_url'] = $photoUrl;
            if (!empty($skills)) $store['staff'][$existingIdx]['skills'] = $skills;
            if ($password !== '') $store['staff'][$existingIdx]['password_hash'] = password_hash($password, PASSWORD_BCRYPT);
            $savedStaff = $store['staff'][$existingIdx];
        } else {
            $newStaff = [
                'id' => $maxId + 1,
                'full_name' => $fullName,
                'slug' => $slug,
                'username' => $username,
                'email' => $email,
                'position' => $position,
                'role' => $role,
                'skills' => !empty($skills) ? $skills : ['Liputan Berita'],
                'photo_url' => $photoUrl,
                'is_active' => true,
                'is_online' => false,
                'last_seen' => 0,
                'active_devices' => [],
                'password_hash' => password_hash($password, PASSWORD_BCRYPT)
            ];
            $store['staff'][] = $newStaff;
            $savedStaff = $newStaff;
        }

        saveLocalStore($store);
        respond(201, ['success' => true, 'message' => "Data staf {$fullName} berhasil disimpan dan disinkronkan ke Frontend.", 'data' => $savedStaff]);
    }

    if ($method === 'PUT' && preg_match('#^/api/admin/staff/([0-9]+)$#', $path, $stfMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor', 'reporter']);
        $staffId = (int)$stfMatch[1];
        $input = getJsonInput();

        $store = loadLocalStore();
        $updated = null;

        foreach ($store['staff'] as &$st) {
            if ((int)$st['id'] === $staffId) {
                $oldName = $st['full_name'];
                if (!empty($input['full_name'])) {
                    $st['full_name'] = trim((string)$input['full_name']);
                    $st['slug'] = strtolower(trim(preg_replace('/[^A-Za-z0-9-]+/', '-', $st['full_name']), '-'));
                }
                if (!empty($input['username'])) {
                    $st['username'] = strtolower(trim((string)$input['username']));
                }
                if (!empty($input['position'])) {
                    $st['position'] = trim((string)$input['position']);
                }
                if (!empty($input['role'])) {
                    $st['role'] = trim((string)$input['role']);
                }
                if (array_key_exists('photo_url', $input)) {
                    $st['photo_url'] = trim((string)$input['photo_url']);
                }
                if (isset($input['skills'])) {
                    $skillsRaw = $input['skills'];
                    $parsedSkills = is_array($skillsRaw)
                        ? array_values(array_filter(array_map('trim', $skillsRaw)))
                        : array_values(array_filter(array_map('trim', explode(',', (string)$skillsRaw))));
                    if (!empty($parsedSkills)) {
                        $st['skills'] = $parsedSkills;
                    }
                }
                if (!empty($input['password'])) {
                    $st['password_hash'] = password_hash((string)$input['password'], PASSWORD_BCRYPT);
                }
                $updated = $st;

                foreach ($store['articles'] as &$art) {
                    if (strtolower($art['author_name'] ?? '') === strtolower($oldName) || strtolower($art['author_name'] ?? '') === strtolower($st['full_name'])) {
                        $art['author_name'] = $st['full_name'];
                        $art['author_role'] = $st['position'];
                    }
                }
                unset($art);
                break;
            }
        }
        unset($st);

        if (!$updated) {
            respond(404, ['success' => false, 'message' => 'Staf tidak ditemukan.']);
        }

        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => "Profil, foto, dan keahlian (skill) {$updated['full_name']} berhasil diperbarui dan tampil di Frontend!", 'data' => $updated]);
    }

    if ($method === 'DELETE' && preg_match('#^/api/admin/staff/([0-9]+)$#', $path, $stfDelMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $staffId = (int)$stfDelMatch[1];
        $store = loadLocalStore();
        $deletedItem = null;
        $remaining = [];
        foreach ($store['staff'] as $s) {
            if ((int)$s['id'] === $staffId) {
                $deletedItem = $s;
            } else {
                $remaining[] = $s;
            }
        }
        if (!$deletedItem) {
            respond(404, ['success' => false, 'message' => 'Staf tidak ditemukan.']);
        }
        $store['staff'] = $remaining;
        $trashEntry = moveToTrash($store, 'staff', 'Tim & Wartawan', $deletedItem, 'full_name');
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => "Staf {$deletedItem['full_name']} dipindahkan ke Sampah Daur Ulang (tersimpan 30 hari).", 'trash' => $trashEntry]);
    }

    /* ------------------------------------------------------------
     * REPORTERS LIST FOR FRONTEND (NO ONLINE/GREEN DOT EXPOSED)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/reporters') {
        $store = loadLocalStore();
        $reporters = array_map(function (array $r) {
            return [
                'id'        => (int)$r['id'],
                'full_name' => $r['full_name'],
                'slug'      => $r['slug'] ?? strtolower(preg_replace('/[^a-zA-Z0-9]+/', '-', $r['full_name'])),
                'position'  => $r['position'],
                'role'      => $r['role'],
                'bio'       => ($r['position'] ?? 'Jurnalis') . ' resmi Harian Pagi & E-Paper Magelang Ekspres.',
                'photo_url' => $r['photo_url'] ?? '',
                'skills'    => is_array($r['skills'] ?? null) ? $r['skills'] : [],
                'email'     => $r['email'] ?? ''
            ];
        }, $store['staff']);

        respond(200, ['success' => true, 'data' => array_values($reporters)]);
    }

    /* ------------------------------------------------------------
     * PORTAL SETTINGS (FULL FRONTEND CONTROL FROM DASHBOARD)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/settings') {
        $store = loadLocalStore();
        respond(200, ['success' => true, 'data' => $store['settings']]);
    }

    if (($method === 'PUT' || $method === 'POST') && ($path === '/api/settings' || $path === '/api/admin/settings')) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $input = getJsonInput();
        $store = loadLocalStore();

        foreach ($input as $k => $v) {
            if (is_scalar($v) || $v === null) {
                $store['settings'][(string)$k] = (string)$v;
            }
        }
        saveLocalStore($store);

        respond(200, [
            'success' => true,
            'message' => 'Seluruh pengaturan isi Frontend & TV berhasil disimpan permanen di server!',
            'data' => $store['settings']
        ]);
    }

    /* ------------------------------------------------------------
     * READER AUTH: REGISTER (STRICT GMAIL/EMAIL + MAX 3 DEVICES)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && $path === '/api/auth/register') {
        $input    = getJsonInput();
        $fullName = trim((string)($input['full_name'] ?? ''));
        $email    = strtolower(trim((string)($input['email'] ?? '')));
        $password = (string)($input['password'] ?? '');
        $deviceId = getClientDeviceId($input);

        if ($fullName === '') {
            respond(422, ['success' => false, 'message' => 'Nama lengkap wajib diisi.']);
        }
        if (!isValidEmailAddress($email)) {
            respond(422, ['success' => false, 'message' => 'Format alamat Email/Gmail tidak valid. Gunakan format email resmi yang benar (contoh: nama@gmail.com).']);
        }
        if (strlen($password) < 4 || strlen($password) > 32) {
            respond(422, ['success' => false, 'message' => 'Kata sandi minimal 4 karakter.']);
        }

        $store = loadLocalStore();
        foreach ($store['readers'] as $existing) {
            if (strtolower($existing['email']) === $email) {
                respond(409, ['success' => false, 'message' => "Alamat email {$email} sudah terdaftar. Silakan masuk menggunakan menu Login atau gunakan fitur Lupa Kata Sandi."]);
            }
        }

        $maxId = 0;
        foreach ($store['readers'] as $r) {
            if ((int)$r['id'] > $maxId) $maxId = (int)$r['id'];
        }
        $newReader = [
            'id' => $maxId + 1,
            'full_name' => $fullName,
            'email' => $email,
            'password_hash' => password_hash($password, PASSWORD_BCRYPT),
            'is_subscribed' => false,
            'subscription_status' => 'none',
            'subscription_started_at' => null,
            'subscription_expires_at' => null,
            'total_months_subscribed' => 0,
            'active_devices' => [],
            'favorites' => [],
            'created_at' => date('Y-m-d H:i:s'),
            'updated_at' => date('Y-m-d H:i:s')
        ];
        enforceMaxThreeDevices($newReader, $deviceId);
        $store['readers'][] = $newReader;
        saveLocalStore($store);

        $token = SupabaseAuth::issueAppToken([
            'id' => $newReader['id'],
            'full_name' => $fullName,
            'email' => $email,
            'role' => 'reader',
            'is_subscribed' => false,
            'device_id' => $deviceId,
            'type' => 'reader'
        ]);

        respond(201, [
            'success' => true,
            'message' => "Pendaftaran akun Pembaca/Pelanggan {$email} berhasil (Perangkat 1/3)! Data Anda langsung tercatat di Dashboard.",
            'data' => [
                'access_token' => $token,
                'token' => $token,
                'device_count' => 1,
                'max_devices' => 3,
                'favorites' => [],
                'user' => [
                    'id' => $newReader['id'],
                    'full_name' => $fullName,
                    'email' => $email,
                    'is_subscribed' => false,
                    'subscription_status' => 'none',
                    'device_count' => 1,
                    'max_devices' => 3,
                    'favorites' => [],
                    'role' => 'reader'
                ]
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * READER AUTH: LOGIN (HONEST REGISTERED CHECK + MAX 3 DEVICES FOR READERS/SUBSCRIBERS)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && $path === '/api/auth/login') {
        $input    = getJsonInput();
        $email    = strtolower(trim((string)($input['email'] ?? $input['username'] ?? '')));
        $password = (string)($input['password'] ?? '');
        $deviceId = getClientDeviceId($input);

        if ($email === '' || $password === '') {
            respond(422, ['success' => false, 'message' => 'Alamat Email/Gmail atau Username dan kata sandi wajib diisi.']);
        }

        $store = loadLocalStore();

        // Check if input is a valid email or a registered staff username
        $isEmail = isValidEmailAddress($email);
        if (!$isEmail) {
            $isStaffUser = false;
            foreach ($store['staff'] as $s) {
                if (strtolower($s['username'] ?? '') === $email) {
                    $isStaffUser = true;
                    break;
                }
            }
            if (!$isStaffUser) {
                respond(422, ['success' => false, 'message' => 'Format alamat Email/Gmail atau username tidak terdaftar. Gunakan email asli atau akun staf.']);
            }
        }

        // 1. Check registered readers/subscribers (Strict Max 3 Devices per Reader/Subscriber Account!)
        foreach ($store['readers'] as $idx => $reader) {
            if (strtolower($reader['email']) === $email) {
                if (!password_verify($password, $reader['password_hash'] ?? '')) {
                    respond(401, ['success' => false, 'message' => 'Kata sandi yang Anda masukkan salah. Gunakan fitur Lupa Kata Sandi jika lupa.']);
                }

                // Enforce Max 3 Devices per Reader/Subscriber Account
                $devCheck = enforceMaxThreeDevices($store['readers'][$idx], $deviceId);
                if (!$devCheck['allowed']) {
                    respond(403, [
                        'success' => false,
                        'max_devices_reached' => true,
                        'device_limit_exceeded' => true,
                        'message' => 'Batas perangkat Pelanggan tercapai! 1 Akun Pembaca/Pelanggan hanya dapat digunakan maksimal di 3 perangkat (HP/Laptop). Silakan keluar (logout) dari salah satu perangkat Anda terlebih dahulu.'
                    ]);
                }
                $favIds = $store['saved_articles'][$email] ?? ($store['readers'][$idx]['favorites'] ?? []);
                $favIds = array_values(array_unique(array_map('intval', is_array($favIds) ? $favIds : [])));
                $store['readers'][$idx]['favorites'] = $favIds;
                $store['saved_articles'][$email] = $favIds;
                saveLocalStore($store);
                $reader = $store['readers'][$idx];

                $isSubscribed = (bool)($reader['is_subscribed'] ?? false);
                $token = SupabaseAuth::issueAppToken([
                    'id' => $reader['id'],
                    'full_name' => $reader['full_name'],
                    'email' => $reader['email'],
                    'role' => 'reader',
                    'is_subscribed' => $isSubscribed,
                    'device_id' => $deviceId,
                    'type' => 'reader'
                ]);

                respond(200, [
                    'success' => true,
                    'message' => "Selamat datang kembali, {$reader['full_name']}! (Perangkat Pelanggan aktif: {$devCheck['count']}/3)",
                    'data' => [
                        'access_token' => $token,
                        'token' => $token,
                        'device_count' => $devCheck['count'],
                        'max_devices' => 3,
                        'favorites' => $favIds,
                        'user' => [
                            'id' => $reader['id'],
                            'full_name' => $reader['full_name'],
                            'email' => $reader['email'],
                            'is_subscribed' => $isSubscribed,
                            'subscription_status' => $reader['subscription_status'] ?? ($isSubscribed ? 'active' : 'none'),
                            'subscription_expires_at' => $reader['subscription_expires_at'] ?? null,
                            'device_count' => $devCheck['count'],
                            'max_devices' => 3,
                            'favorites' => $favIds,
                            'role' => 'reader'
                        ]
                    ]
                ]);
            }
        }

        // 2. Check registered staff emails or usernames (No 3-device limit on Admin/Staff)
        foreach ($store['staff'] as $idx => $staff) {
            $isStaffMatch = (strtolower($staff['email'] ?? '') === $email) || (strtolower($staff['username'] ?? '') === $email);
            if ($isStaffMatch) {
                $pwOk = !empty($staff['password_hash']) && password_verify($password, $staff['password_hash']);
                if (!$pwOk) {
                    respond(401, ['success' => false, 'message' => 'Kata sandi akun staf salah.']);
                }
                $favIds = $store['saved_articles'][$email] ?? [];
                $favIds = array_values(array_unique(array_map('intval', is_array($favIds) ? $favIds : [])));
                $token = SupabaseAuth::issueAppToken([
                    'id' => $staff['id'],
                    'username' => $staff['username'],
                    'full_name' => $staff['full_name'],
                    'email' => $staff['email'],
                    'role' => $staff['role'],
                    'position' => $staff['position'],
                    'is_subscribed' => true,
                    'device_id' => $deviceId,
                    'type' => 'admin'
                ]);
                respond(200, [
                    'success' => true,
                    'message' => "Login berhasil sebagai {$staff['full_name']} ({$staff['position']}).",
                    'data' => [
                        'access_token' => $token,
                        'token' => $token,
                        'favorites' => $favIds,
                        'user' => [
                            'id' => $staff['id'],
                            'full_name' => $staff['full_name'],
                            'email' => $staff['email'],
                            'is_subscribed' => true,
                            'favorites' => $favIds,
                            'role' => $staff['role'],
                            'position' => $staff['position']
                        ]
                    ]
                ]);
            }
        }

        respond(404, [
            'success' => false,
            'message' => "Mohon maaf, email '{$email}' belum terdaftar. Silakan mendaftar akun terlebih dahulu melalui 'Daftar Baru' atau masuk menggunakan Google."
        ]);
    }

    /* ------------------------------------------------------------
     * READER AUTH: GOOGLE SIGN-IN SYNC (FIREBASE AUTH COMPATIBLE)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && $path === '/api/auth/google') {
        $input    = getJsonInput();
        $email    = strtolower(trim((string)($input['email'] ?? '')));
        $fullName = trim((string)($input['full_name'] ?? $input['name'] ?? $input['displayName'] ?? ''));
        $photoUrl = trim((string)($input['photo_url'] ?? $input['photoURL'] ?? ''));
        $uid      = trim((string)($input['uid'] ?? ''));
        $deviceId = getClientDeviceId($input);

        if ($email === '') {
            respond(422, ['success' => false, 'message' => 'Alamat email Google wajib disertakan.']);
        }
        if ($fullName === '') {
            $parts = explode('@', $email);
            $fullName = ucwords(str_replace(['.', '_', '-'], ' ', $parts[0]));
        }

        $store = loadLocalStore();
        $matchedIdx = null;
        foreach ($store['readers'] as $idx => $r) {
            if (strtolower($r['email']) === $email) {
                $matchedIdx = $idx;
                break;
            }
        }

        if ($matchedIdx === null) {
            // Pengguna baru pertama kali login Google -> buat data profil dasar di database
            $maxId = 0;
            foreach ($store['readers'] as $r) {
                if ((int)$r['id'] > $maxId) $maxId = (int)$r['id'];
            }
            $newReader = [
                'id' => $maxId + 1,
                'full_name' => $fullName,
                'email' => $email,
                'photo_url' => $photoUrl,
                'firebase_uid' => $uid,
                'auth_provider' => 'google',
                'password_hash' => '',
                'is_subscribed' => false,
                'subscription_status' => 'none',
                'subscription_started_at' => null,
                'subscription_expires_at' => null,
                'total_months_subscribed' => 0,
                'active_devices' => [],
                'favorites' => [],
                'created_at' => date('Y-m-d H:i:s'),
                'updated_at' => date('Y-m-d H:i:s')
            ];
            enforceMaxThreeDevices($newReader, $deviceId);
            $store['readers'][] = $newReader;
            saveLocalStore($store);
            $reader = $newReader;
        } else {
            // Pengguna lama -> update profil & sinkronisasi perangkat
            $reader = &$store['readers'][$matchedIdx];
            $reader['full_name'] = $fullName ?: $reader['full_name'];
            if ($photoUrl) $reader['photo_url'] = $photoUrl;
            if ($uid) $reader['firebase_uid'] = $uid;
            $reader['auth_provider'] = 'google';
            $reader['updated_at'] = date('Y-m-d H:i:s');
            enforceMaxThreeDevices($reader, $deviceId);
            saveLocalStore($store);
        }

        $favIds = $store['saved_articles'][$email] ?? ($reader['favorites'] ?? []);
        $favIds = array_values(array_unique(array_map('intval', is_array($favIds) ? $favIds : [])));

        $token = SupabaseAuth::issueAppToken([
            'id' => $reader['id'],
            'full_name' => $reader['full_name'],
            'email' => $reader['email'],
            'role' => 'reader',
            'is_subscribed' => (bool)($reader['is_subscribed'] ?? false),
            'auth_provider' => 'google',
            'type' => 'reader'
        ]);

        respond(200, [
            'success' => true,
            'message' => "Autentikasi Google berhasil untuk {$email}!",
            'data' => [
                'token' => $token,
                'access_token' => $token,
                'favorites' => $favIds,
                'user' => [
                    'id' => $reader['id'],
                    'full_name' => $reader['full_name'],
                    'email' => $reader['email'],
                    'photo_url' => $reader['photo_url'] ?? $photoUrl,
                    'is_subscribed' => (bool)($reader['is_subscribed'] ?? false),
                    'auth_provider' => 'google',
                    'role' => 'reader'
                ]
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * PROFILE AVATAR: UPLOAD & DELETE (KHUSUS APLIKASI MOBILE FLUTTER)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && $path === '/api/profile/avatar') {
        $authUser = SupabaseAuth::requireUser();
        $input = getJsonInput();
        $email = strtolower(trim((string)($input['email'] ?? $authUser['email'] ?? '')));
        $authRole = strtolower((string)($authUser['role'] ?? 'reader'));
        if (!in_array($authRole, ['super_admin', 'admin'], true) && strtolower((string)$authUser['email']) !== $email) {
            respond(403, ['success' => false, 'message' => 'Anda hanya dapat mengubah foto profil akun sendiri.']);
        }
        $rawImage = trim((string)($input['image_base64'] ?? ''));

        if ($rawImage === '') {
            respond(422, ['success' => false, 'message' => 'Data gambar foto profil kosong.']);
        }

        // Bersihkan prefix data URI jika ada
        $mime = '';
        if (preg_match('/^data:(image\/(?:jpeg|jpg|png|webp));base64,(.+)$/i', $rawImage, $m)) {
            $mime = strtolower($m[1]);
            $b64 = $m[2];
        } else {
            $b64 = $rawImage;
        }

        $binary = base64_decode($b64, true);
        if ($binary === false || strlen($binary) < 16) {
            respond(422, ['success' => false, 'message' => 'Format gambar tidak valid.']);
        }
        if (strlen($binary) > 1600000) {
            respond(413, ['success' => false, 'message' => 'Ukuran foto maksimal 1.5 MB.']);
        }

        // Validasi magic bytes gambar agar 100% aman (hanya JPEG, PNG, WebP)
        $ext = null;
        if (substr($binary, 0, 3) === "\xFF\xD8\xFF") {
            $ext = 'jpg';
        } elseif (substr($binary, 0, 8) === "\x89PNG\r\n\x1A\n") {
            $ext = 'png';
        } elseif (substr($binary, 0, 4) === 'RIFF' && substr($binary, 8, 4) === 'WEBP') {
            $ext = 'webp';
        }
        if ($ext === null) {
            respond(422, ['success' => false, 'message' => 'Hanya mendukung file gambar JPG, PNG, atau WebP.']);
        }

        $rootDir = dirname(__DIR__, 2);
        $avatarDir = $rootDir . DIRECTORY_SEPARATOR . 'uploads' . DIRECTORY_SEPARATOR . 'avatars';
        if (!is_dir($avatarDir)) {
            @mkdir($avatarDir, 0755, true);
        }

        $safeKey = $email !== '' ? substr(hash('sha256', $email), 0, 16) : ('dev_' . bin2hex(random_bytes(6)));
        $fileName = 'avatar_' . $safeKey . '_' . time() . '.' . $ext;
        $fullPath = $avatarDir . DIRECTORY_SEPARATOR . $fileName;

        // Hapus file avatar lama milik user ini jika ada
        foreach (glob($avatarDir . DIRECTORY_SEPARATOR . 'avatar_' . $safeKey . '_*.*') ?: [] as $oldFile) {
            @unlink($oldFile);
        }

        if (@file_put_contents($fullPath, $binary) === false) {
            respond(500, ['success' => false, 'message' => 'Gagal menyimpan foto profil di server.']);
        }

        $publicUrl = '/uploads/avatars/' . $fileName;

        if ($email !== '') {
            $store = loadLocalStore();
            $changed = false;
            foreach ($store['readers'] as $idx => $r) {
                if (strtolower((string)($r['email'] ?? '')) === $email) {
                    $store['readers'][$idx]['photo_url'] = $publicUrl;
                    $store['readers'][$idx]['updated_at'] = date('Y-m-d H:i:s');
                    $changed = true;
                }
            }
            foreach ($store['staff'] as $idx => $s) {
                if (strtolower((string)($s['email'] ?? '')) === $email) {
                    $store['staff'][$idx]['photo_url'] = $publicUrl;
                    $store['staff'][$idx]['updated_at'] = date('Y-m-d H:i:s');
                    $changed = true;
                }
            }
            if ($changed) {
                saveLocalStore($store);
            }
        }

        respond(200, [
            'success' => true,
            'message' => 'Foto profil berhasil diperbarui.',
            'data' => ['photo_url' => $publicUrl],
        ]);
    }

    if (($method === 'DELETE' && $path === '/api/profile/avatar') || ($method === 'POST' && $path === '/api/profile/avatar/delete')) {
        $authUser = SupabaseAuth::requireUser();
        $input = getJsonInput();
        $email = strtolower(trim((string)($input['email'] ?? ($_GET['email'] ?? $authUser['email'] ?? ''))));
        $authRole = strtolower((string)($authUser['role'] ?? 'reader'));
        if (!in_array($authRole, ['super_admin', 'admin'], true) && strtolower((string)$authUser['email']) !== $email) {
            respond(403, ['success' => false, 'message' => 'Anda hanya dapat menghapus foto profil akun sendiri.']);
        }

        $rootDir = dirname(__DIR__, 2);
        $avatarDir = $rootDir . DIRECTORY_SEPARATOR . 'uploads' . DIRECTORY_SEPARATOR . 'avatars';

        if ($email !== '') {
            $safeKey = substr(hash('sha256', $email), 0, 16);
            foreach (glob($avatarDir . DIRECTORY_SEPARATOR . 'avatar_' . $safeKey . '_*.*') ?: [] as $oldFile) {
                @unlink($oldFile);
            }

            $store = loadLocalStore();
            $changed = false;
            foreach ($store['readers'] as $idx => $r) {
                if (strtolower((string)($r['email'] ?? '')) === $email) {
                    $store['readers'][$idx]['photo_url'] = '';
                    $store['readers'][$idx]['updated_at'] = date('Y-m-d H:i:s');
                    $changed = true;
                }
            }
            foreach ($store['staff'] as $idx => $s) {
                if (strtolower((string)($s['email'] ?? '')) === $email) {
                    $store['staff'][$idx]['photo_url'] = '';
                    $store['staff'][$idx]['updated_at'] = date('Y-m-d H:i:s');
                    $changed = true;
                }
            }
            if ($changed) {
                saveLocalStore($store);
            }
        }

        respond(200, [
            'success' => true,
            'message' => 'Foto profil berhasil dihapus.',
            'data' => ['photo_url' => ''],
        ]);
    }

    /* ------------------------------------------------------------
     * READER AUTH: FORGOT & RESET PASSWORD (HONEST REGISTERED CHECK)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && ($path === '/api/auth/forgot-password' || $path === '/api/auth/reset-password')) {
        $input = getJsonInput();
        $email = strtolower(trim((string)($input['email'] ?? '')));
        $newPassword = (string)($input['new_password'] ?? '');

        if (!isValidEmailAddress($email)) {
            respond(422, ['success' => false, 'message' => 'Format alamat Email/Gmail tidak valid (contoh yang benar: nama@gmail.com).']);
        }

        $store = loadLocalStore();
        $foundReaderIdx = null;
        $foundStaffIdx = null;
        $accountName = '';

        foreach ($store['readers'] as $idx => $r) {
            if (strtolower($r['email']) === $email) {
                $foundReaderIdx = $idx;
                $accountName = $r['full_name'];
                break;
            }
        }
        if ($foundReaderIdx === null) {
            foreach ($store['staff'] as $idx => $s) {
                if (strtolower($s['email']) === $email) {
                    $foundStaffIdx = $idx;
                    $accountName = $s['full_name'];
                    break;
                }
            }
        }

        if ($foundReaderIdx === null && $foundStaffIdx === null) {
            respond(404, [
                'success' => false,
                'message' => "Alamat email '{$email}' TIDAK TERDAFTAR di sistem Magelang Ekspres. Pastikan Anda memasukkan email yang sudah pernah didaftarkan, atau silakan Daftar Baru."
            ]);
        }

        if ($newPassword !== '') {
            if (strlen($newPassword) < 4) {
                respond(422, ['success' => false, 'message' => 'Kata sandi baru minimal 4 karakter.']);
            }
            if ($foundReaderIdx !== null) {
                $store['readers'][$foundReaderIdx]['password_hash'] = password_hash($newPassword, PASSWORD_BCRYPT);
                $store['readers'][$foundReaderIdx]['updated_at'] = date('Y-m-d H:i:s');
            } elseif ($foundStaffIdx !== null) {
                $store['staff'][$foundStaffIdx]['password_hash'] = password_hash($newPassword, PASSWORD_BCRYPT);
            }
            saveLocalStore($store);

            respond(200, [
                'success' => true,
                'reset_completed' => true,
                'message' => "Kata sandi untuk akun terdaftar {$email} ({$accountName}) berhasil diperbarui! Silakan masuk dengan kata sandi baru Anda."
            ]);
        }

        respond(200, [
            'success' => true,
            'verified_registered' => true,
            'account_name' => $accountName,
            'message' => "Email terdaftar ditemukan atas nama {$accountName} ({$email}). Silakan masukkan kata sandi baru Anda untuk menyelesaikan pemulihan akun.",
            'data' => [
                'email' => $email,
                'account_name' => $accountName,
                'verified' => true
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * DASHBOARD REAL-TIME STATS (100% HONEST - 0 IF EMPTY)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && ($path === '/api/stats' || $path === '/api/admin/stats')) {
        $store = loadLocalStore();
        $now = time();
        $totalArticles = count($store['articles']);
        $totalEpaper = count($store['publications']);
        $subscribers = array_filter($store['readers'], fn($r) => !empty($r['is_subscribed']));
        $totalSubscribers = count($subscribers);
        $paidPayments = array_filter($store['payments'], fn($p) => in_array($p['status'] ?? '', ['paid', 'confirmed'], true));
        $pendingPayments = array_filter($store['payments'], fn($p) => ($p['status'] ?? '') === 'pending');
        $totalRevenue = array_reduce($paidPayments, fn($carry, $p) => $carry + (int)($p['amount_idr'] ?? 0), 0);

        $enrichedSubscribers = array_map(function (array $r) use ($now) {
            $expStr = $r['subscription_expires_at'] ?? null;
            $expTs = $expStr ? strtotime((string)$expStr) : null;
            $daysLeft = ($expTs && $expTs > $now) ? (int)ceil(($expTs - $now) / 86400) : 0;
            $months = (int)($r['total_months_subscribed'] ?? (!empty($r['is_subscribed']) ? 1 : 0));
            $r['days_remaining'] = $daysLeft;
            $r['subscription_duration_label'] = formatSubscriptionDuration($r['subscription_started_at'] ?? null, $months);
            $r['active_devices_count'] = count(is_array($r['active_devices'] ?? null) ? $r['active_devices'] : []);
            return $r;
        }, array_reverse($store['readers']));

        respond(200, [
            'success' => true,
            'data' => [
                'total_articles'      => $totalArticles,
                'total_publications'  => $totalEpaper,
                'total_subscribers'   => $totalSubscribers,
                'total_registered_readers' => count($store['readers']),
                'total_views'         => (int)($store['analytics']['total_views'] ?? 0),
                'unique_readers_count'=> count($store['analytics']['unique_visitors'] ?? []),
                'qris_scans'          => (int)($store['analytics']['qris_scans'] ?? 0),
                'pending_qris_count'  => count($pendingPayments),
                'pending_payments'    => count($pendingPayments),
                'trash_count'         => count($store['trash'] ?? []),
                'total_revenue'       => $totalRevenue,
                'total_payments'      => count($paidPayments),
                'recent_transactions' => array_reverse($store['payments']),
                'recent_subscribers'  => $enrichedSubscribers,
                'recent_reads'        => $store['analytics']['recent_reads'] ?? [],
                'system_status'       => 'Aktif & Real-time'
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * ADMIN: MANUAL QRIS PAYMENT VERIFICATION & SUBSCRIPTION CONTROL
     * ------------------------------------------------------------ */
    if ($method === 'POST' && preg_match('#^/api/admin/payments/([0-9]+)/verify$#', $path, $pmMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $paymentId = (int)$pmMatch[1];
        $store = loadLocalStore();
        $userEmail = null;
        $userName = 'Pelanggan';

        $durationDays = 30;
        foreach ($store['payments'] as &$p) {
            if ((int)$p['id'] === $paymentId) {
                $p['status'] = 'paid';
                $p['paid_at'] = date('Y-m-d H:i:s');
                $p['verified_by'] = 'Admin Mutasi Mandiri';
                $userEmail = $p['user_email'] ?? null;
                $userName = $p['user_name'] ?? 'Pelanggan';
                $durationDays = max(1, (int)($p['duration_days'] ?? 30));
                break;
            }
        }
        unset($p);

        if ($userEmail) {
            $now = time();
            foreach ($store['readers'] as &$r) {
                if (strtolower($r['email']) === strtolower($userEmail)) {
                    $currentExpTs = !empty($r['subscription_expires_at']) ? strtotime((string)$r['subscription_expires_at']) : 0;
                    $baseTs = ($currentExpTs && $currentExpTs > $now) ? $currentExpTs : $now;
                    $r['is_subscribed'] = true;
                    $r['subscription_status'] = 'active';
                    if (empty($r['subscription_started_at'])) {
                        $r['subscription_started_at'] = date('Y-m-d H:i:s', $now);
                    }
                    $r['subscription_expires_at'] = date('Y-m-d H:i:s', $baseTs + ($durationDays * 86400));
                    $r['total_months_subscribed'] = (int)($r['total_months_subscribed'] ?? 0) + max(1, (int)round($durationDays / 30));
                    $r['last_renewed_at'] = date('Y-m-d H:i:s', $now);
                    $r['updated_at'] = date('Y-m-d H:i:s', $now);
                }
            }
            unset($r);
            saveLocalStore($store);
            respond(200, [
                'success' => true,
                'message' => "Dana masuk ke Mandiri 185-00-0396800-2 (#{$paymentId}) telah terverifikasi! Akses Premium {$userName} ({$userEmail}) otomatis TERBUKA selama {$durationDays} hari.",
                'data' => [
                    'payment_id' => $paymentId,
                    'email' => $userEmail,
                    'is_subscribed' => true,
                    'subscription_status' => 'active',
                    'duration_days' => $durationDays,
                ]
            ]);
        }
        respond(404, ['success' => false, 'message' => 'Transaksi QRIS tidak ditemukan.']);
    }

    if ($method === 'POST' && preg_match('#^/api/admin/payments/([0-9]+)/reject$#', $path, $pmRejMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $paymentId = (int)$pmRejMatch[1];
        $store = loadLocalStore();
        $userEmail = null;

        foreach ($store['payments'] as &$p) {
            if ((int)$p['id'] === $paymentId) {
                $p['status'] = 'rejected';
                $userEmail = $p['user_email'] ?? null;
                break;
            }
        }
        unset($p);

        if ($userEmail) {
            foreach ($store['readers'] as &$r) {
                if (strtolower($r['email']) === strtolower($userEmail) && empty($r['is_subscribed'])) {
                    $r['subscription_status'] = 'rejected';
                }
            }
            unset($r);
            saveLocalStore($store);
            respond(200, ['success' => true, 'message' => "Pengajuan QRIS #{$paymentId} ditolak karena dana belum masuk. Kunci langganan tetap terkunci."]);
        }
        respond(404, ['success' => false, 'message' => 'Transaksi tidak ditemukan.']);
    }

    /* ------------------------------------------------------------
     * ADMIN: HAPUS SEMUA TRANSAKSI KE SAMPAH DAUR ULANG (30 HARI)
     * ------------------------------------------------------------ */
    if ($method === 'DELETE' && $path === '/api/admin/payments/bulk-trash') {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $store = loadLocalStore();
        $count = count($store['payments'] ?? []);
        if ($count === 0) {
            respond(200, ['success' => true, 'message' => 'Tidak ada data transaksi mutasi untuk dipindahkan.', 'count' => 0]);
        }
        foreach ($store['payments'] as $p) {
            moveToTrash($store, 'payments', 'Transaksi QRIS', $p, 'user_name');
        }
        $store['payments'] = [];
        saveLocalStore($store);
        respond(200, [
            'success' => true,
            'message' => "Berhasil memindahkan seluruh {$count} data transaksi mutasi ke Sampah Daur Ulang (30 Hari).",
            'count' => $count
        ]);
    }

    if ($method === 'DELETE' && preg_match('#^/api/admin/payments/([0-9]+)$#', $path, $pmDelMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $paymentId = (int)$pmDelMatch[1];
        $store = loadLocalStore();
        $deletedItem = null;
        $remaining = [];
        foreach ($store['payments'] as $p) {
            if ((int)$p['id'] === $paymentId) {
                $deletedItem = $p;
            } else {
                $remaining[] = $p;
            }
        }
        if (!$deletedItem) {
            respond(404, ['success' => false, 'message' => 'Transaksi tidak ditemukan.']);
        }
        $store['payments'] = $remaining;
        $trashEntry = moveToTrash($store, 'payments', 'Transaksi QRIS', $deletedItem, 'user_name');
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Data transaksi QRIS dipindahkan ke Sampah Daur Ulang (30 hari).', 'trash' => $trashEntry]);
    }

    if ($method === 'POST' && $path === '/api/admin/payments') {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $input = getJsonInput();
        $userName = trim((string)($input['user_name'] ?? 'Pelanggan QRIS'));
        $userEmail = strtolower(trim((string)($input['user_email'] ?? '')));
        $amount = (int)($input['amount_idr'] ?? 25000);
        $paymentMethod = trim((string)($input['payment_method'] ?? 'QRIS Mandiri'));
        $status = strtolower(trim((string)($input['status'] ?? 'pending')));
        if (!in_array($status, ['pending', 'paid', 'rejected'], true)) {
            $status = 'pending';
        }
        if ($userEmail === '' || !isValidEmailAddress($userEmail)) {
            respond(422, ['success' => false, 'message' => 'Format Email/Gmail pelanggan wajib valid.']);
        }

        $store = loadLocalStore();
        $now = time();
        $maxPId = 0;
        foreach ($store['payments'] as $p) {
            if ((int)$p['id'] > $maxPId) $maxPId = (int)$p['id'];
        }
        $newPayment = [
            'id' => $maxPId + 1,
            'subscription_id' => $maxPId + 1,
            'user_name' => $userName ?: 'Pelanggan QRIS',
            'user_email' => $userEmail,
            'provider' => 'QRIS Mandiri',
            'payment_method' => $paymentMethod ?: 'QRIS Mandiri',
            'is_renewal' => stripos($paymentMethod, 'perpanjang') !== false,
            'amount_idr' => $amount > 0 ? $amount : 25000,
            'status' => $status,
            'paid_at' => $status === 'paid' ? date('Y-m-d H:i:s', $now) : null,
            'created_at' => date('Y-m-d H:i:s', $now)
        ];
        array_unshift($store['payments'], $newPayment);

        // Sync reader record if needed
        $foundReader = false;
        foreach ($store['readers'] as &$r) {
            if (strtolower($r['email']) === $userEmail) {
                $r['full_name'] = $userName ?: $r['full_name'];
                if ($status === 'paid') {
                    $r['is_subscribed'] = true;
                    $r['subscription_status'] = 'active';
                    if (empty($r['subscription_started_at'])) {
                        $r['subscription_started_at'] = date('Y-m-d H:i:s', $now);
                    }
                    $curExp = !empty($r['subscription_expires_at']) ? strtotime((string)$r['subscription_expires_at']) : 0;
                    $baseTs = ($curExp && $curExp > $now) ? $curExp : $now;
                    $r['subscription_expires_at'] = date('Y-m-d H:i:s', $baseTs + (30 * 86400));
                    $r['total_months_subscribed'] = max(1, (int)($r['total_months_subscribed'] ?? 0) + 1);
                } elseif ($status === 'pending' && empty($r['is_subscribed'])) {
                    $r['subscription_status'] = 'pending';
                }
                $r['updated_at'] = date('Y-m-d H:i:s', $now);
                $foundReader = true;
                break;
            }
        }
        unset($r);

        if (!$foundReader) {
            $maxRId = 0;
            foreach ($store['readers'] as $r) {
                if ((int)$r['id'] > $maxRId) $maxRId = (int)$r['id'];
            }
            $store['readers'][] = [
                'id' => $maxRId + 1,
                'full_name' => $userName ?: 'Pelanggan QRIS',
                'email' => $userEmail,
                'password_hash' => password_hash('12345678', PASSWORD_BCRYPT),
                'is_subscribed' => $status === 'paid',
                'subscription_status' => $status === 'paid' ? 'active' : ($status === 'rejected' ? 'rejected' : 'pending'),
                'subscription_started_at' => $status === 'paid' ? date('Y-m-d H:i:s', $now) : null,
                'subscription_expires_at' => $status === 'paid' ? date('Y-m-d H:i:s', $now + (30 * 86400)) : null,
                'total_months_subscribed' => $status === 'paid' ? 1 : 0,
                'active_devices' => [],
                'favorites' => [],
                'created_at' => date('Y-m-d H:i:s', $now),
                'updated_at' => date('Y-m-d H:i:s', $now)
            ];
        }

        saveLocalStore($store);
        respond(201, ['success' => true, 'message' => 'Transaksi QRIS berhasil ditambahkan & disimpan.', 'data' => $newPayment]);
    }

    if ($method === 'PUT' && preg_match('#^/api/admin/payments/([0-9]+)$#', $path, $pmUpdMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $paymentId = (int)$pmUpdMatch[1];
        $input = getJsonInput();
        $store = loadLocalStore();
        $now = time();
        $updatedPayment = null;

        foreach ($store['payments'] as &$p) {
            if ((int)$p['id'] === $paymentId) {
                if (!empty($input['user_name'])) $p['user_name'] = trim((string)$input['user_name']);
                if (!empty($input['user_email'])) $p['user_email'] = strtolower(trim((string)$input['user_email']));
                if (isset($input['amount_idr'])) $p['amount_idr'] = max(0, (int)$input['amount_idr']);
                if (!empty($input['payment_method'])) $p['payment_method'] = trim((string)$input['payment_method']);
                if (!empty($input['status']) && in_array($input['status'], ['pending', 'paid', 'rejected'], true)) {
                    $p['status'] = $input['status'];
                    if ($p['status'] === 'paid' && empty($p['paid_at'])) {
                        $p['paid_at'] = date('Y-m-d H:i:s', $now);
                    }
                }
                $updatedPayment = $p;
                break;
            }
        }
        unset($p);

        if (!$updatedPayment) {
            respond(404, ['success' => false, 'message' => 'Transaksi tidak ditemukan.']);
        }

        // Sync reader subscription status if payment status updated
        $uEmail = strtolower($updatedPayment['user_email'] ?? '');
        if ($uEmail !== '') {
            foreach ($store['readers'] as &$r) {
                if (strtolower($r['email']) === $uEmail) {
                    $r['full_name'] = $updatedPayment['user_name'] ?: $r['full_name'];
                    if ($updatedPayment['status'] === 'paid') {
                        $r['is_subscribed'] = true;
                        $r['subscription_status'] = 'active';
                        if (empty($r['subscription_started_at'])) {
                            $r['subscription_started_at'] = date('Y-m-d H:i:s', $now);
                        }
                        if (empty($r['subscription_expires_at']) || strtotime((string)$r['subscription_expires_at']) <= $now) {
                            $r['subscription_expires_at'] = date('Y-m-d H:i:s', $now + (30 * 86400));
                        }
                        if (empty($r['total_months_subscribed'])) {
                            $r['total_months_subscribed'] = 1;
                        }
                    } elseif ($updatedPayment['status'] === 'rejected' && empty($r['is_subscribed'])) {
                        $r['subscription_status'] = 'rejected';
                    }
                    $r['updated_at'] = date('Y-m-d H:i:s', $now);
                    break;
                }
            }
            unset($r);
        }

        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Transaksi QRIS berhasil diperbarui.', 'data' => $updatedPayment]);
    }

    if ($method === 'POST' && (preg_match('#^/api/admin/readers/([0-9]+)/toggle-vip$#', $path, $rdMatch) || preg_match('#^/api/admin/readers/([0-9]+)/toggle-premium$#', $path, $rdMatch))) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $readerId = (int)$rdMatch[1];
        $store = loadLocalStore();
        $now = time();

        foreach ($store['readers'] as &$r) {
            if ((int)$r['id'] === $readerId) {
                $r['is_subscribed'] = !($r['is_subscribed'] ?? false);
                if ($r['is_subscribed']) {
                    $r['subscription_status'] = 'active';
                    if (empty($r['subscription_started_at'])) {
                        $r['subscription_started_at'] = date('Y-m-d H:i:s', $now);
                    }
                    $r['subscription_expires_at'] = date('Y-m-d H:i:s', $now + (30 * 86400));
                    if (empty($r['total_months_subscribed'])) {
                        $r['total_months_subscribed'] = 1;
                    }
                } else {
                    $r['subscription_status'] = 'stopped';
                    $r['subscription_expires_at'] = null;
                }
                $r['updated_at'] = date('Y-m-d H:i:s', $now);
                $newStatus = $r['is_subscribed'];
                $email = $r['email'];
                saveLocalStore($store);
                $msg = $newStatus ? "Kunci langganan Premium {$email} dibuka oleh Admin (aktif 30 hari)." : "Langganan Premium {$email} dihentikan/dikunci kembali.";
                respond(200, ['success' => true, 'message' => $msg, 'is_subscribed' => $newStatus]);
            }
        }
        unset($r);
        respond(404, ['success' => false, 'message' => 'Pembaca tidak ditemukan.']);
    }

    if ($method === 'POST' && preg_match('#^/api/admin/readers/([0-9]+)/reset-devices$#', $path, $rdDevMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $readerId = (int)$rdDevMatch[1];
        $store = loadLocalStore();
        foreach ($store['readers'] as &$r) {
            if ((int)$r['id'] === $readerId) {
                $r['active_devices'] = [];
                saveLocalStore($store);
                respond(200, ['success' => true, 'message' => "Slot perangkat untuk pelanggan {$r['full_name']} berhasil direset (0/3)."]);
            }
        }
        unset($r);
        respond(404, ['success' => false, 'message' => 'Pembaca tidak ditemukan.']);
    }

    if ($method === 'DELETE' && preg_match('#^/api/admin/readers/([0-9]+)$#', $path, $rdDelMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $readerId = (int)$rdDelMatch[1];
        $store = loadLocalStore();
        $deletedItem = null;
        $remaining = [];
        foreach ($store['readers'] as $r) {
            if ((int)$r['id'] === $readerId) {
                $deletedItem = $r;
            } else {
                $remaining[] = $r;
            }
        }
        if (!$deletedItem) {
            respond(404, ['success' => false, 'message' => 'Pembaca tidak ditemukan.']);
        }
        $store['readers'] = $remaining;
        $trashEntry = moveToTrash($store, 'readers', 'Pelanggan & Pembaca', $deletedItem, 'full_name');
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => "Akun {$deletedItem['full_name']} dipindahkan ke Sampah Daur Ulang (30 hari).", 'trash' => $trashEntry]);
    }

    if ($method === 'POST' && $path === '/api/admin/readers') {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $input = getJsonInput();
        $fullName = trim((string)($input['full_name'] ?? ''));
        $email = strtolower(trim((string)($input['email'] ?? '')));
        $password = (string)($input['password'] ?? '12345678');
        $isSubscribed = filter_var($input['is_subscribed'] ?? false, FILTER_VALIDATE_BOOLEAN);
        $monthsCount = max(0, (int)($input['total_months_subscribed'] ?? ($isSubscribed ? 1 : 0)));
        $daysActive = max(1, (int)($input['days_active'] ?? 30));

        if ($fullName === '' || $email === '') {
            respond(422, ['success' => false, 'message' => 'Nama lengkap dan Email wajib diisi.']);
        }
        if (!isValidEmailAddress($email)) {
            respond(422, ['success' => false, 'message' => 'Format Email/Gmail tidak valid.']);
        }

        $store = loadLocalStore();
        foreach ($store['readers'] as $r) {
            if (strtolower($r['email']) === $email) {
                respond(422, ['success' => false, 'message' => 'Email tersebut sudah terdaftar sebagai pelanggan/pembaca.']);
            }
        }

        $maxId = 0;
        foreach ($store['readers'] as $r) {
            if ((int)$r['id'] > $maxId) $maxId = (int)$r['id'];
        }
        $now = time();
        $newReader = [
            'id' => $maxId + 1,
            'full_name' => $fullName,
            'email' => $email,
            'password_hash' => password_hash($password !== '' ? $password : '12345678', PASSWORD_BCRYPT),
            'is_subscribed' => $isSubscribed,
            'subscription_status' => $isSubscribed ? 'active' : 'none',
            'subscription_started_at' => $isSubscribed ? date('Y-m-d H:i:s', $now) : null,
            'subscription_expires_at' => $isSubscribed ? date('Y-m-d H:i:s', $now + ($daysActive * 86400)) : null,
            'total_months_subscribed' => $isSubscribed ? max(1, $monthsCount) : $monthsCount,
            'active_devices' => [],
            'favorites' => [],
            'created_at' => date('Y-m-d H:i:s', $now),
            'updated_at' => date('Y-m-d H:i:s', $now)
        ];
        array_unshift($store['readers'], $newReader);
        saveLocalStore($store);
        respond(201, ['success' => true, 'message' => "Akun pelanggan/pembaca {$fullName} berhasil ditambahkan.", 'data' => $newReader]);
    }

    if ($method === 'PUT' && preg_match('#^/api/admin/readers/([0-9]+)$#', $path, $rdUpdMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $readerId = (int)$rdUpdMatch[1];
        $input = getJsonInput();
        $store = loadLocalStore();
        $now = time();
        $updatedReader = null;

        foreach ($store['readers'] as &$r) {
            if ((int)$r['id'] === $readerId) {
                if (!empty($input['full_name'])) {
                    $r['full_name'] = trim((string)$input['full_name']);
                }
                if (!empty($input['email'])) {
                    $newEmail = strtolower(trim((string)$input['email']));
                    if (!isValidEmailAddress($newEmail)) {
                        respond(422, ['success' => false, 'message' => 'Format Email/Gmail tidak valid.']);
                    }
                    $r['email'] = $newEmail;
                }
                if (!empty($input['password'])) {
                    $r['password_hash'] = password_hash((string)$input['password'], PASSWORD_BCRYPT);
                }
                if (isset($input['is_subscribed'])) {
                    $isSub = filter_var($input['is_subscribed'], FILTER_VALIDATE_BOOLEAN);
                    $r['is_subscribed'] = $isSub;
                    if ($isSub) {
                        $r['subscription_status'] = 'active';
                        if (empty($r['subscription_started_at'])) {
                            $r['subscription_started_at'] = date('Y-m-d H:i:s', $now);
                        }
                        $daysActive = max(1, (int)($input['days_active'] ?? 30));
                        $r['subscription_expires_at'] = date('Y-m-d H:i:s', $now + ($daysActive * 86400));
                        $r['total_months_subscribed'] = max(1, (int)($input['total_months_subscribed'] ?? ($r['total_months_subscribed'] ?: 1)));
                    } else {
                        $r['subscription_status'] = 'none';
                        $r['subscription_expires_at'] = null;
                    }
                }
                if (isset($input['total_months_subscribed'])) {
                    $r['total_months_subscribed'] = max(0, (int)$input['total_months_subscribed']);
                }
                $r['updated_at'] = date('Y-m-d H:i:s', $now);
                $updatedReader = $r;
                break;
            }
        }
        unset($r);

        if (!$updatedReader) {
            respond(404, ['success' => false, 'message' => 'Pembaca tidak ditemukan.']);
        }
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => "Data pelanggan {$updatedReader['full_name']} berhasil diperbarui.", 'data' => $updatedReader]);
    }

    /* ------------------------------------------------------------
     * SUBSCRIPTION & QRIS PAYMENT FLOW (REQUIRES ADMIN VERIFICATION)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && ($path === '/api/subscriptions' || $path === '/api/subscriptions/subscribe' || $path === '/api/payments/confirm')) {
        $input = getJsonInput();
        $user = getAuthenticatedUser();

        $userEmail = !empty($input['email']) ? strtolower(trim((string)$input['email'])) : ($user['email'] ?? '');
        $userName = !empty($input['full_name']) ? trim((string)$input['full_name']) : ($user['full_name'] ?? 'Pelanggan QRIS');
        $amount = (int)($input['amount'] ?? 25000);
        $isRenewal = filter_var($input['is_renewal'] ?? false, FILTER_VALIDATE_BOOLEAN);

        if (!isValidEmailAddress($userEmail)) {
            respond(422, ['success' => false, 'message' => 'Silakan masuk (login) dengan alamat Email/Gmail yang valid dan terdaftar sebelum mengajukan konfirmasi QRIS.']);
        }

        // WAJIB VERIFIKASI DANA MASUK: Client tidak boleh membuka VIP sendiri sebelum mutasi Bank Mandiri 185-00-0396800-2 terkonfirmasi
        $autoVerify = false;
        $planType = strtolower(trim((string)($input['plan_type'] ?? 'monthly')));
        $days = 30;
        $planName = 'Paket 1 Bulan (Rp ' . number_format($amount, 0, ',', '.') . ')';
        if ($planType === 'annual' || $amount >= 100000) {
            $days = 365;
            $planName = 'Paket 1 Tahun (Hemat 64%)';
        } elseif ($planType === '3month' || ($amount >= 45000 && $amount < 100000)) {
            $days = 90;
            $planName = 'Paket 3 Bulan';
        } elseif ($planType === 'retail' || $amount <= 10000) {
            $days = 7;
            $planName = 'Beli Eceran 1 Edisi';
        }

        $now = time();
        $store = loadLocalStore();
        $foundReader = false;
        $currentlySubscribed = false;
        foreach ($store['readers'] as &$r) {
            if (strtolower($r['email']) === $userEmail) {
                $currentlySubscribed = !empty($r['is_subscribed']) &&
                    (empty($r['subscription_expires_at']) || strtotime((string)$r['subscription_expires_at']) > $now);
                if (!$currentlySubscribed) {
                    $r['subscription_status'] = 'pending';
                }
                $r['pending_payment_at'] = date('Y-m-d H:i:s');
                $r['updated_at'] = date('Y-m-d H:i:s');
                $userName = $r['full_name'] ?: $userName;
                $foundReader = true;
                break;
            }
        }
        unset($r);

        if (!$foundReader) {
            $maxRId = 0;
            foreach ($store['readers'] as $r) {
                if ((int)$r['id'] > $maxRId) $maxRId = (int)$r['id'];
            }
            $store['readers'][] = [
                'id' => $maxRId + 1,
                'full_name' => $userName,
                'email' => $userEmail,
                'password_hash' => password_hash(bin2hex(random_bytes(8)), PASSWORD_BCRYPT),
                'is_subscribed' => false,
                'subscription_status' => 'pending',
                'subscription_started_at' => null,
                'subscription_expires_at' => null,
                'total_months_subscribed' => 0,
                'active_devices' => [],
                'created_at' => date('Y-m-d H:i:s'),
                'updated_at' => date('Y-m-d H:i:s')
            ];
        }

        $maxPId = 0;
        foreach ($store['payments'] as $p) {
            if ((int)$p['id'] > $maxPId) $maxPId = (int)$p['id'];
        }
        $paymentId = $maxPId + 1;
        $invNo = 'INV-ME-' . date('Ymd') . '-' . str_pad((string)$paymentId, 4, '0', STR_PAD_LEFT);
        $methodLabel = trim((string)($input['payment_method'] ?? 'QRIS Mandiri Magelang'));

        $newPaymentRecord = [
            'id' => $paymentId,
            'subscription_id' => $paymentId,
            'invoice_no' => $invNo,
            'user_name' => $userName,
            'user_email' => $userEmail,
            'merchant_name' => 'PT Wahana Semesta Magelang Digital',
            'bank_name' => 'Mandiri Magelang',
            'bank_account' => '185-00-0396800-2',
            'provider' => $methodLabel ?: 'QRIS Mandiri Magelang',
            'payment_method' => $planName,
            'duration_days' => $days,
            'is_renewal' => $isRenewal,
            'amount_idr' => $amount,
            'status' => 'pending',
            'paid_at' => null,
            'created_at' => date('Y-m-d H:i:s')
        ];
        $store['payments'][] = $newPaymentRecord;
        saveLocalStore($store);

        $emailReceipt = [
            'invoice_no' => $invNo,
            'sent_to_email' => $userEmail,
            'user_name' => $userName,
            'plan_name' => $planName,
            'amount_idr' => $amount,
            'amount_formatted' => 'Rp ' . number_format($amount, 0, ',', '.'),
            'merchant_name' => 'PT Wahana Semesta Magelang Digital',
            'bank_name' => 'Mandiri Magelang',
            'bank_account' => '185-00-0396800-2',
            'verification_status' => 'MENUNGGU VERIFIKASI DANA MASUK',
            'verification_code' => 'ME-' . strtoupper(substr(md5($invNo . $userEmail), 0, 8)),
            'timestamp' => date('d M Y H:i:s') . ' WIB',
            'valid_until' => null
        ];

        respond(201, [
            'success' => true,
            'auto_verified' => false,
            'is_subscribed' => $currentlySubscribed,
            'message' => 'Pengajuan pembayaran tercatat! Menunggu dana masuk ke PT. Wahana Semesta Magelang (185-00-0396800-2 Mandiri Magelang). Setelah terverifikasi, akses Premium otomatis terbuka realtime.',
            'data' => [
                'payment_id' => $paymentId,
                'invoice_no' => $invNo,
                'status' => 'pending',
                'is_subscribed' => $currentlySubscribed,
                'subscription_status' => $currentlySubscribed ? 'active' : 'pending',
                'merchant_name' => 'PT Wahana Semesta Magelang Digital',
                'bank_name' => 'Mandiri Magelang',
                'bank_account' => '185-00-0396800-2',
                'amount_idr' => $amount,
                'duration_days' => $days,
                'email_receipt' => $emailReceipt
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * REAL-TIME PAYMENT STATUS POLLING (/api/payments/status)
     * ------------------------------------------------------------ */
    /* ------------------------------------------------------------
     * REAL-TIME PAYMENT STATUS STREAM (SSE) + POLLING
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/payments/stream') {
        $invoiceNo = trim((string)($_GET['invoice_no'] ?? ''));
        $email = strtolower(trim((string)($_GET['email'] ?? '')));
        if ($invoiceNo === '' && $email === '') {
            respond(422, ['success' => false, 'message' => 'invoice_no atau email wajib diisi.']);
        }

        header('Content-Type: text/event-stream');
        header('Cache-Control: no-cache, no-store, must-revalidate');
        header('Connection: keep-alive');
        header('X-Accel-Buffering: no');
        @ini_set('output_buffering', 'off');
        @ini_set('zlib.output_compression', '0');

        // Kirim 1 snapshot SSE langsung tanpa sleep() agar PHP built-in server tidak pernah terblokir!
        $store = loadLocalStore();
        $matchedPayment = null;
        foreach (array_reverse($store['payments'] ?? []) as $p) {
            if ($invoiceNo !== '' && ($p['invoice_no'] ?? '') === $invoiceNo) {
                $matchedPayment = $p;
                break;
            }
            if ($invoiceNo === '' && $email !== '' && strtolower((string)($p['user_email'] ?? '')) === $email) {
                $matchedPayment = $p;
                break;
            }
        }
        $targetEmail = $email !== '' ? $email : strtolower((string)($matchedPayment['user_email'] ?? ''));
        $isSubscribed = false;
        $expiresAt = null;
        $now = time();
        if ($targetEmail !== '') {
            foreach ($store['readers'] ?? [] as $r) {
                if (strtolower((string)($r['email'] ?? '')) === $targetEmail) {
                    $expStr = $r['subscription_expires_at'] ?? null;
                    $expTs = $expStr ? strtotime((string)$expStr) : 0;
                    $isSubscribed = !empty($r['is_subscribed']) && (!$expTs || $expTs > $now);
                    $expiresAt = $expStr;
                    break;
                }
            }
        }
        $payStatus = strtolower((string)($matchedPayment['status'] ?? ($isSubscribed ? 'paid' : 'pending')));
        $isPaid = in_array($payStatus, ['paid', 'settlement', 'confirmed'], true);
        $payload = json_encode([
            'invoice_no' => $matchedPayment['invoice_no'] ?? $invoiceNo,
            'status' => $payStatus,
            'is_paid' => $isPaid,
            'is_subscribed' => $isSubscribed,
            'expires_at' => $expiresAt,
            'paid_at' => $matchedPayment['paid_at'] ?? null,
        ], JSON_UNESCAPED_SLASHES);

        echo "retry: 2500\n";
        echo "event: payment_status\n";
        echo "data: {$payload}\n\n";
        @ob_flush();
        @flush();
        exit;
    }

    if ($method === 'GET' && $path === '/api/payments/status') {
        $invoiceNo = trim((string)($_GET['invoice_no'] ?? ''));
        $email = strtolower(trim((string)($_GET['email'] ?? '')));
        $store = loadLocalStore();

        $matchedPayment = null;
        foreach (array_reverse($store['payments'] ?? []) as $p) {
            if ($invoiceNo !== '' && ($p['invoice_no'] ?? '') === $invoiceNo) {
                $matchedPayment = $p;
                break;
            }
            if ($invoiceNo === '' && $email !== '' && strtolower((string)($p['user_email'] ?? '')) === $email) {
                $matchedPayment = $p;
                break;
            }
        }

        $targetEmail = $email !== '' ? $email : strtolower((string)($matchedPayment['user_email'] ?? ''));
        $isSubscribed = false;
        $expiresAt = null;
        $subStatus = 'none';
        $now = time();

        if ($targetEmail !== '') {
            foreach ($store['readers'] ?? [] as $r) {
                if (strtolower((string)($r['email'] ?? '')) === $targetEmail) {
                    $expStr = $r['subscription_expires_at'] ?? null;
                    $expTs = $expStr ? strtotime((string)$expStr) : 0;
                    $isSubscribed = !empty($r['is_subscribed']) && (!$expTs || $expTs > $now);
                    $expiresAt = $expStr;
                    $subStatus = $isSubscribed ? 'active' : ($r['subscription_status'] ?? 'none');
                    break;
                }
            }
        }

        $payStatus = $matchedPayment['status'] ?? ($isSubscribed ? 'paid' : 'pending');
        respond(200, [
            'success' => true,
            'data' => [
                'invoice_no' => $matchedPayment['invoice_no'] ?? $invoiceNo,
                'payment_id' => $matchedPayment['id'] ?? null,
                'status' => $payStatus,
                'is_paid' => ($payStatus === 'paid' || $payStatus === 'confirmed'),
                'is_subscribed' => $isSubscribed,
                'subscription_status' => $subStatus,
                'expires_at' => $expiresAt,
                'paid_at' => $matchedPayment['paid_at'] ?? null,
                'amount_idr' => (int)($matchedPayment['amount_idr'] ?? 0),
                'merchant_name' => 'PT Wahana Semesta Magelang Digital',
                'bank_name' => 'Mandiri Magelang',
                'bank_account' => '185-00-0396800-2',
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * PAYMENT GATEWAY / BANK MANDIRI WEBHOOK (CRYPTOGRAPHIC SIGNATURE + IDEMPOTENT)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && ($path === '/api/payments/webhook/mandiri' || $path === '/api/payments/webhook/gateway' || $path === '/api/payments/webhook')) {
        $rawBody = file_get_contents('php://input') ?: '';
        $input = json_decode($rawBody, true);
        if (!is_array($input)) {
            $input = !empty($_POST) ? $_POST : [];
        }

        // 1. Verifikasi Cryptographic Signature Key resmi Payment Gateway
        $midtransKey = $_ENV['MIDTRANS_SERVER_KEY'] ?? getenv('MIDTRANS_SERVER_KEY') ?: '';
        $xenditToken = $_ENV['XENDIT_CALLBACK_TOKEN'] ?? getenv('XENDIT_CALLBACK_TOKEN') ?: '';
        $tripayKey = $_ENV['TRIPAY_PRIVATE_KEY'] ?? getenv('TRIPAY_PRIVATE_KEY') ?: '';
        $duitkuKey = $_ENV['DUITKU_API_KEY'] ?? getenv('DUITKU_API_KEY') ?: '';
        $mandiriSecret = $_ENV['MANDIRI_WEBHOOK_SECRET'] ?? getenv('MANDIRI_WEBHOOK_SECRET') ?: 'ME_MANDIRI_WEBHOOK_2026';

        $sigVerified = false;
        $gatewayName = 'Bank Mandiri / QRIS Gateway';

        // A. Midtrans SHA-512: sha512(order_id + status_code + gross_amount + ServerKey)
        if ($midtransKey !== '' && !empty($input['signature_key']) && !empty($input['order_id'])) {
            $expectedMidtrans = hash('sha512', (string)$input['order_id'] . (string)($input['status_code'] ?? '') . (string)($input['gross_amount'] ?? '') . $midtransKey);
            if (hash_equals($expectedMidtrans, (string)$input['signature_key'])) {
                $sigVerified = true;
                $gatewayName = 'Midtrans QRIS';
            }
        }
        // B. Tripay HMAC-SHA256: hash_hmac('sha256', rawBody, privateKey)
        if (!$sigVerified && $tripayKey !== '' && !empty($_SERVER['HTTP_X_CALLBACK_SIGNATURE'])) {
            $expectedTripay = hash_hmac('sha256', $rawBody, $tripayKey);
            if (hash_equals($expectedTripay, (string)$_SERVER['HTTP_X_CALLBACK_SIGNATURE'])) {
                $sigVerified = true;
                $gatewayName = 'Tripay QRIS';
            }
        }
        // C. Duitku MD5: md5(merchantCode + amount + merchantOrderId + apiKey)
        if (!$sigVerified && $duitkuKey !== '' && !empty($input['signature']) && !empty($input['merchantOrderId'])) {
            $expectedDuitku = md5((string)($input['merchantCode'] ?? '') . (string)($input['amount'] ?? '') . (string)$input['merchantOrderId'] . $duitkuKey);
            if (hash_equals($expectedDuitku, (string)$input['signature'])) {
                $sigVerified = true;
                $gatewayName = 'Duitku QRIS';
            }
        }
        // D. Xendit x-callback-token
        if (!$sigVerified && $xenditToken !== '' && !empty($_SERVER['HTTP_X_CALLBACK_TOKEN'])) {
            if (hash_equals($xenditToken, (string)$_SERVER['HTTP_X_CALLBACK_TOKEN'])) {
                $sigVerified = true;
                $gatewayName = 'Xendit QRIS';
            }
        }
        // E. HMAC-SHA256 pada header X-Webhook-Signature / X-Signature, atau X-Webhook-Secret
        if (!$sigVerified && !empty($_SERVER['HTTP_X_WEBHOOK_SIGNATURE'])) {
            $expectedHmac = hash_hmac('sha256', $rawBody, $mandiriSecret);
            if (hash_equals($expectedHmac, (string)$_SERVER['HTTP_X_WEBHOOK_SIGNATURE'])) {
                $sigVerified = true;
            }
        }
        if (!$sigVerified) {
            $providedSecret = (string)($_SERVER['HTTP_X_WEBHOOK_SECRET'] ?? ($input['webhook_secret'] ?? ''));
            if ($providedSecret !== '' && hash_equals($mandiriSecret, $providedSecret)) {
                $sigVerified = true;
            }
        }

        if (!$sigVerified) {
            respond(401, ['success' => false, 'message' => 'Verifikasi cryptographic signature webhook gagal.']);
        }

        // 2. Validasi status resmi gateway: HANYA PAID / SETTLEMENT / CAPTURE(accept) yang boleh membuka langganan
        $rawStatus = strtoupper(trim((string)($input['transaction_status'] ?? $input['status'] ?? 'PAID')));
        $fraudStatus = strtolower(trim((string)($input['fraud_status'] ?? 'accept')));
        $isPaidEvent = in_array($rawStatus, ['PAID', 'SETTLEMENT', 'SETTLED', 'SUCCESS'], true)
            || ($rawStatus === 'CAPTURE' && $fraudStatus === 'accept');

        if (!$isPaidEvent) {
            respond(200, ['success' => true, 'ignored' => true, 'message' => "Event status '{$rawStatus}' diterima (belum PAID/SETTLEMENT, akses tetap terkunci)."]);
        }

        $invoiceNo = trim((string)($input['invoice_no'] ?? $input['order_id'] ?? $input['merchant_ref'] ?? $input['merchantOrderId'] ?? $input['external_id'] ?? ''));
        $paidAmount = (int)round((float)($input['amount_idr'] ?? $input['gross_amount'] ?? $input['amount'] ?? 0));
        $accountNo = trim((string)($input['bank_account'] ?? '185-00-0396800-2'));
        if ($accountNo !== '' && $accountNo !== '185-00-0396800-2') {
            respond(422, ['success' => false, 'message' => 'Nomor rekening tujuan tidak sesuai (harus 185-00-0396800-2).']);
        }

        $store = loadLocalStore();
        $verified = null;
        $alreadyPaid = false;

        foreach ($store['payments'] as &$p) {
            $matchesInvoice = ($invoiceNo !== '' && ($p['invoice_no'] ?? '') === $invoiceNo);
            $matchesAmount = ($invoiceNo === '' && $paidAmount > 0 && (int)($p['amount_idr'] ?? 0) === $paidAmount);
            if ($matchesInvoice || $matchesAmount) {
                $currentSt = strtolower((string)($p['status'] ?? 'pending'));
                // IDEMPOTENCY CHECK: Jika sudah paid/settlement, jangan proses ulang / jangan gandakan durasi!
                if (in_array($currentSt, ['paid', 'settlement', 'confirmed'], true)) {
                    $verified = $p;
                    $alreadyPaid = true;
                    break;
                }
                if ($currentSt === 'pending') {
                    if ($paidAmount > 0 && (int)($p['amount_idr'] ?? 0) > 0 && $paidAmount < (int)$p['amount_idr']) {
                        respond(422, ['success' => false, 'message' => 'Nominal pembayaran kurang dari nilai tagihan.']);
                    }
                    $p['status'] = 'paid';
                    $p['gateway_status'] = $rawStatus;
                    $p['paid_at'] = date('Y-m-d H:i:s');
                    $p['verified_by'] = $gatewayName;
                    $verified = $p;
                    break;
                }
            }
        }
        unset($p);

        if (!$verified) {
            respond(404, ['success' => false, 'message' => 'Tagihan yang cocok tidak ditemukan.']);
        }

        if ($alreadyPaid) {
            respond(200, [
                'success' => true,
                'idempotent' => true,
                'message' => 'Transaksi sudah lunas sebelumnya (idempotent, durasi langganan tidak digandakan).',
                'data' => $verified
            ]);
        }

        $now = time();
        $days = max(1, (int)($verified['duration_days'] ?? 30));
        foreach ($store['readers'] as &$r) {
            if (strtolower((string)$r['email']) === strtolower((string)$verified['user_email'])) {
                $currentExpTs = !empty($r['subscription_expires_at']) ? strtotime((string)$r['subscription_expires_at']) : 0;
                $baseTs = ($currentExpTs && $currentExpTs > $now) ? $currentExpTs : $now;
                $r['is_subscribed'] = true;
                $r['subscription_status'] = 'active';
                if (empty($r['subscription_started_at'])) $r['subscription_started_at'] = date('Y-m-d H:i:s', $now);
                $r['subscription_expires_at'] = date('Y-m-d H:i:s', $baseTs + ($days * 86400));
                $r['total_months_subscribed'] = (int)($r['total_months_subscribed'] ?? 0) + max(1, (int)round($days / 30));
                $r['last_renewed_at'] = date('Y-m-d H:i:s', $now);
                $r['updated_at'] = date('Y-m-d H:i:s', $now);
            }
        }
        unset($r);
        saveLocalStore($store);
        respond(200, ['success' => true, 'idempotent' => false, 'message' => 'Webhook terverifikasi & akses Premium otomatis terbuka.', 'data' => $verified]);
    }

    if ($method === 'GET' && $path === '/api/subscriptions/check') {
        $user = getAuthenticatedUser();
        $queryEmail = strtolower(trim((string)($_GET['email'] ?? '')));
        $targetEmail = strtolower(trim((string)($user['email'] ?? $queryEmail)));
        if (!$user && $targetEmail === '') {
            respond(200, ['success' => true, 'data' => ['is_subscribed' => false, 'status' => 'guest', 'subscription_status' => 'none']]);
        }

        $isSub = in_array($user['role'] ?? '', ['super_admin', 'admin', 'editor', 'reporter'], true);
        $status = $isSub ? 'active' : 'none';
        $fullName = $user['full_name'] ?? 'Pembaca';
        $expiresAt = null;
        $startedAt = null;
        $daysLeft = 0;
        $monthsCount = 0;
        $durationLabel = 'Belum berlangganan';
        $activeDevicesCount = 1;

        $store = loadLocalStore();
        $now = time();
        $deviceId = getClientDeviceId();
        $favIds = $store['saved_articles'][$targetEmail] ?? [];
        foreach ($store['readers'] as &$r) {
            if (strtolower($r['email']) === $targetEmail) {
                $devCheck = enforceMaxThreeDevices($r, $deviceId);
                if (!$devCheck['allowed']) {
                    saveLocalStore($store);
                    respond(403, [
                        'success' => false,
                        'device_limit_exceeded' => true,
                        'max_devices_reached' => true,
                        'max_devices' => 3,
                        'active_devices_count' => $devCheck['count'],
                        'message' => 'Batas perangkat Pelanggan tercapai! 1 Akun Pelanggan yang membayar hanya bisa digunakan maksimal di 3 Device secara bersamaan. Silakan keluar (logout) dari salah satu perangkat Anda terlebih dahulu.'
                    ]);
                }
                $activeDevicesCount = $devCheck['count'];
                $fullName = $r['full_name'] ?? $fullName;
                $isSub = (bool)($r['is_subscribed'] ?? false);
                $rawStatus = $r['subscription_status'] ?? ($isSub ? 'active' : 'none');
                $status = ($rawStatus === 'pending_verification') ? 'pending' : $rawStatus;
                $expiresAt = $r['subscription_expires_at'] ?? null;
                $startedAt = $r['subscription_started_at'] ?? null;
                $monthsCount = (int)($r['total_months_subscribed'] ?? 0);
                $favIds = $store['saved_articles'][$targetEmail] ?? ($r['favorites'] ?? []);
                $favIds = array_values(array_unique(array_map('intval', is_array($favIds) ? $favIds : [])));
                $r['favorites'] = $favIds;
                $store['saved_articles'][$targetEmail] = $favIds;
                if ($expiresAt) {
                    $expTs = strtotime((string)$expiresAt);
                    if ($expTs && $expTs > $now) {
                        $daysLeft = (int)ceil(($expTs - $now) / 86400);
                    }
                }
                $durationLabel = formatSubscriptionDuration($startedAt, $monthsCount);
                saveLocalStore($store);
                break;
            }
        }
        unset($r);

        respond(200, [
            'success' => true,
            'data' => [
                'is_subscribed' => $isSub,
                'subscription_status' => $status,
                'full_name' => $fullName,
                'email' => $targetEmail,
                'started_at' => $startedAt,
                'expires_at' => $expiresAt,
                'days_remaining' => $daysLeft,
                'total_months_subscribed' => $monthsCount,
                'duration_label' => $durationLabel,
                'duration_text' => $durationLabel,
                'active_devices_count' => $activeDevicesCount,
                'device_count' => $activeDevicesCount,
                'max_devices' => 3,
                'favorites' => array_values(array_unique(array_map('intval', is_array($favIds) ? $favIds : [])))
            ]
        ]);
    }

    /* ------------------------------------------------------------
     * ARTICLES: LIST, DETAIL, CREATE, UPDATE, DELETE
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/articles') {
        $limit  = min(100, max(1, (int) ($_GET['limit'] ?? $_GET['per_page'] ?? 20)));
        $page   = max(1, (int) ($_GET['page'] ?? 1));
        $offset = isset($_GET['offset']) ? max(0, (int) $_GET['offset']) : (($page - 1) * $limit);
        $cat    = strtolower(trim((string) ($_GET['category'] ?? '')));
        $search = strtolower(trim((string) ($_GET['q'] ?? '')));
        $author = strtolower(trim((string) ($_GET['author'] ?? '')));

        $store = loadLocalStore();
        $staffRoleMap = [];
        foreach ($store['staff'] as $st) {
            $staffRoleMap[strtolower($st['full_name'])] = $st['position'];
        }

        $all = array_map(function (array $a) use ($staffRoleMap) {
            $authorName = $a['author_name'] ?? 'Wiwid Arif';
            $a['author_role'] = $a['author_role'] ?? ($staffRoleMap[strtolower($authorName)] ?? 'Wartawan');
            $a['font_family'] = $a['font_family'] ?? 'default';
            // Normalisasi field kategori, ringkasan, dan cover agar seragam antara portal-web, admin-web, dan Flutter mobile
            $catLabel = $a['category_name'] ?? $a['category'] ?? 'Berita';
            $a['category_name'] = $catLabel;
            $a['category'] = $a['category'] ?? $catLabel;
            if (empty($a['category_slug'])) {
                $a['category_slug'] = strtolower(trim(preg_replace('/[^a-z0-9]+/i', '-', $catLabel), '-'));
            }
            if (empty($a['cover_url']) && !empty($a['cover_image'])) {
                $a['cover_url'] = $a['cover_image'];
            } elseif (empty($a['cover_image']) && !empty($a['cover_url'])) {
                $a['cover_image'] = $a['cover_url'];
            }
            if (empty($a['excerpt']) && !empty($a['summary'])) {
                $a['excerpt'] = $a['summary'];
            } elseif (empty($a['summary']) && !empty($a['excerpt'])) {
                $a['summary'] = $a['excerpt'];
            }
            if (empty($a['pdf_url'])) {
                $a['pdf_url'] = '/api/download-pdf?type=article&id=' . $a['id'];
            }
            return $a;
        }, $store['articles']);

        // Urutkan artikel terbaru di posisi paling atas (ID terbesar lebih dulu)
        usort($all, fn($a, $b) => ((int)($b['id'] ?? 0)) <=> ((int)($a['id'] ?? 0)));

        if ($cat !== '' && $cat !== 'semua' && $cat !== 'baru diupload') {
            $catSlug = strtolower(trim(preg_replace('/[^a-z0-9]+/i', '-', $cat), '-'));
            $all = array_values(array_filter($all, function ($a) use ($cat, $catSlug) {
                $aSlug = strtolower((string)($a['category_slug'] ?? ''));
                $aName = strtolower((string)($a['category_name'] ?? ''));
                $aCat  = strtolower((string)($a['category'] ?? ''));
                return $aSlug === $cat
                    || $aSlug === $catSlug
                    || str_contains($aName, $cat)
                    || str_contains($aCat, $cat)
                    || ($aName !== '' && str_contains($cat, $aName))
                    || ($aCat !== '' && str_contains($cat, $aCat));
            }));
        }
        if ($search !== '') {
            $all = array_values(array_filter($all, function ($a) use ($search) {
                return str_contains(strtolower($a['title'] ?? ''), $search)
                    || str_contains(strtolower($a['excerpt'] ?? ''), $search)
                    || str_contains(strtolower($a['summary'] ?? ''), $search)
                    || str_contains(strtolower($a['category_name'] ?? ''), $search)
                    || str_contains(strtolower($a['author_name'] ?? ''), $search);
            }));
        }
        if ($author !== '') {
            $all = array_values(array_filter($all, function ($a) use ($author) {
                return str_contains(strtolower($a['author_name'] ?? ''), $author);
            }));
        }

        respond(200, [
            'success' => true,
            'data' => array_slice($all, $offset, $limit),
            'total' => count($all),
            'page' => $page,
            'limit' => $limit,
            'offset' => $offset
        ]);
    }

    if ($method === 'GET' && preg_match('#^/api/articles/([^/]+)$#', $path, $artMatch)) {
        $identifier = $artMatch[1];
        $store = loadLocalStore();
        $article = null;

        $staffRoleMap = [];
        foreach ($store['staff'] as $st) {
            $staffRoleMap[strtolower($st['full_name'])] = $st['position'];
        }

        foreach ($store['articles'] as &$item) {
            if ((string)$item['id'] === (string)$identifier || ($item['slug'] ?? '') === $identifier) {
                $item['views_count'] = (int)($item['views_count'] ?? 0) + 1;
                $article = $item;
                break;
            }
        }
        unset($item);

        if (!$article) {
            respond(404, ['success' => false, 'message' => 'Artikel tidak ditemukan.']);
        }

        // Real-time reader tracking on article open
        $devId = getClientDeviceId();
        $store['analytics']['total_views'] = (int)($store['analytics']['total_views'] ?? 0) + 1;
        $store['analytics']['unique_visitors'][$devId] = [
            'device_id' => $devId,
            'email' => 'Pembaca',
            'last_seen_at' => date('Y-m-d H:i:s'),
            'last_article_title' => $article['title']
        ];
        saveLocalStore($store);

        $authorName = $article['author_name'] ?? 'Wiwid Arif';
        $article['author_role'] = $article['author_role'] ?? ($staffRoleMap[strtolower($authorName)] ?? 'Wartawan');
        $article['font_family'] = $article['font_family'] ?? 'default';
        if (empty($article['pdf_url'])) {
            $article['pdf_url'] = '/api/download-pdf?type=article&id=' . $article['id'];
        }
        $article['paywall_locked'] = false;

        respond(200, ['success' => true, 'data' => $article]);
    }

    if ($method === 'POST' && $path === '/api/articles') {
        $user = SupabaseAuth::requireRole(['super_admin', 'admin', 'editor', 'reporter']);
        $input = getJsonInput();
        $store = loadLocalStore();

        $action = strtolower((string)($input['action'] ?? $input['_method'] ?? ''));
        if ($action === 'delete') {
            $artId = (int)($input['id'] ?? 0);
            $removed = null;
            $remaining = [];
            foreach ($store['articles'] as $a) {
                if ((int)$a['id'] === $artId) {
                    $removed = $a;
                } else {
                    $remaining[] = $a;
                }
            }
            if (!$removed) {
                respond(404, ['success' => false, 'message' => 'Artikel tidak ditemukan.']);
            }
            $store['articles'] = $remaining;
            $trashEntry = moveToTrash($store, 'articles', 'Berita & Liputan', $removed, 'title');
            saveLocalStore($store);
            respond(200, ['success' => true, 'message' => 'Berita dipindahkan ke Sampah Daur Ulang (30 Hari).', 'trash' => $trashEntry]);
        }

        if (($action === 'edit' || $action === 'update') && !empty($input['id'])) {
            $artId = (int)$input['id'];
            $updated = null;
            $allowedFonts = ['inter-v', 'default', 'arial', 'times-new-roman'];
            foreach ($store['articles'] as &$a) {
                if ((int)$a['id'] === $artId) {
                    if (!empty($input['title'])) $a['title'] = trim((string)$input['title']);
                    if (!empty($input['content'])) {
                        $cText = trim((string)$input['content']);
                        if (!str_contains($cText, '<p>')) {
                            $paragraphs = array_filter(array_map('trim', preg_split("/\r?\n/", $cText)));
                            $cText = '<p>' . implode('</p><p>', $paragraphs) . '</p>';
                        }
                        $a['content'] = $cText;
                    }
                    if (!empty($input['excerpt'])) {
                        $a['excerpt'] = trim((string)$input['excerpt']);
                    }
                    if (!empty($input['category_id'])) {
                        $a['category_id'] = (int)$input['category_id'];
                    }
                    if (isset($input['cover_url'])) $a['cover_url'] = trim((string)$input['cover_url']);
                    if (isset($input['cover_caption'])) $a['cover_caption'] = trim((string)$input['cover_caption']);
                    elseif (isset($input['caption'])) $a['cover_caption'] = trim((string)$input['caption']);
                    if (isset($input['pdf_url'])) $a['pdf_url'] = trim((string)$input['pdf_url']);
                    if (isset($input['is_premium'])) $a['is_premium'] = filter_var($input['is_premium'], FILTER_VALIDATE_BOOLEAN);
                    if (!empty($input['status'])) $a['status'] = trim((string)$input['status']);
                    if (!empty($input['font_family']) && in_array($input['font_family'], $allowedFonts, true)) {
                        $a['font_family'] = $input['font_family'];
                    }
                    $updated = $a;
                    break;
                }
            }
            unset($a);
            if ($updated) {
                saveLocalStore($store);
                respond(200, ['success' => true, 'message' => 'Artikel berhasil diperbarui.', 'data' => $updated]);
            }
        }

        $title      = trim((string)($input['title'] ?? ''));
        $content    = trim((string)($input['content'] ?? ''));
        $excerpt    = trim((string)($input['excerpt'] ?? ''));
        $categoryId = !empty($input['category_id']) ? (int)$input['category_id'] : 1;
        $coverUrl   = trim((string)($input['cover_url'] ?? ''));
        $pdfUrl     = trim((string)($input['pdf_url'] ?? ''));
        $isPremium  = filter_var($input['is_premium'] ?? false, FILTER_VALIDATE_BOOLEAN);
        $status     = in_array($input['status'] ?? '', ['draft', 'published'], true) ? $input['status'] : 'published';
        $authorName = !empty($input['author_name']) ? trim((string)$input['author_name']) : ($user['full_name'] ?? 'Wiwid Arif');
        $allowedFonts = ['inter-v', 'default', 'arial', 'times-new-roman'];
        $fontFamily = in_array($input['font_family'] ?? '', $allowedFonts, true) ? $input['font_family'] : 'default';

        if ($title === '') {
            respond(422, ['success' => false, 'message' => 'Judul berita wajib diisi.']);
        }

        // Resolve category name & slug
        $catName = 'Nasional';
        $catSlug = 'nasional';
        foreach ($store['categories'] as $c) {
            if ((int)$c['id'] === $categoryId) {
                $catName = $c['name'];
                $catSlug = $c['slug'];
                break;
            }
        }

        // Resolve author role from the 14 staff
        $authorRole = $input['author_role'] ?? '';
        foreach ($store['staff'] as $st) {
            if (strtolower($st['full_name']) === strtolower($authorName)) {
                $authorName = $st['full_name'];
                $authorRole = $st['position'];
                break;
            }
        }
        if ($authorRole === '') {
            $authorRole = $user['position'] ?? 'Wartawan';
        }

        $maxId = 0;
        foreach ($store['articles'] as $a) {
            if ((int)$a['id'] > $maxId) $maxId = (int)$a['id'];
        }
        $newId = $maxId + 1;
        $slug = strtolower(trim(preg_replace('/[^A-Za-z0-9-]+/', '-', $title), '-')) . '-' . $newId;
        if ($excerpt === '') {
            $excerpt = mb_substr(strip_tags($content), 0, 160);
        }
        if (!str_contains($content, '<p>')) {
            $paragraphs = array_filter(array_map('trim', preg_split("/\r?\n/", $content)));
            $content = '<p>' . implode('</p><p>', $paragraphs) . '</p>';
        }

        $newArticle = [
            'id' => $newId,
            'category_id' => $categoryId,
            'category_name' => $catName,
            'category_slug' => $catSlug,
            'title' => $title,
            'slug' => $slug,
            'excerpt' => $excerpt,
            'content' => $content,
            'cover_url' => $coverUrl ?: 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=800',
            'cover_caption' => trim((string)($input['cover_caption'] ?? $input['caption'] ?? '')),
            'pdf_url' => $pdfUrl,
            'author_name' => $authorName,
            'author_role' => $authorRole,
            'font_family' => $fontFamily,
            'views_count' => 0,
            'is_premium' => $isPremium,
            'is_epaper' => !empty($input['is_epaper']),
            'fact_status' => trim((string)($input['fact_status'] ?? '')),
            'status' => $status,
            'published_at' => date('Y-m-d H:i:sP'),
            'created_at' => date('Y-m-d H:i:sP')
        ];

        array_unshift($store['articles'], $newArticle);
        saveLocalStore($store);

        respond(201, [
            'success' => true,
            'message' => "Berita berhasil diterbitkan oleh {$authorName} ({$authorRole}) lengkap dengan Majalah Flip & PDF!",
            'data' => $newArticle
        ]);
    }

    if ($method === 'PUT' && preg_match('#^/api/articles/([0-9]+)$#', $path, $artUpMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor', 'reporter']);
        $artId = (int)$artUpMatch[1];
        $input = getJsonInput();
        $store = loadLocalStore();
        $updated = null;

        $catMap = [];
        foreach ($store['categories'] as $c) {
            $catMap[(int)$c['id']] = $c;
        }
        $staffRoleMap = [];
        foreach ($store['staff'] as $st) {
            $staffRoleMap[strtolower($st['full_name'])] = $st['position'];
        }
        $allowedFonts = ['inter-v', 'default', 'arial', 'times-new-roman'];

        foreach ($store['articles'] as &$a) {
            if ((int)$a['id'] === $artId) {
                if (!empty($input['title'])) $a['title'] = trim((string)$input['title']);
                if (!empty($input['content'])) {
                    $cText = trim((string)$input['content']);
                    if (!str_contains($cText, '<p>')) {
                        $paragraphs = array_filter(array_map('trim', preg_split("/\r?\n/", $cText)));
                        $cText = '<p>' . implode('</p><p>', $paragraphs) . '</p>';
                    }
                    $a['content'] = $cText;
                }
                if (!empty($input['excerpt'])) {
                    $a['excerpt'] = trim((string)$input['excerpt']);
                } elseif (!empty($input['content'])) {
                    $a['excerpt'] = mb_substr(strip_tags($a['content']), 0, 160);
                }
                if (!empty($input['category_id'])) {
                    $cid = (int)$input['category_id'];
                    $a['category_id'] = $cid;
                    if (isset($catMap[$cid])) {
                        $a['category_name'] = $catMap[$cid]['name'];
                        $a['category_slug'] = $catMap[$cid]['slug'];
                    }
                }
                if (array_key_exists('cover_url', $input) && trim((string)$input['cover_url']) !== '') {
                    $a['cover_url'] = trim((string)$input['cover_url']);
                }
                if (array_key_exists('pdf_url', $input)) {
                    $a['pdf_url'] = trim((string)$input['pdf_url']);
                }
                if (isset($input['is_premium'])) {
                    $a['is_premium'] = filter_var($input['is_premium'], FILTER_VALIDATE_BOOLEAN);
                }
                if (!empty($input['status'])) {
                    $a['status'] = trim((string)$input['status']);
                }
                if (!empty($input['author_name'])) {
                    $a['author_name'] = trim((string)$input['author_name']);
                    $a['author_role'] = $staffRoleMap[strtolower($a['author_name'])] ?? ($a['author_role'] ?? 'Wartawan');
                }
                if (!empty($input['font_family']) && in_array($input['font_family'], $allowedFonts, true)) {
                    $a['font_family'] = $input['font_family'];
                }
                if (isset($input['is_epaper'])) {
                    $a['is_epaper'] = filter_var($input['is_epaper'], FILTER_VALIDATE_BOOLEAN);
                }
                if (isset($input['fact_status'])) {
                    $a['fact_status'] = trim((string)$input['fact_status']);
                }
                $updated = $a;
                break;
            }
        }
        unset($a);

        if (!$updated) {
            respond(404, ['success' => false, 'message' => 'Artikel tidak ditemukan.']);
        }

        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Artikel berhasil diperbarui.', 'data' => $updated]);
    }

    if ($method === 'DELETE' && preg_match('#^/api/articles/([0-9]+)$#', $path, $delMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $artId = (int)$delMatch[1];
        $store = loadLocalStore();
        $removed = null;
        $remaining = [];
        foreach ($store['articles'] as $a) {
            if ((int)$a['id'] === $artId) {
                $removed = $a;
            } else {
                $remaining[] = $a;
            }
        }
        if (!$removed) {
            respond(404, ['success' => false, 'message' => 'Artikel tidak ditemukan.']);
        }
        $store['articles'] = $remaining;
        $trashEntry = moveToTrash($store, 'articles', 'Berita & Liputan', $removed, 'title');
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Berita dipindahkan ke Sampah Daur Ulang (30 Hari).', 'trash' => $trashEntry]);
    }

    /* ------------------------------------------------------------
     * CATEGORIES LIST, CREATE, UPDATE, DELETE (WITH 30-DAY TRASH)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/categories') {
        $store = loadLocalStore();
        $counts = [];
        foreach ($store['articles'] as $a) {
            $slug = strtolower($a['category_slug'] ?? '');
            $counts[$slug] = ($counts[$slug] ?? 0) + 1;
        }
        $cats = array_map(function (array $c) use ($counts) {
            $c['article_count'] = $counts[strtolower($c['slug'])] ?? 0;
            return $c;
        }, $store['categories']);
        respond(200, ['success' => true, 'data' => $cats]);
    }

    if ($method === 'POST' && $path === '/api/categories') {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $input = getJsonInput();
        $name = trim((string)($input['name'] ?? ''));
        $desc = trim((string)($input['description'] ?? ''));
        if ($name === '') {
            respond(422, ['success' => false, 'message' => 'Nama kategori wajib diisi.']);
        }
        $store = loadLocalStore();
        $maxId = 0;
        foreach ($store['categories'] as $c) {
            if ((int)$c['id'] > $maxId) $maxId = (int)$c['id'];
        }
        $newId = $maxId + 1;
        $slug = strtolower(trim(preg_replace('/[^A-Za-z0-9-]+/', '-', $name), '-'));
        $newCat = [
            'id' => $newId,
            'name' => $name,
            'slug' => $slug ?: ('kategori-' . $newId),
            'description' => $desc ?: ('Berita seputar ' . $name)
        ];
        $store['categories'][] = $newCat;
        saveLocalStore($store);
        respond(201, ['success' => true, 'message' => 'Kategori baru berhasil ditambahkan.', 'data' => $newCat]);
    }

    if ($method === 'PUT' && preg_match('#^/api/categories/([0-9]+)$#', $path, $catUpdMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $catId = (int)$catUpdMatch[1];
        $input = getJsonInput();
        $name = trim((string)($input['name'] ?? ''));
        $desc = trim((string)($input['description'] ?? ''));
        if ($name === '') {
            respond(422, ['success' => false, 'message' => 'Nama kategori wajib diisi.']);
        }
        $store = loadLocalStore();
        $updatedCat = null;
        $oldSlug = null;
        foreach ($store['categories'] as &$c) {
            if ((int)$c['id'] === $catId) {
                $oldSlug = $c['slug'];
                $c['name'] = $name;
                $c['slug'] = strtolower(trim(preg_replace('/[^A-Za-z0-9-]+/', '-', $name), '-')) ?: $c['slug'];
                $c['description'] = $desc !== '' ? $desc : ('Berita seputar ' . $name);
                $updatedCat = $c;
                break;
            }
        }
        unset($c);
        if (!$updatedCat) {
            respond(404, ['success' => false, 'message' => 'Kategori tidak ditemukan.']);
        }
        // Keep article category names & slugs synchronized
        foreach ($store['articles'] as &$art) {
            if ((int)($art['category_id'] ?? 0) === $catId || ($oldSlug && strtolower($art['category_slug'] ?? '') === strtolower($oldSlug))) {
                $art['category_id'] = $catId;
                $art['category_name'] = $updatedCat['name'];
                $art['category_slug'] = $updatedCat['slug'];
            }
        }
        unset($art);
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Kategori berhasil diperbarui.', 'data' => $updatedCat]);
    }

    if ($method === 'DELETE' && preg_match('#^/api/categories/([0-9]+)$#', $path, $catDelMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $catId = (int)$catDelMatch[1];
        $store = loadLocalStore();
        $removed = null;
        $remaining = [];
        foreach ($store['categories'] as $c) {
            if ((int)$c['id'] === $catId) {
                $removed = $c;
            } else {
                $remaining[] = $c;
            }
        }
        if (!$removed) {
            respond(404, ['success' => false, 'message' => 'Kategori tidak ditemukan.']);
        }
        $store['categories'] = $remaining;
        $trashEntry = moveToTrash($store, 'categories', 'Kategori Berita', $removed, 'name');
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Kategori dipindahkan ke Sampah Daur Ulang (30 Hari).', 'trash' => $trashEntry]);
    }

    /* ------------------------------------------------------------
     * COMPANY PROFILE RESMI (PT. WAHANA SEMESTA MAGELANG - GRUP JAWA POS)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && $path === '/api/company-profile') {
        $store = loadLocalStore();
        respond(200, ['success' => true, 'data' => $store['company_profile'] ?? getOfficialCompanyProfile()]);
    }

    /* ------------------------------------------------------------
     * SOCIAL MEDIA FOOTER LINKS (PUBLIC GET + ADMIN FULL CRUD)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && ($path === '/api/social-links' || $path === '/api/admin/social-links')) {
        $store = loadLocalStore();
        $list = $store['social_links'] ?? getDefaultSocialLinks();
        usort($list, fn($a, $b) => ((int)($a['sort_order'] ?? 0)) <=> ((int)($b['sort_order'] ?? 0)));
        if ($path === '/api/social-links') {
            $list = array_values(array_filter($list, fn($s) => !isset($s['is_active']) || !empty($s['is_active'])));
        }
        respond(200, ['success' => true, 'data' => $list]);
    }

    if ($method === 'POST' && ($path === '/api/admin/social-links' || $path === '/api/social-links')) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $input = getJsonInput();
        $platform = strtolower(trim((string)($input['platform'] ?? 'instagram')));
        $label = trim((string)($input['label'] ?? ucfirst($platform)));
        $url = trim((string)($input['url'] ?? ''));
        if ($url === '' || !preg_match('#^https?://#i', $url)) {
            respond(422, ['success' => false, 'message' => 'URL sosial media wajib diawali http:// atau https://']);
        }
        $store = loadLocalStore();
        $maxId = 0;
        foreach ($store['social_links'] as $s) {
            if ((int)($s['id'] ?? 0) > $maxId) $maxId = (int)$s['id'];
        }
        $newItem = [
            'id' => $maxId + 1,
            'platform' => $platform,
            'label' => $label ?: ucfirst($platform),
            'icon_class' => trim((string)($input['icon_class'] ?? '')) ?: resolveSocialIconClass($platform),
            'url' => $url,
            'is_active' => isset($input['is_active']) ? filter_var($input['is_active'], FILTER_VALIDATE_BOOLEAN) : true,
            'sort_order' => (int)($input['sort_order'] ?? (count($store['social_links']) + 1)),
            'created_at' => date('Y-m-d H:i:s'),
        ];
        $store['social_links'][] = $newItem;
        saveLocalStore($store);
        respond(201, ['success' => true, 'message' => 'Tautan sosial media berhasil ditambahkan.', 'data' => $newItem]);
    }

    if ($method === 'PUT' && (preg_match('#^/api/admin/social-links/([0-9]+)$#', $path, $socM) || preg_match('#^/api/social-links/([0-9]+)$#', $path, $socM))) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $socId = (int)$socM[1];
        $input = getJsonInput();
        $store = loadLocalStore();
        $updated = null;
        foreach ($store['social_links'] as &$s) {
            if ((int)($s['id'] ?? 0) === $socId) {
                if (!empty($input['platform'])) {
                    $s['platform'] = strtolower(trim((string)$input['platform']));
                    $s['icon_class'] = resolveSocialIconClass($s['platform']);
                }
                if (!empty($input['label'])) $s['label'] = trim((string)$input['label']);
                if (!empty($input['url'])) {
                    $u = trim((string)$input['url']);
                    if (!preg_match('#^https?://#i', $u)) {
                        respond(422, ['success' => false, 'message' => 'URL sosial media wajib diawali http:// atau https://']);
                    }
                    $s['url'] = $u;
                }
                if (isset($input['is_active'])) $s['is_active'] = filter_var($input['is_active'], FILTER_VALIDATE_BOOLEAN);
                if (isset($input['sort_order'])) $s['sort_order'] = (int)$input['sort_order'];
                $s['updated_at'] = date('Y-m-d H:i:s');
                $updated = $s;
                break;
            }
        }
        unset($s);
        if (!$updated) respond(404, ['success' => false, 'message' => 'Sosial media tidak ditemukan.']);
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Sosial media berhasil diperbarui.', 'data' => $updated]);
    }

    if ($method === 'DELETE' && (preg_match('#^/api/admin/social-links/([0-9]+)$#', $path, $socDelM) || preg_match('#^/api/social-links/([0-9]+)$#', $path, $socDelM))) {
        SupabaseAuth::requireRole(['super_admin', 'admin']);
        $socId = (int)$socDelM[1];
        $store = loadLocalStore();
        $before = count($store['social_links']);
        $store['social_links'] = array_values(array_filter($store['social_links'], fn($s) => (int)($s['id'] ?? 0) !== $socId));
        if (count($store['social_links']) === $before) {
            respond(404, ['success' => false, 'message' => 'Sosial media tidak ditemukan.']);
        }
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Sosial media berhasil dihapus.']);
    }

    /* ------------------------------------------------------------
     * MODE BACA (BANK ARTIKEL + SHARE LINK + PAYWALL WAJIB LANGGANAN)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && ($path === '/api/reading-mode' || $path === '/api/admin/reading-mode')) {
        $store = loadLocalStore();
        $list = $store['reading_mode_articles'] ?? [];
        $isAdminPath = ($path === '/api/admin/reading-mode');
        $pubFilter = isset($_GET['publication_id']) && $_GET['publication_id'] !== '' ? (int)$_GET['publication_id'] : -1;
        $slugFilter = trim((string)($_GET['slug'] ?? ''));

        // Cek hak akses pembaca/langganan untuk paywall server-side
        $authUser = getAuthenticatedUser();
        $hasFullAccess = false;
        if ($authUser !== null) {
            $role = strtolower((string)($authUser['role'] ?? 'reader'));
            if (in_array($role, ['super_admin', 'superadmin', 'admin', 'editor', 'reporter', 'subscriber'], true) || !empty($authUser['is_subscribed'])) {
                $hasFullAccess = true;
            } else {
                $uEmail = strtolower(trim((string)($authUser['email'] ?? '')));
                foreach (($store['readers'] ?? []) as $rd) {
                    if ($uEmail !== '' && strtolower(trim((string)($rd['email'] ?? ''))) === $uEmail) {
                        if (!empty($rd['is_subscribed']) || ($rd['subscription_status'] ?? '') === 'active') {
                            $hasFullAccess = true;
                        }
                        break;
                    }
                }
            }
        }

        $applyPaywall = static function (array $item) use ($hasFullAccess, $isAdminPath): array {
            $isPremium = array_key_exists('is_premium', $item) ? (bool)$item['is_premium'] : true;
            $item['is_premium'] = $isPremium;
            if (!$isAdminPath && $isPremium && !$hasFullAccess) {
                $item['is_locked'] = true;
                $item['content'] = '';
            } else {
                $item['is_locked'] = false;
            }
            return $item;
        };

        if ($slugFilter !== '') {
            $matched = null;
            foreach ($list as $item) {
                if (($item['share_slug'] ?? '') === $slugFilter || (string)($item['id'] ?? '') === $slugFilter) {
                    $matched = $item;
                    break;
                }
            }
            if (!$matched) {
                foreach (($store['articles'] ?? []) as $art) {
                    if (($art['reading_mode_slug'] ?? '') === $slugFilter || ($art['slug'] ?? '') === $slugFilter || ('artikel-' . ($art['id'] ?? '')) === $slugFilter) {
                        $matched = [
                            'id' => (int)$art['id'],
                            'article_id' => (int)$art['id'],
                            'publication_id' => (int)($art['publication_id'] ?? 0),
                            'title' => $art['title'] ?? '',
                            'description' => $art['description'] ?? $art['excerpt'] ?? '',
                            'content' => $art['content'] ?? '',
                            'cover_image' => $art['cover_image'] ?? $art['cover_url'] ?? '',
                            'cover_caption' => $art['cover_caption'] ?? '',
                            'cover_credit' => $art['cover_credit'] ?? '',
                            'cover_source' => $art['cover_source'] ?? '',
                            'reporter_name' => $art['reporter_name'] ?? $art['author_name'] ?? '',
                            'editor_name' => $art['editor_name'] ?? 'Redaksi Magelang Ekspres',
                            'published_at' => $art['published_at'] ?? '',
                            'is_premium' => array_key_exists('is_premium', $art) ? (bool)$art['is_premium'] : true,
                            'status' => $art['status'] ?? 'published',
                            'share_slug' => $art['reading_mode_slug'] ?? $art['slug'] ?? $slugFilter,
                        ];
                        break;
                    }
                }
            }
            if (!$matched) respond(404, ['success' => false, 'message' => 'Artikel Mode Baca tidak ditemukan.']);
            respond(200, ['success' => true, 'data' => $applyPaywall($matched)]);
        }

        // Pada admin atau ?all=1, tampilkan seluruh bank artikel Mode Baca (termasuk yang belum ditempel ke PDF koran)
        if ($isAdminPath || !empty($_GET['all'])) {
            if ($pubFilter >= 0) {
                $list = array_values(array_filter($list, fn($i) => (int)($i['publication_id'] ?? 0) === $pubFilter));
            }
            usort($list, fn($a, $b) => ((int)($b['id'] ?? 0)) <=> ((int)($a['id'] ?? 0)));
            respond(200, ['success' => true, 'data' => $list]);
        }

        // Filter publik: hanya artikel published
        $list = array_values(array_filter($list, fn($i) => ($i['status'] ?? 'published') !== 'draft'));
        $pageFilter = isset($_GET['page']) && $_GET['page'] !== '' ? (int)$_GET['page'] : (isset($_GET['page_number']) && $_GET['page_number'] !== '' ? (int)$_GET['page_number'] : 0);

        if ($pubFilter > 0) {
            $filtered = array_values(array_filter($list, fn($i) => (int)($i['publication_id'] ?? 0) === $pubFilter));
            if ($pageFilter > 0) {
                $filteredPage = array_values(array_filter($filtered, fn($i) => (int)($i['page_number'] ?? 1) === $pageFilter));
                if (!empty($filteredPage)) {
                    usort($filteredPage, fn($a, $b) => ((int)($a['slot_order'] ?? 0)) <=> ((int)($b['slot_order'] ?? 0)));
                    respond(200, ['success' => true, 'data' => array_map($applyPaywall, $filteredPage)]);
                }
            }
            usort($filtered, fn($a, $b) => ((int)($a['slot_order'] ?? 0)) <=> ((int)($b['slot_order'] ?? 0)));
            respond(200, ['success' => true, 'data' => array_map($applyPaywall, array_slice($filtered, 0, 100))]);
        }

        usort($list, fn($a, $b) => ((int)($b['id'] ?? 0)) <=> ((int)($a['id'] ?? 0)));
        respond(200, ['success' => true, 'data' => array_map($applyPaywall, $list)]);
    }

    if ($method === 'POST' && ($path === '/api/admin/reading-mode' || $path === '/api/reading-mode')) {
        SupabaseAuth::requireRole(['super_admin', 'superadmin', 'admin', 'editor', 'reporter']);
        $input = getJsonInput();
        $pubId = max(0, (int)($input['publication_id'] ?? 0));
        $slot = max(1, (int)($input['slot_order'] ?? 1));
        $title = mb_substr(trim((string)($input['title'] ?? '')), 0, 110);
        $description = mb_substr(trim((string)($input['description'] ?? $input['excerpt'] ?? '')), 0, 160);
        $rawContent = trim((string)($input['content'] ?? ''));
        $content = sanitizeRichHtml($rawContent);
        $coverImg = trim((string)($input['cover_image'] ?? $input['cover_url'] ?? ''));
        $coverCaption = trim((string)($input['cover_caption'] ?? ''));
        $coverCredit = trim((string)($input['cover_credit'] ?? ''));
        $coverSource = trim((string)($input['cover_source'] ?? ''));
        $reporterName = trim((string)($input['reporter_name'] ?? ''));
        $editorName = trim((string)($input['editor_name'] ?? 'Redaksi Magelang Ekspres')) ?: 'Redaksi Magelang Ekspres';
        $author = $reporterName !== '' ? $reporterName : (trim((string)($input['author_name'] ?? '')) ?: $editorName);
        $pageNum = max(1, min(8, (int)($input['page_number'] ?? 1)));
        $publishedAt = trim((string)($input['published_at'] ?? '')) ?: date('Y-m-d H:i:s');
        $isPremium = array_key_exists('is_premium', $input) ? filter_var($input['is_premium'], FILTER_VALIDATE_BOOLEAN) : true;
        $isHeadline = filter_var($input['is_headline'] ?? false, FILTER_VALIDATE_BOOLEAN);
        $status = in_array(strtolower(trim((string)($input['status'] ?? 'published'))), ['draft', 'published'], true)
            ? strtolower(trim((string)($input['status'] ?? 'published')))
            : 'published';
        $syncNews = isset($input['sync_to_news']) ? filter_var($input['sync_to_news'], FILTER_VALIDATE_BOOLEAN) : true;

        if ($title === '' || trim(strip_tags($content)) === '') {
            respond(422, ['success' => false, 'message' => 'Judul artikel dan isi berita Mode Baca wajib diisi.']);
        }

        $store = loadLocalStore();
        $pubTitle = $pubId > 0 ? ('Edisi #' . $pubId) : 'Bank Mode Baca (Belum Ditempel ke PDF Koran)';
        if ($pubId > 0) {
            foreach ($store['publications'] as $p) {
                if ((int)($p['id'] ?? 0) === $pubId) { $pubTitle = (string)$p['title']; break; }
            }
        }

        $maxId = 0;
        foreach ($store['reading_mode_articles'] as $rm) {
            if ((int)($rm['id'] ?? 0) > $maxId) $maxId = (int)$rm['id'];
        }

        $slugBase = strtolower(trim(preg_replace('/[^a-z0-9]+/i', '-', $title), '-'));
        $plainText = trim(preg_replace('/\s+/', ' ', strip_tags($content)));
        if ($description === '') {
            $description = mb_substr($plainText, 0, 160);
        }
        $formattedContent = (preg_match('/<(p|h2|div|ul|ol|figure)\b/i', $content))
            ? $content
            : ('<p>' . nl2br(htmlspecialchars($content, ENT_QUOTES, 'UTF-8')) . '</p>');

        $newId = $maxId + 1;
        $rmItem = [
            'id' => $newId,
            'publication_id' => $pubId,
            'publication_title' => $pubTitle,
            'article_id' => null,
            'slot_order' => $slot,
            'page_number' => $pageNum,
            'category_name' => 'Mode Baca',
            'title' => $title,
            'description' => $description,
            'share_slug' => 'baca-' . ($slugBase !== '' ? substr($slugBase, 0, 48) : 'artikel') . '-' . $newId,
            'excerpt' => $description,
            'content' => $formattedContent,
            'cover_image' => $coverImg,
            'cover_caption' => $coverCaption,
            'cover_credit' => $coverCredit,
            'cover_source' => $coverSource,
            'author_name' => $author,
            'reporter_name' => $reporterName,
            'editor_name' => $editorName,
            'is_premium' => $isPremium,
            'is_headline' => $isHeadline,
            'status' => $status,
            'sync_to_news' => $syncNews,
            'published_at' => $publishedAt,
            'created_at' => date('Y-m-d H:i:s'),
        ];
        syncReadingModeItemToArticles($store, $rmItem);
        array_unshift($store['reading_mode_articles'], $rmItem);
        saveLocalStore($store);
        $statusLabel = $status === 'draft' ? 'disimpan sebagai Draft' : 'berhasil dipublikasikan';
        respond(201, ['success' => true, 'message' => "Artikel Mode Baca {$statusLabel} dengan Share Link aktif.", 'data' => $rmItem]);
    }

    if ($method === 'PUT' && (preg_match('#^/api/admin/reading-mode/([0-9]+)$#', $path, $rmUpdM) || preg_match('#^/api/reading-mode/([0-9]+)$#', $path, $rmUpdM))) {
        SupabaseAuth::requireRole(['super_admin', 'superadmin', 'admin', 'editor', 'reporter']);
        $rmId = (int)$rmUpdM[1];
        $input = getJsonInput();
        $store = loadLocalStore();
        $updated = null;
        foreach ($store['reading_mode_articles'] as $idx => $rm) {
            if ((int)($rm['id'] ?? 0) === $rmId) {
                if (array_key_exists('publication_id', $input)) {
                    $newPubId = max(0, (int)$input['publication_id']);
                    $rm['publication_id'] = $newPubId;
                    $rm['publication_title'] = $newPubId > 0 ? ('Edisi #' . $newPubId) : 'Bank Mode Baca (Belum Ditempel ke PDF Koran)';
                    if ($newPubId > 0) {
                        foreach ($store['publications'] as $p) {
                            if ((int)($p['id'] ?? 0) === $newPubId) { $rm['publication_title'] = (string)$p['title']; break; }
                        }
                    }
                }
                if (isset($input['slot_order'])) $rm['slot_order'] = max(1, (int)$input['slot_order']);
                if (isset($input['page_number'])) $rm['page_number'] = max(1, min(8, (int)$input['page_number']));
                if (isset($input['title']) && trim((string)$input['title']) !== '') {
                    $rm['title'] = mb_substr(trim((string)$input['title']), 0, 110);
                }
                if (array_key_exists('description', $input) || array_key_exists('excerpt', $input)) {
                    $d = mb_substr(trim((string)($input['description'] ?? $input['excerpt'] ?? '')), 0, 160);
                    $rm['description'] = $d;
                    $rm['excerpt'] = $d;
                }
                if (array_key_exists('reporter_name', $input)) {
                    $rm['reporter_name'] = trim((string)$input['reporter_name']);
                    $rm['author_name'] = $rm['reporter_name'] !== '' ? $rm['reporter_name'] : ($rm['editor_name'] ?? 'Redaksi Magelang Ekspres');
                }
                if (array_key_exists('editor_name', $input)) {
                    $rm['editor_name'] = trim((string)$input['editor_name']) ?: 'Redaksi Magelang Ekspres';
                }
                if (array_key_exists('cover_image', $input)) $rm['cover_image'] = trim((string)$input['cover_image']);
                if (array_key_exists('cover_caption', $input)) $rm['cover_caption'] = trim((string)$input['cover_caption']);
                if (array_key_exists('cover_credit', $input)) $rm['cover_credit'] = trim((string)$input['cover_credit']);
                if (array_key_exists('cover_source', $input)) $rm['cover_source'] = trim((string)$input['cover_source']);
                if (array_key_exists('published_at', $input) && trim((string)$input['published_at']) !== '') {
                    $rm['published_at'] = trim((string)$input['published_at']);
                }
                if (array_key_exists('is_premium', $input)) {
                    $rm['is_premium'] = filter_var($input['is_premium'], FILTER_VALIDATE_BOOLEAN);
                }
                if (array_key_exists('is_headline', $input)) {
                    $rm['is_headline'] = filter_var($input['is_headline'], FILTER_VALIDATE_BOOLEAN);
                }
                if (isset($input['status']) && in_array(strtolower(trim((string)$input['status'])), ['draft', 'published'], true)) {
                    $rm['status'] = strtolower(trim((string)$input['status']));
                }
                if (isset($input['content']) && trim((string)$input['content']) !== '') {
                    $c = sanitizeRichHtml(trim((string)$input['content']));
                    $rm['content'] = (preg_match('/<(p|h2|div|ul|ol|figure)\b/i', $c))
                        ? $c
                        : ('<p>' . nl2br(htmlspecialchars($c, ENT_QUOTES, 'UTF-8')) . '</p>');
                }
                if (isset($input['sync_to_news'])) $rm['sync_to_news'] = filter_var($input['sync_to_news'], FILTER_VALIDATE_BOOLEAN);
                $rm['updated_at'] = date('Y-m-d H:i:s');
                syncReadingModeItemToArticles($store, $rm);
                $store['reading_mode_articles'][$idx] = $rm;
                $updated = $rm;
                break;
            }
        }
        if (!$updated) respond(404, ['success' => false, 'message' => 'Artikel Mode Baca tidak ditemukan.']);
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Artikel Mode Baca berhasil diperbarui.', 'data' => $updated]);
    }

    if ($method === 'DELETE' && (preg_match('#^/api/admin/reading-mode/([0-9]+)$#', $path, $rmDelM) || preg_match('#^/api/reading-mode/([0-9]+)$#', $path, $rmDelM))) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $rmId = (int)$rmDelM[1];
        $store = loadLocalStore();
        $before = count($store['reading_mode_articles']);
        $store['reading_mode_articles'] = array_values(array_filter($store['reading_mode_articles'], fn($rm) => (int)($rm['id'] ?? 0) !== $rmId));
        if (count($store['reading_mode_articles']) === $before) {
            respond(404, ['success' => false, 'message' => 'Artikel Mode Baca tidak ditemukan.']);
        }
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Artikel Mode Baca berhasil dihapus.']);
    }

    /* ------------------------------------------------------------
     * UPLOAD FOLDER KORAN OTOMATIS (SORT HALAMAN + KOMPRESI PDF LOSSLESS)
     * ------------------------------------------------------------ */
    if ($method === 'POST' && ($path === '/api/admin/publications/upload-pdf' || $path === '/api/publications/upload-pdf' || $path === '/api/admin/publications/upload-folder' || $path === '/api/publications/upload-folder')) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor', 'reporter']);
        if (empty($_FILES['files']) || empty($_FILES['files']['name'])) {
            respond(422, ['success' => false, 'message' => 'Pilih folder berisi file halaman koran (PDF atau gambar JPG/PNG/WebP).']);
        }

        $title = trim((string)($_POST['title'] ?? ''));
        $pubDate = trim((string)($_POST['publication_date'] ?? date('Y-m-d')));
        $categoryId = (int)($_POST['category_id'] ?? 1);
        $folderName = preg_replace('/[^a-zA-Z0-9 _.-]/', '', (string)($_POST['folder_name'] ?? 'Edisi-Folder'));
        $isPremium = filter_var($_POST['is_premium'] ?? false, FILTER_VALIDATE_BOOLEAN);
        $editPubId = (int)($_POST['id'] ?? 0);

        $names = is_array($_FILES['files']['name']) ? $_FILES['files']['name'] : [$_FILES['files']['name']];
        $tmpNames = is_array($_FILES['files']['tmp_name']) ? $_FILES['files']['tmp_name'] : [$_FILES['files']['tmp_name']];
        $errors = is_array($_FILES['files']['error']) ? $_FILES['files']['error'] : [$_FILES['files']['error']];

        $collected = [];
        $allowedExt = ['pdf', 'jpg', 'jpeg', 'png', 'webp'];
        for ($i = 0; $i < count($names); $i++) {
            if (($errors[$i] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) continue;
            $baseName = basename((string)$names[$i]);
            if (strpos($baseName, '.') === 0) continue; // Skip hidden files (.DS_Store)
            $ext = strtolower(pathinfo($baseName, PATHINFO_EXTENSION));
            if (!in_array($ext, $allowedExt, true)) continue;
            $collected[] = [
                'name' => $baseName,
                'tmp' => $tmpNames[$i],
                'ext' => $ext,
            ];
        }

        if (empty($collected)) {
            respond(422, ['success' => false, 'message' => 'Tidak ditemukan file PDF atau gambar (JPG/PNG/WebP) yang valid di dalam folder.']);
        }

        // Urutkan otomatis secara natural (Hal 1, Hal 2, ..., Hal 10, Hal 12)
        usort($collected, fn($a, $b) => strnatcasecmp($a['name'], $b['name']));

        $slugFolder = 'ed_' . time() . '_' . bin2hex(random_bytes(3));
        $rootUploadDir = dirname(__DIR__, 2) . '/assets/uploads/epaper/' . $slugFolder;
        $pubUploadDir = __DIR__ . '/uploads/epaper/' . $slugFolder;
        @mkdir($rootUploadDir, 0777, true);
        @mkdir($pubUploadDir, 0777, true);

        $pages = [];
        $firstPdfUrl = '';
        $firstCoverUrl = '';
        $totalOrigBytes = 0;
        $totalCompBytes = 0;
        $pageCounter = 0;

        foreach ($collected as $fileItem) {
            $pageCounter++;
            $safeName = str_pad((string)$pageCounter, 3, '0', STR_PAD_LEFT) . '_' . preg_replace('/[^a-zA-Z0-9._-]/', '_', $fileItem['name']);
            $destPub = $pubUploadDir . '/' . $safeName;
            $destAssets = $rootUploadDir . '/' . $safeName;

            if (!move_uploaded_file($fileItem['tmp'], $destPub)) continue;

            if ($fileItem['ext'] === 'pdf') {
                $rawPdf = @file_get_contents($destPub);
                if (is_string($rawPdf) && $rawPdf !== '') {
                    $opt = optimizePdfLossless($rawPdf);
                    $totalOrigBytes += $opt['original_bytes'];
                    $totalCompBytes += $opt['compressed_bytes'];
                    if ($opt['compressed_bytes'] < $opt['original_bytes']) {
                        @file_put_contents($destPub, $opt['bytes']);
                    }
                }
            }
            @copy($destPub, $destAssets);

            $relUrl = '/assets/uploads/epaper/' . $slugFolder . '/' . $safeName;
            $mediaType = ($fileItem['ext'] === 'pdf') ? 'pdf' : 'image';
            if ($mediaType === 'pdf' && $firstPdfUrl === '') {
                $firstPdfUrl = $relUrl;
            }
            if ($mediaType === 'image' && $firstCoverUrl === '') {
                $firstCoverUrl = $relUrl;
            }
            $pages[] = [
                'page_number' => $pageCounter,
                'file_name' => $fileItem['name'],
                'url' => $relUrl,
                'type' => $mediaType,
            ];
        }

        if (empty($pages)) {
            respond(500, ['success' => false, 'message' => 'Gagal menyimpan file dari folder yang diunggah.']);
        }

        $store = loadLocalStore();
        $coverFinal = trim((string)($_POST['cover_url'] ?? ''));
        $coverData = trim((string)($_POST['cover_data'] ?? ''));
        if ($coverData !== '' && preg_match('#^data:image/(png|jpeg|jpg|webp);base64,#i', $coverData)) {
            $binImg = base64_decode(preg_replace('#^data:image/(png|jpeg|jpg|webp);base64,#i', '', $coverData));
            if ($binImg !== false && strlen($binImg) > 100) {
                $thumbPub = $pubUploadDir . '/thumb.jpg';
                $thumbAssets = $rootUploadDir . '/thumb.jpg';
                @file_put_contents($thumbPub, $binImg);
                @file_put_contents($thumbAssets, $binImg);
                $coverFinal = '/assets/uploads/epaper/' . $slugFolder . '/thumb.jpg';
            }
        }
        if ($coverFinal === '') {
            $coverFinal = $firstCoverUrl ?: 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=800';
        }
        $finalTitle = $title !== '' ? $title : ('Magelang Ekspres — ' . $folderName);
        $savedPct = $totalOrigBytes > 0 ? round((($totalOrigBytes - $totalCompBytes) / $totalOrigBytes) * 100, 1) : 0.0;

        if ($editPubId > 0) {
            $updatedPub = null;
            foreach ($store['publications'] as &$p) {
                if ((int)($p['id'] ?? 0) === $editPubId) {
                    $p['title'] = $finalTitle;
                    $p['publication_date'] = $pubDate;
                    $p['category_id'] = $categoryId;
                    $p['folder_name'] = $folderName;
                    $p['page_count'] = count($pages);
                    $p['pages'] = $pages;
                    $p['cover_url'] = $coverFinal;
                    if ($firstPdfUrl !== '') $p['pdf_url'] = $firstPdfUrl;
                    $p['is_premium'] = $isPremium;
                    $p['pdf_original_bytes'] = $totalOrigBytes;
                    $p['pdf_compressed_bytes'] = $totalCompBytes;
                    $p['pdf_saved_percent'] = $savedPct;
                    $p['updated_at'] = date('Y-m-d H:i:s');
                    $updatedPub = $p;
                    break;
                }
            }
            unset($p);
            if ($updatedPub) {
                saveLocalStore($store);
                respond(200, [
                    'success' => true,
                    'message' => "Folder '{$folderName}' (" . count($pages) . " halaman) berhasil diperbarui.",
                    'data' => $updatedPub,
                ]);
            }
        }

        $maxId = 0;
        foreach ($store['publications'] as $p) {
            if ((int)($p['id'] ?? 0) > $maxId) $maxId = (int)$p['id'];
        }
        $newId = $maxId + 1;
        $newPub = [
            'id' => $newId,
            'title' => $finalTitle,
            'publisher' => 'PT. Wahana Semesta Magelang',
            'category_id' => $categoryId,
            'publication_date' => $pubDate,
            'folder_name' => $folderName,
            'page_count' => count($pages),
            'pages' => $pages,
            'is_premium' => $isPremium,
            'status' => 'published',
            'cover_url' => $coverFinal,
            'pdf_url' => $firstPdfUrl !== '' ? $firstPdfUrl : ('/api/download-pdf?type=epaper&id=' . $newId),
            'pdf_original_bytes' => $totalOrigBytes,
            'pdf_compressed_bytes' => $totalCompBytes,
            'pdf_saved_percent' => $savedPct,
            'articles' => [],
            'created_at' => date('Y-m-d H:i:s'),
        ];
        array_unshift($store['publications'], $newPub);


        // Otomatis siapkan Mode Baca untuk setiap halaman PDF yang diunggah
        $incomingArticlesJson = trim((string)($_POST['articles'] ?? ''));
        $incomingArticles = $incomingArticlesJson !== '' ? json_decode($incomingArticlesJson, true) : null;
        
        $maxRmId = 0;
        foreach ($store['reading_mode_articles'] as $rm) {
            if ((int)($rm['id'] ?? 0) > $maxRmId) $maxRmId = (int)$rm['id'];
        }

        if (is_array($incomingArticles) && !empty($incomingArticles)) {
            foreach ($incomingArticles as $art) {
                $maxRmId++;
                $pNum = max(1, (int)($art['page'] ?? $art['page_number'] ?? 1));
                $artTitle = trim((string)($art['title'] ?? 'Berita Halaman ' . $pNum));
                $artCat = trim((string)($art['category'] ?? $art['category_name'] ?? 'Berita Utama')) ?: 'Berita Utama';
                $rawArtContent = trim((string)($art['content'] ?? $art['excerpt'] ?? 'Liputan berita terangkum dalam lembaran e-Paper.'));
                $safeContent = (strpos($rawArtContent, '<p') === false)
                    ? ('<p>' . nl2br(htmlspecialchars($rawArtContent, ENT_QUOTES, 'UTF-8')) . '</p>')
                    : sanitizeRichHtml($rawArtContent);
                $plainExcerpt = trim(preg_replace('/\s+/', ' ', strip_tags($safeContent)));
                $store['reading_mode_articles'][] = [
                    'id' => $maxRmId,
                    'publication_id' => $newId,
                    'publication_title' => $finalTitle,
                    'article_id' => null,
                    'slot_order' => (int)($art['slot_order'] ?? 1),
                    'page_number' => $pNum,
                    'category_name' => $artCat,
                    'title' => $artTitle,
                    'share_slug' => 'baca-ed' . $newId . '-hal' . $pNum . '-' . $maxRmId,
                    'excerpt' => mb_substr($plainExcerpt, 0, 160) . (mb_strlen($plainExcerpt) > 160 ? '...' : ''),
                    'content' => $safeContent,
                    'cover_image' => trim((string)($art['cover_image'] ?? '')) ?: $coverFinal,
                    'author_name' => trim((string)($art['author'] ?? 'Redaksi Magelang Ekspres')),
                    'sync_to_news' => true,
                    'published_at' => $pubDate,
                    'created_at' => date('Y-m-d H:i:s'),
                ];
            }
        } else {
            foreach ($pages as $pIdx => $pg) {
                $maxRmId++;
                $pNum = (int)($pg['page_number'] ?? ($pIdx + 1));
                $cleanBase = preg_replace('/^[0-9]+_/', '', (string)($pg['file_name'] ?? 'Halaman ' . $pNum));
                $cleanBase = preg_replace('/\.[a-zA-Z0-9]+$/', '', $cleanBase);
                $cleanTitle = ucwords(str_replace(['-', '_'], ' ', $cleanBase));
                $store['reading_mode_articles'][] = [
                    'id' => $maxRmId,
                    'publication_id' => $newId,
                    'publication_title' => $finalTitle,
                    'article_id' => null,
                    'slot_order' => 1,
                    'page_number' => $pNum,
                    'category_name' => 'Berita Hal ' . $pNum,
                    'title' => $cleanTitle ?: ('Liputan Utama Halaman ' . $pNum),
                    'share_slug' => 'baca-ed' . $newId . '-hal' . $pNum . '-' . $maxRmId,
                    'excerpt' => 'Liputan koran digital Magelang Ekspres Halaman ' . $pNum,
                    'content' => '<p>Simak liputan mendalam dan informasi selengkapnya pada lembaran e-Paper Halaman ' . $pNum . ' terbitan ' . $pubDate . '.</p>',
                    'cover_image' => $coverFinal,
                    'author_name' => 'Redaksi Magelang Ekspres',
                    'sync_to_news' => true,
                    'published_at' => $pubDate,
                    'created_at' => date('Y-m-d H:i:s'),
                ];
            }
        }

        saveLocalStore($store);
        respond(201, [
            'success' => true,
            'message' => "Folder '{$folderName}' (" . count($pages) . " file/halaman) berhasil diunggah & diurutkan otomatis" . ($savedPct > 0 ? " (PDF terkompresi lossless {$savedPct}%)." : "."),
            'data' => $newPub,
        ]);
    }

    /* ------------------------------------------------------------
     * E-PAPER / PUBLICATIONS (PUBLIC & ADMIN)
     * ------------------------------------------------------------ */
    if ($method === 'GET' && ($path === '/api/publications' || $path === '/api/epaper')) {
        $store = loadLocalStore();
        $pubs = array_map(function (array $p) {
            if (empty($p['pdf_url'])) {
                $p['pdf_url'] = '/api/download-pdf?type=epaper&id=' . $p['id'];
            }
            return $p;
        }, $store['publications']);
        respond(200, ['success' => true, 'data' => $pubs]);
    }

    if ($method === 'POST' && ($path === '/api/publications' || $path === '/api/epaper')) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $input = getJsonInput();
        $store = loadLocalStore();

        $action = strtolower((string)($input['action'] ?? $input['_method'] ?? ''));
        if ($action === 'delete') {
            $pubId = (int)($input['id'] ?? 0);
            $removed = null;
            $remaining = [];
            foreach ($store['publications'] as $p) {
                if ((int)$p['id'] === $pubId) {
                    $removed = $p;
                } else {
                    $remaining[] = $p;
                }
            }
            if (!$removed) {
                respond(404, ['success' => false, 'message' => 'Edisi e-paper tidak ditemukan.']);
            }
            $store['publications'] = $remaining;
            saveLocalStore($store);
            respond(200, ['success' => true, 'message' => 'Edisi e-paper berhasil dihapus.']);
        }

        $id = (int)($input['id'] ?? 0);
        $title = trim((string)($input['title'] ?? ''));
        $categoryId = (int)($input['category_id'] ?? 1);
        $publicationDate = trim((string)($input['publication_date'] ?? date('Y-m-d')));
        $coverUrl = trim((string)($input['cover_url'] ?? ''));
        $pdfUrl = trim((string)($input['pdf_url'] ?? ''));
        $isPremium = filter_var($input['is_premium'] ?? true, FILTER_VALIDATE_BOOLEAN);

        if ($title === '') {
            respond(422, ['success' => false, 'message' => 'Judul edisi e-paper wajib diisi.']);
        }

        if ($id > 0) {
            $updated = null;
            foreach ($store['publications'] as &$p) {
                if ((int)$p['id'] === $id) {
                    $p['title'] = $title;
                    $p['category_id'] = $categoryId;
                    $p['publication_date'] = $publicationDate;
                    if ($coverUrl !== '') $p['cover_url'] = $coverUrl;
                    if ($pdfUrl !== '') $p['pdf_url'] = $pdfUrl;
                    $p['is_premium'] = $isPremium;
                    $p['updated_at'] = date('Y-m-d H:i:s');
                    $updated = $p;
                    break;
                }
            }
            unset($p);
            if (!$updated) {
                respond(404, ['success' => false, 'message' => 'Edisi e-paper tidak ditemukan.']);
            }
            saveLocalStore($store);
            respond(200, ['success' => true, 'message' => 'Edisi e-paper berhasil diperbarui.', 'data' => $updated]);
        }

        $maxPubId = 0;
        foreach ($store['publications'] as $p) {
            if ((int)$p['id'] > $maxPubId) $maxPubId = (int)$p['id'];
        }
        $newPub = [
            'id' => $maxPubId + 1,
            'title' => $title,
            'publisher' => 'PT. Wahana Semesta Magelang',
            'category_id' => $categoryId,
            'publication_date' => $publicationDate,
            'is_premium' => $isPremium,
            'status' => 'published',
            'cover_url' => $coverUrl ?: 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=800',
            'pdf_url' => $pdfUrl ?: ('/api/download-pdf?type=epaper&id=' . ($maxPubId + 1)),
            'pages' => [],
            'articles' => [],
            'created_at' => date('Y-m-d H:i:s'),
        ];
        array_unshift($store['publications'], $newPub);
        saveLocalStore($store);
        respond(201, ['success' => true, 'message' => 'Edisi e-paper berhasil dibuat.', 'data' => $newPub]);
    }

    if ($method === 'PUT' && preg_match('#^/api/publications/([0-9]+)$#', $path, $pubPutMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $pubId = (int)$pubPutMatch[1];
        $input = getJsonInput();
        $store = loadLocalStore();
        $updated = null;

        foreach ($store['publications'] as &$p) {
            if ((int)$p['id'] === $pubId) {
                if (isset($input['title'])) $p['title'] = trim((string)$input['title']);
                if (isset($input['publication_date'])) $p['publication_date'] = trim((string)$input['publication_date']);
                if (isset($input['category_id'])) $p['category_id'] = (int)$input['category_id'];
                if (isset($input['cover_url'])) $p['cover_url'] = trim((string)$input['cover_url']);
                if (isset($input['pdf_url'])) $p['pdf_url'] = trim((string)$input['pdf_url']);
                if (isset($input['is_premium'])) $p['is_premium'] = filter_var($input['is_premium'], FILTER_VALIDATE_BOOLEAN);
                $p['updated_at'] = date('Y-m-d H:i:s');
                $updated = $p;
                break;
            }
        }
        unset($p);

        if (!$updated) {
            respond(404, ['success' => false, 'message' => 'Edisi e-paper tidak ditemukan.']);
        }

        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Edisi e-paper berhasil diperbarui.', 'data' => $updated]);
    }

    if ($method === 'DELETE' && preg_match('#^/api/publications/([0-9]+)$#', $path, $pubDelMatch)) {
        SupabaseAuth::requireRole(['super_admin', 'admin', 'editor']);
        $pubId = (int)$pubDelMatch[1];
        $store = loadLocalStore();
        $removed = null;
        $remaining = [];
        foreach ($store['publications'] as $p) {
            if ((int)$p['id'] === $pubId) {
                $removed = $p;
            } else {
                $remaining[] = $p;
            }
        }
        if (!$removed) {
            respond(404, ['success' => false, 'message' => 'Edisi e-paper tidak ditemukan.']);
        }
        $store['publications'] = $remaining;
        saveLocalStore($store);
        respond(200, ['success' => true, 'message' => 'Edisi e-paper berhasil dihapus.']);
    }

    respond(404, ['success' => false, 'message' => "Route not found: {$method} {$path}"]);
} catch (Throwable $e) {
    $currentCode = http_response_code();
    $statusCode = ($currentCode >= 400 && $currentCode < 500) ? $currentCode : 500;
    respond($statusCode, [
        'success' => false,
        'message' => $statusCode < 500 ? $e->getMessage() : ('Internal server error: ' . $e->getMessage()),
    ]);
}
