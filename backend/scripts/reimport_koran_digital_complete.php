<?php
declare(strict_types=1);

/**
 * Full Clean Re-Importer untuk KORAN DIGITAL Dokumen -> backend/storage/db_store.json
 * 1. Menghapus seluruh edisi lama & artikel lama agar 100% bersih.
 * 2. Memindai seluruh 8 folder edisi (termasuk semua subfolder: Layout, 10-MARGE, PDF,
 *    1- MAGELANG EKSPRES, 2- KABUPATEN, 3-SAMBUNGAN, 4-METROPOLIS, 5-WONOSOBO,
 *    6-KORAN SEKOLAH, 7-SAMB WSB-PWJ, 8-PURWOREJO - TEMANGGUNG, 9-DIGITAL, Materi iklan,
 *    New folder, Folder Baru, PENDIDIKAN, PURWOREJO) tanpa sisa.
 * 3. Mem-parsing seluruh 226 file RTF menjadi artikel Mode Baca asli + foto asli.
 */

$rootDir = dirname(__DIR__, 2);
$sourceRoot = $rootDir . DIRECTORY_SEPARATOR . 'KORAN DIGITAL Dokumen';
$uploadBase = $rootDir . DIRECTORY_SEPARATOR . 'assets' . DIRECTORY_SEPARATOR . 'uploads' . DIRECTORY_SEPARATOR . 'epaper' . DIRECTORY_SEPARATOR . 'koran2026';
$storePath  = $rootDir . DIRECTORY_SEPARATOR . 'backend' . DIRECTORY_SEPARATOR . 'storage' . DIRECTORY_SEPARATOR . 'db_store.json';

if (!is_dir($sourceRoot)) {
    fwrite(STDERR, "ERROR: Folder KORAN DIGITAL Dokumen tidak ditemukan di $sourceRoot\n");
    exit(1);
}

function rrmdir(string $dir): void {
    if (!is_dir($dir)) return;
    $it = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($dir, RecursiveDirectoryIterator::SKIP_DOTS),
        RecursiveIteratorIterator::CHILD_FIRST
    );
    foreach ($it as $file) {
        if ($file->isDir()) @rmdir($file->getPathname());
        else @unlink($file->getPathname());
    }
    @rmdir($dir);
}

function sanitizeFilename(string $name): string {
    $clean = preg_replace('/[^A-Za-z0-9._-]+/', '_', $name);
    return trim((string)$clean, '_') ?: 'file';
}

function parseIndonesianDateFromFolder(string $folder): array {
    $months = [
        'JAN' => [1, 'Januari'], 'JANUARI' => [1, 'Januari'],
        'FEB' => [2, 'Februari'], 'FEBRUARI' => [2, 'Februari'],
        'MAR' => [3, 'Maret'], 'MARET' => [3, 'Maret'],
        'APR' => [4, 'April'], 'APRIL' => [4, 'April'],
        'MEI' => [5, 'Mei'], 'MAY' => [5, 'Mei'],
        'JUN' => [6, 'Juni'], 'JUNI' => [6, 'Juni'],
        'JUL' => [7, 'Juli'], 'JULI' => [7, 'Juli'],
        'AGU' => [8, 'Agustus'], 'AGT' => [8, 'Agustus'], 'AGUSTUS' => [8, 'Agustus'],
        'SEP' => [9, 'September'], 'SEPTEMBER' => [9, 'September'],
        'OKT' => [10, 'Oktober'], 'OKTOBER' => [10, 'Oktober'],
        'NOV' => [11, 'November'], 'NOVEMBER' => [11, 'November'],
        'DES' => [12, 'Desember'], 'DESEMBER' => [12, 'Desember'],
    ];
    $days = [
        'SENIN' => 'Senin', 'SELASA' => 'Selasa', 'RABU' => 'Rabu',
        'KAMIS' => 'Kamis', 'JUMAT' => 'Jumat', 'SABTU' => 'Sabtu', 'MINGGU' => 'Minggu',
    ];
    $upper = strtoupper(trim($folder));
    $dayLabel = '';
    foreach ($days as $k => $v) {
        if (str_contains($upper, $k)) { $dayLabel = $v; break; }
    }
    if (preg_match('/(\d{1,2})\s+([A-Z]+)\s+(\d{4})/', $upper, $m)) {
        $d = (int)$m[1];
        $mKey = $m[2];
        $y = (int)$m[3];
        $mInfo = $months[$mKey] ?? [1, 'Januari'];
        $iso = sprintf('%04d-%02d-%02d', $y, $mInfo[0], $d);
        $human = ($dayLabel ? "$dayLabel, " : '') . "$d {$mInfo[1]} $y";
        return [$iso, $human];
    }
    return ['2026-01-01', $folder];
}

function rtfToPlainParagraphs(string $rtf): array {
    // Decode hex escapes \'xx (Windows-1252)
    $text = preg_replace_callback("/\\\\'([0-9a-fA-F]{2})/", static function ($m) {
        $byte = chr(hexdec($m[1]));
        return @iconv('Windows-1252', 'UTF-8//IGNORE', $byte) ?: '';
    }, $rtf);
    // Decode unicode \uNNNN?
    $text = preg_replace_callback('/\\\\u(-?\d+)\??/', static function ($m) {
        $code = (int)$m[1];
        if ($code < 0) $code += 65536;
        return mb_chr($code, 'UTF-8') ?: '';
    }, (string)$text);
    // Remove header groups like fonttbl, colortbl, stylesheet, info, pict, object
    $text = preg_replace('/\{\\\\(?:\*\\\\)?(?:fonttbl|colortbl|stylesheet|info|pict|object|header|footer|listtable|listoverridetable|rsidtbl|generator)[^{}]*(?:\{[^{}]*\}[^{}]*)*\}/is', '', (string)$text);
    // Paragraph & line breaks
    $text = preg_replace('/\\\\(?:par|line)\b\s*/i', "\n", (string)$text);
    $text = preg_replace('/\\\\tab\b\s*/i', ' ', (string)$text);
    $text = str_replace(['\\~', '\\_', '\\-'], [' ', '-', ''], (string)$text);
    // Remove remaining RTF control words
    $text = preg_replace('/\\\\[a-zA-Z]+-?\d*\s?/', '', (string)$text);
    $text = str_replace(['{', '}', '\\'], '', (string)$text);
    $text = str_replace(["\r\n", "\r"], "\n", (string)$text);

    $lines = explode("\n", $text);
    $paras = [];
    foreach ($lines as $line) {
        $clean = trim(preg_replace('/\s+/u', ' ', $line));
        if ($clean === '') continue;
        // Skip pure RTF font leftover noise
        if (preg_match('/^(Times New Roman|Calibri|Arial|Cambria|Segoe UI|Symbol|Wingdings)[;\s]*$/i', $clean)) continue;
        if (preg_match('/^[\s;,.:\-_]+$/', $clean)) continue;
        $paras[] = $clean;
    }
    return $paras;
}

function mapRubricAndPage(string $relPath): array {
    $u = strtoupper($relPath);
    if (preg_match('#^1[\s\-]#', $u) || str_contains($u, 'MAGELANG EKSPRES')) return [1, 'Berita Utama'];
    if (preg_match('#^2[\s\-]#', $u) || str_contains($u, 'KABUPATEN')) return [2, 'Kabupaten Magelang'];
    if (preg_match('#^3[\s\-]#', $u) || str_contains($u, 'SAMBUNGAN')) return [3, 'Sambungan Magelang'];
    if (preg_match('#^4[\s\-]#', $u) || str_contains($u, 'METROPOLIS')) return [4, 'Metropolis'];
    if (preg_match('#^5[\s\-]#', $u) || str_contains($u, 'WONOSOBO')) return [5, 'Wonosobo Ekspres'];
    if (preg_match('#^6[\s\-]#', $u) || str_contains($u, 'SEKOLAH') || str_contains($u, 'PENDIDIKAN')) return [6, 'Koran Sekolah & Pendidikan'];
    if (preg_match('#^7[\s\-]#', $u) || str_contains($u, 'SAMB WSB')) return [7, 'Sambungan WSB-PWJ'];
    if (preg_match('#^8[\s\-]#', $u) || str_contains($u, 'PURWOREJO') || str_contains($u, 'TEMANGGUNG')) return [8, 'Purworejo & Temanggung'];
    if (preg_match('#^9[\s\-]#', $u) || str_contains($u, 'DIGITAL')) return [9, 'Digital & Galeri'];
    return [1, 'Magelang Ekspres'];
}

function pdfPageOrderAndLabel(string $fileName): array {
    $u = strtoupper($fileName);
    if (preg_match('/^1[\s\-_]/', $u) || str_contains($u, '1-MAGELANG')) return [1, 'Berita Utama'];
    if (preg_match('/^2[\s\-_]/', $u) || str_contains($u, 'KABUPATEN')) return [2, 'Kabupaten Magelang'];
    if (preg_match('/^3[\s\-_]/', $u) || str_contains($u, 'SAMBMAGELANG')) return [3, 'Sambungan Magelang'];
    if (preg_match('/^4[\s\-_]/', $u) || str_contains($u, 'METROPOLIS')) return [4, 'Metropolis'];
    if (preg_match('/^5[\s\-_]/', $u) || str_contains($u, 'WONOSOBO')) return [5, 'Wonosobo Ekspres'];
    if (preg_match('/^6[\s\-_]/', $u) || str_contains($u, 'SEKOLAH') || str_contains($u, 'PENDIDIKAN')) return [6, 'Koran Sekolah & Pendidikan'];
    if (preg_match('/^7[\s\-_]/', $u) || str_contains($u, '7-SAMB') || str_contains($u, 'SAM_WONOSOBO')) return [7, 'Sambungan WSB-PWJ'];
    if (preg_match('/^8[\s\-_]/', $u) || str_contains($u, 'PURWOREJO') || str_contains($u, 'TEMANGGUNG')) return [8, 'Purworejo & Temanggung'];
    if (str_contains($u, 'SAMB-WONOSOBO')) return [9, 'Sambungan Wonosobo'];
    if (str_contains($u, 'SAMBMETROPOLIS')) return [10, 'Sambungan Metropolis'];
    return [20, pathinfo($fileName, PATHINFO_FILENAME)];
}

function normalizeMatchKey(string $name): string {
    $base = pathinfo($name, PATHINFO_FILENAME);
    return strtolower(preg_replace('/[^a-z0-9]+/i', '', $base) ?? '');
}

echo "=== 1. Membersihkan aset koran2026 lama ===\n";
rrmdir($uploadBase);
@mkdir($uploadBase, 0775, true);

$editionDirs = array_values(array_filter(glob($sourceRoot . DIRECTORY_SEPARATOR . '*') ?: [], 'is_dir'));
$editionsMeta = [];
foreach ($editionDirs as $dir) {
    $folderName = basename($dir);
    [$isoDate, $humanDate] = parseIndonesianDateFromFolder($folderName);
    $editionsMeta[] = [
        'dir' => $dir,
        'folder_name' => $folderName,
        'iso_date' => $isoDate,
        'human_date' => $humanDate,
    ];
}
usort($editionsMeta, static fn($a, $b) => strcmp($b['iso_date'], $a['iso_date']));

$publications = [];
$readingModeArticles = [];
$rmaId = 1;
$totalPdfsImported = 0;
$totalImagesImported = 0;
$totalRtfsImported = 0;
$totalFilesCataloged = 0;

foreach ($editionsMeta as $idx => $meta) {
    $pubId = $idx + 1;
    $iso = $meta['iso_date'];
    $human = $meta['human_date'];
    $srcDir = $meta['dir'];
    $destDir = $uploadBase . DIRECTORY_SEPARATOR . $iso;
    @mkdir($destDir, 0775, true);
    $webBase = "/assets/uploads/epaper/koran2026/{$iso}";

    $allFiles = [];
    $it = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($srcDir, RecursiveDirectoryIterator::SKIP_DOTS)
    );
    foreach ($it as $f) {
        if (!$f->isFile()) continue;
        $abs = $f->getPathname();
        $rel = str_replace('\\', '/', substr($abs, strlen($srcDir) + 1));
        $ext = strtolower($f->getExtension());
        $allFiles[] = [
            'abs' => $abs,
            'rel' => $rel,
            'name' => $f->getFilename(),
            'ext' => $ext,
            'size_kb' => (int)round($f->getSize() / 1024),
        ];
    }
    $totalFilesCataloged += count($allFiles);

    // 1) Kumpulkan & salin SELURUH gambar (JPG, JPEG, PNG) dari seluruh subfolder (termasuk New folder, Folder Baru, Materi iklan)
    $imageMapByKey = [];
    $allImagesList = [];
    $imgCounter = 1;
    foreach ($allFiles as $f) {
        if (!in_array($f['ext'], ['jpg', 'jpeg', 'png'], true)) continue;
        $safeName = sprintf('img_%03d_%s', $imgCounter++, sanitizeFilename($f['name']));
        $destFile = $destDir . DIRECTORY_SEPARATOR . $safeName;
        @copy($f['abs'], $destFile);
        $webUrl = "{$webBase}/{$safeName}";
        $key = normalizeMatchKey($f['name']);
        // Prefer gambar versi ringan (<600KB) untuk web/mobile loading superkilat jika ada duplikat di New folder
        if (!isset($imageMapByKey[$key]) || ($f['size_kb'] < $imageMapByKey[$key]['size_kb'] && $f['size_kb'] >= 15)) {
            $imageMapByKey[$key] = ['url' => $webUrl, 'size_kb' => $f['size_kb'], 'rel' => $f['rel']];
        }
        $allImagesList[] = [
            'file_name' => $f['name'],
            'source_path' => $f['rel'],
            'url' => $webUrl,
            'size_kb' => $f['size_kb'],
        ];
        $totalImagesImported++;
    }

    // 2) Kumpulkan PDF halaman: utamakan Layout/ (10-11 halaman lengkap per edisi) + Extra PDF di rubrik + simpan PDF gabungan 10-MARGE
    $layoutPdfs = [];
    $extraPdfs = [];
    $mergedFullPdf = null;
    $seenPdfKeys = [];

    foreach ($allFiles as $f) {
        if ($f['ext'] !== 'pdf') continue;
        $relUpper = strtoupper($f['rel']);
        if (str_starts_with($relUpper, 'LAYOUT/')) {
            $layoutPdfs[] = $f;
        } elseif (str_starts_with($relUpper, '10-MARGE/')) {
            // Cek apakah ini PDF gabungan seluruh edisi (biasanya nama hari/tanggal > 3MB)
            $fnUpper = strtoupper($f['name']);
            if (str_contains($fnUpper, '2026') || str_contains($fnUpper, 'NOV') || str_contains($fnUpper, 'MEI') || str_contains($fnUpper, 'APRIL')) {
                $mergedFullPdf = $f;
            }
        } elseif (!str_starts_with($relUpper, 'PDF/')) {
            $extraPdfs[] = $f;
        }
    }

    usort($layoutPdfs, static function ($a, $b) {
        [$oa] = pdfPageOrderAndLabel($a['name']);
        [$ob] = pdfPageOrderAndLabel($b['name']);
        return $oa === $ob ? strnatcasecmp($a['name'], $b['name']) : ($oa <=> $ob);
    });

    $pages = [];
    $pageNo = 1;
    foreach (array_merge($layoutPdfs, $extraPdfs) as $pf) {
        $k = normalizeMatchKey($pf['name']);
        if (isset($seenPdfKeys[$k])) continue;
        $seenPdfKeys[$k] = true;
        [, $label] = pdfPageOrderAndLabel($pf['name']);
        $safePdf = sprintf('%02d_%s', $pageNo, sanitizeFilename($pf['name']));
        @copy($pf['abs'], $destDir . DIRECTORY_SEPARATOR . $safePdf);
        $pages[] = [
            'page_number' => $pageNo,
            'file_name' => $pf['name'],
            'source_path' => $pf['rel'],
            'label' => $label,
            'size_kb' => $pf['size_kb'],
            'url' => "{$webBase}/{$safePdf}",
            'type' => 'pdf',
        ];
        $pageNo++;
        $totalPdfsImported++;
    }

    $fullEditionPdfUrl = $pages[0]['url'] ?? '';
    if ($mergedFullPdf !== null) {
        $safeMerged = 'FULL_' . sanitizeFilename($mergedFullPdf['name']);
        @copy($mergedFullPdf['abs'], $destDir . DIRECTORY_SEPARATOR . $safeMerged);
        $fullEditionPdfUrl = "{$webBase}/{$safeMerged}";
        $totalPdfsImported++;
    }

    // 3) Parsing SELURUH file RTF (tanpa sisa!) menjadi artikel Mode Baca asli
    $editionArticles = [];
    $slot = 1;
    foreach ($allFiles as $f) {
        if ($f['ext'] !== 'rtf') continue;
        $rawRtf = @file_get_contents($f['abs']);
        if ($rawRtf === false) continue;
        $paras = rtfToPlainParagraphs($rawRtf);
        [$pgNum, $catName] = mapRubricAndPage($f['rel']);

        $fileBaseTitle = trim(pathinfo($f['name'], PATHINFO_FILENAME));
        // Jika nama file generik seperti "Document", ambil judul dari baris teks pertama RTF
        if (in_array(strtolower($fileBaseTitle), ['document', 'doc', 'untitled', 'baru'], true) && !empty($paras)) {
            $title = mb_substr($paras[0], 0, 110);
        } else {
            $title = $fileBaseTitle;
        }
        if ($title === '') $title = "Liputan {$catName} ({$human})";

        if (empty($paras)) {
            $paras = ["Liputan redaksi Magelang Ekspres rubrik {$catName} edisi {$human} (Arsip: {$f['rel']})."];
        }
        $htmlBody = implode('', array_map(static fn($p) => '<p>' . htmlspecialchars($p, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8') . '</p>', $paras));
        $excerpt = mb_substr(implode(' ', array_slice($paras, 0, 2)), 0, 190);
        if (mb_strlen($excerpt) >= 188) $excerpt .= '...';

        // Cocokkan foto asli berdasarkan nama file RTF, fallback ke foto pada rubrik yang sama
        $mKey = normalizeMatchKey($f['name']);
        $coverImg = $imageMapByKey[$mKey]['url'] ?? '';
        if ($coverImg === '') {
            $folderPrefix = explode('/', $f['rel'])[0] ?? '';
            foreach ($allImagesList as $im) {
                if ($folderPrefix !== '' && str_starts_with($im['source_path'], $folderPrefix . '/')) {
                    $coverImg = $im['url'];
                    break;
                }
            }
        }
        if ($coverImg === '' && !empty($allImagesList)) {
            $coverImg = $allImagesList[0]['url'];
        }

        $artRecord = [
            'id' => $rmaId,
            'publication_id' => $pubId,
            'publication_title' => "Magelang Ekspres — {$human}",
            'article_id' => null,
            'slot_order' => $slot,
            'page_number' => $pgNum,
            'category_name' => $catName,
            'title' => $title,
            'source_file' => $f['rel'],
            'share_slug' => "baca-{$iso}-p{$pgNum}-{$rmaId}",
            'excerpt' => $excerpt,
            'content' => $htmlBody,
            'cover_image' => $coverImg,
            'author_name' => 'Tim Redaksi Magelang Ekspres',
            'sync_to_news' => false,
            'published_at' => $iso,
            'created_at' => "{$iso} 06:00:00",
        ];
        $readingModeArticles[] = $artRecord;
        $editionArticles[] = [
            'id' => $rmaId,
            'page_number' => $pgNum,
            'page' => $pgNum,
            'category_name' => $catName,
            'category' => $catName,
            'title' => $title,
            'source_file' => $f['rel'],
            'excerpt' => $excerpt,
            'content' => $htmlBody,
            'cover_image' => $coverImg,
            'author_name' => 'Tim Redaksi Magelang Ekspres',
        ];
        $rmaId++;
        $slot++;
        $totalRtfsImported++;
    }

    // Ringkasan inventaris seluruh tipe file di folder edisi (PDF, JPEG, JPG, PNG, RTF, EPS, CDR, RAR, DB)
    $extCounts = [];
    foreach ($allFiles as $f) {
        $e = '.' . ($f['ext'] ?: 'other');
        $extCounts[$e] = ($extCounts[$e] ?? 0) + 1;
    }

    $coverUrl = $editionArticles[0]['cover_image'] ?? ($allImagesList[0]['url'] ?? '');
    $headline = $editionArticles[0]['title'] ?? "Edisi {$human}";

    $publications[] = [
        'id' => $pubId,
        'title' => "Magelang Ekspres — {$human}",
        'headline' => $headline,
        'publisher' => 'PT. Wahana Semesta Magelang',
        'category_id' => 1,
        'publication_date' => $iso,
        'folder_name' => $meta['folder_name'],
        'page_count' => count($pages),
        'pages' => $pages,
        'is_premium' => ($pubId > 1), // Edisi terbaru (id=1) GRATIS Bebas Akses; arsip lainnya Premium (bisa diubah realtime di Admin)
        'status' => 'published',
        'cover_url' => $coverUrl,
        'pdf_url' => $pages[0]['url'] ?? '',
        'full_pdf_url' => $fullEditionPdfUrl,
        'articles' => $editionArticles,
        'gallery_images' => $allImagesList,
        'folder_inventory' => [
            'source_folder' => $meta['folder_name'],
            'total_files' => count($allFiles),
            'by_extension' => $extCounts,
            'pdf_pages_count' => count($pages),
            'rtf_articles_count' => count($editionArticles),
            'images_count' => count($allImagesList),
        ],
        'created_at' => "{$iso} 05:00:00",
    ];

    echo sprintf(
        "[EDISI %d] %s (%s) => %d Hal PDF | %d Artikel RTF | %d Foto | Total %d file dikatalogkan\n",
        $pubId, $human, $iso, count($pages), count($editionArticles), count($allImagesList), count($allFiles)
    );
}

// Simpan ke backend/storage/db_store.json (hapus seluruh edisi lama & berita lama)
$store = json_decode((string)file_get_contents($storePath), true);
if (!is_array($store)) {
    fwrite(STDERR, "ERROR: Gagal membaca db_store.json\n");
    exit(1);
}

$store['publications'] = $publications;
$store['reading_mode_articles'] = $readingModeArticles;
$store['articles'] = []; // Pastikan fitur Berita tetap 0 / bersih total

$encoded = json_encode($store, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
if ($encoded === false) {
    fwrite(STDERR, "ERROR: json_encode gagal: " . json_last_error_msg() . "\n");
    exit(1);
}
file_put_contents($storePath, $encoded);

echo "\n=== SELESAI RE-IMPORT TOTAL KORAN DIGITAL DOKUMEN ===\n";
echo "Edisi       : " . count($publications) . "\n";
echo "Halaman PDF : {$totalPdfsImported} (termasuk PDF gabungan full edisi)\n";
echo "Artikel RTF : {$totalRtfsImported} (100% dari seluruh folder)\n";
echo "Foto Salin  : {$totalImagesImported}\n";
echo "Total File  : {$totalFilesCataloged} dikatalogkan dalam folder_inventory\n";
