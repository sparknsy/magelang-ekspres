<?php
/**
 * Unified Router Server untuk Magelang Ekspres (Backend API + Portal Web + Admin Web)
 * Jalankan: C:\laragon\bin\php\php-8.3.30-Win32-vs16-x64\php.exe -S 0.0.0.0:8080 server.php
 */
$rawUri = $_SERVER['REQUEST_URI'] ?? '/';
$uri = urldecode(parse_url($rawUri, PHP_URL_PATH) ?: '/');

/**
 * Helper untuk melayani file dengan dukungan CORS, MIME akurat, dan HTTP Byte-Range (206 Partial Content)
 * agar PDF.js dan Flutter pdfrx dapat memuat halaman PDF secara progresif dan cepat.
 */
function serveFileWithRanges(string $filePath, string $contentType, string $cacheControl, bool $isInlinePdf = false): bool
{
    if (!is_file($filePath)) {
        return false;
    }

    $size = filesize($filePath);
    $mtime = filemtime($filePath) ?: time();
    $etag = '"' . md5($filePath . '|' . $size . '|' . $mtime) . '"';
    header('Access-Control-Allow-Origin: *');
    header('Access-Control-Allow-Methods: GET, HEAD, OPTIONS');
    header('Access-Control-Allow-Headers: Range, Content-Type, Authorization, X-Requested-With, X-Device-Id, If-None-Match');
    header('Access-Control-Expose-Headers: Accept-Ranges, Content-Length, Content-Range, Content-Disposition, ETag');
    header('Accept-Ranges: bytes');
    header('Content-Type: ' . $contentType);
    header('Cache-Control: ' . $cacheControl);
    header('ETag: ' . $etag);
    header('Last-Modified: ' . gmdate('D, d M Y H:i:s', $mtime) . ' GMT');
    header('X-Content-Type-Options: nosniff');

    if ($isInlinePdf) {
        header('Content-Disposition: inline; filename="' . basename($filePath) . '"');
    }

    if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
        http_response_code(204);
        return true;
    }

    $ifNoneMatch = trim($_SERVER['HTTP_IF_NONE_MATCH'] ?? '');
    if (empty($_SERVER['HTTP_RANGE']) && $ifNoneMatch !== '' && $ifNoneMatch === $etag) {
        http_response_code(304);
        return true;
    }

    if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'HEAD') {
        header('Content-Length: ' . $size);
        return true;
    }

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
            return true;
        }

        $length = $end - $start + 1;
        http_response_code(206);
        header("Content-Range: bytes {$start}-{$end}/{$size}");
        header("Content-Length: {$length}");

        $fp = @fopen($filePath, 'rb');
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
        return true;
    }

    header('Content-Length: ' . $size);
    readfile($filePath);
    return true;
}

// 0. Layanan Khusus Favicon (Logo Aplikasi Resmi "Koran Digital ME")
if ($uri === '/favicon.ico' || preg_match('#/favicon\.ico$#i', $uri)) {
    $iconFile = __DIR__ . '/assets/images/logo-aplikasi.png';
    if (is_file($iconFile)) {
        header('Content-Type: image/png');
        header('Cache-Control: public, max-age=86400');
        readfile($iconFile);
        return true;
    }
}

// 1. Jika request menuju /api/... arahkan langsung ke backend/public/index.php
if (strpos($uri, '/api') === 0 || strpos($uri, '/magelang_expres/backend/public/api') === 0 || strpos($uri, '/backend/public/api') === 0) {
    require __DIR__ . '/backend/public/index.php';
    return true;
}

// 1b. Layani file uploads dari root /uploads, backend/public/uploads, atau assets/uploads
if (strpos($uri, '/uploads/') === 0 && strpos($uri, '..') === false) {
    $uploadCandidate = __DIR__ . $uri;
    if (!is_file($uploadCandidate)) {
        $uploadCandidate = __DIR__ . '/backend/public' . $uri;
    }
    if (!is_file($uploadCandidate)) {
        $uploadCandidate = __DIR__ . '/assets' . $uri;
    }
    if (is_file($uploadCandidate)) {
        $ext = strtolower(pathinfo($uploadCandidate, PATHINFO_EXTENSION));
        $mimes = [
            'jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'png' => 'image/png',
            'gif' => 'image/gif', 'webp' => 'image/webp', 'svg' => 'image/svg+xml',
            'pdf' => 'application/pdf',
        ];
        $mime = $mimes[$ext] ?? 'application/octet-stream';
        $cache = ($ext === 'pdf') ? 'public, max-age=300' : 'public, max-age=3600';
        return serveFileWithRanges($uploadCandidate, $mime, $cache, $ext === 'pdf');
    }
}

// 2. Layanan Khusus File PDF (CORS + Range Requests untuk render cepat di PDF.js & Flutter)
if (preg_match('/\.pdf$/i', $uri) && strpos($uri, '..') === false) {
    $cleanUri = preg_replace('#^(\.\./|/magelang_expres/backend/public/|/magelang_expres/)#', '', $uri);
    $filePath = __DIR__ . '/' . ltrim($cleanUri, '/');
    if (!is_file($filePath)) {
        $baseName = basename($uri);
        $candidates = [
            __DIR__ . '/' . ltrim($uri, '/'),
            __DIR__ . '/assets/uploads/epaper/' . $baseName,
            __DIR__ . '/assets/uploads/pdf/' . $baseName,
            __DIR__ . '/backend/public/uploads/epaper/' . $baseName,
            __DIR__ . '/backend/public/uploads/pdf/' . $baseName,
            __DIR__ . '/backend/public/uploads/articles/' . $baseName,
        ];
        foreach ($candidates as $cand) {
            if (is_file($cand)) {
                $filePath = $cand;
                break;
            }
        }
    }
    if (is_file($filePath)) {
        return serveFileWithRanges($filePath, 'application/pdf', 'public, max-age=300', true);
    }
}

// 3. Jika file statis ada di root project (portal-web, admin-web, assets, Sample Product)
$filePath = __DIR__ . $uri;
if ($uri !== '/' && is_file($filePath)) {
    // Blokir akses langsung ke file sensitif backend/storage atau .env
    if (preg_match('#(^|/)(backend/storage|\.env|composer\.(json|lock))#i', $uri)) {
        http_response_code(403);
        echo 'Forbidden';
        return true;
    }

    $ext = strtolower(pathinfo($filePath, PATHINFO_EXTENSION));
    // Pastikan HTML & JS web selalu segar (tanpa cache browser lama) + kompresi GZIP
    if (in_array($ext, ['html', 'js', 'css'], true)) {
        $content = file_get_contents($filePath);
        $mimeMap = [
            'html' => 'text/html; charset=utf-8',
            'js'   => 'application/javascript; charset=utf-8',
            'css'  => 'text/css; charset=utf-8',
        ];
        header('Content-Type: ' . $mimeMap[$ext]);
        header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
        header('Pragma: no-cache');
        if (function_exists('gzencode') && str_contains($_SERVER['HTTP_ACCEPT_ENCODING'] ?? '', 'gzip')) {
            $gz = gzencode($content, 6);
            if ($gz !== false) {
                header('Content-Encoding: gzip');
                header('Vary: Accept-Encoding');
                header('Content-Length: ' . strlen($gz));
                echo $gz;
                return true;
            }
        }
        echo $content;
        return true;
    }
    if (in_array($ext, ['jpg', 'jpeg', 'png', 'webp', 'gif', 'svg', 'woff2'], true)) {
        header('Cache-Control: public, max-age=86400');
        return false;
    }
    return false; // Biarkan built-in PHP server menyajikan aset statis lain (gambar/font)
}

// 4. Jika mengakses direktori seperti /portal-web/ atau /admin-web/ (dengan kompresi GZIP agar transfer ke HP 6x lebih cepat)
if (is_dir($filePath) && is_file(rtrim($filePath, '/\\') . '/index.html')) {
    $htmlContent = file_get_contents(rtrim($filePath, '/\\') . '/index.html');

    // Dynamic Open Graph & Meta Description injection untuk Share Link Mode Baca (?read=slug)
    // Deskripsi hanya tampil di pratinjau Share Link (WhatsApp/Sosmed), TIDAK di halaman baca artikel.
    if (str_contains($uri, '/portal-web') && !empty($_GET['read'])) {
        $readSlug = trim((string)$_GET['read']);
        $storeFile = __DIR__ . '/backend/storage/db_store.json';
        if ($readSlug !== '' && is_file($storeFile)) {
            $storeData = json_decode((string)@file_get_contents($storeFile), true);
            $matchedArt = null;
            if (is_array($storeData)) {
                foreach (($storeData['reading_mode_articles'] ?? []) as $rm) {
                    if (($rm['share_slug'] ?? '') === $readSlug || (string)($rm['id'] ?? '') === $readSlug) {
                        $matchedArt = $rm;
                        break;
                    }
                }
                if (!$matchedArt) {
                    foreach (($storeData['articles'] ?? []) as $a) {
                        if (($a['reading_mode_slug'] ?? '') === $readSlug || ($a['slug'] ?? '') === $readSlug || ('artikel-' . ($a['id'] ?? '')) === $readSlug) {
                            $matchedArt = $a;
                            break;
                        }
                    }
                }
            }
            if (is_array($matchedArt)) {
                $scheme = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
                $host = $_SERVER['HTTP_HOST'] ?? 'localhost:8080';
                $ogTitle = htmlspecialchars((string)($matchedArt['title'] ?? 'Magelang Ekspres'), ENT_QUOTES, 'UTF-8');
                $rawDesc = trim((string)($matchedArt['description'] ?? $matchedArt['excerpt'] ?? ''));
                $ogDesc = htmlspecialchars($rawDesc !== '' ? $rawDesc : $ogTitle, ENT_QUOTES, 'UTF-8');
                $rawImg = trim((string)($matchedArt['cover_image'] ?? $matchedArt['cover_url'] ?? ''));
                if ($rawImg !== '' && !preg_match('#^https?://#i', $rawImg)) {
                    $rawImg = $scheme . '://' . $host . '/' . ltrim($rawImg, '/');
                }
                $ogImg = htmlspecialchars($rawImg !== '' ? $rawImg : ($scheme . '://' . $host . '/assets/images/logo-aplikasi.png'), ENT_QUOTES, 'UTF-8');
                $ogUrl = htmlspecialchars($scheme . '://' . $host . ($_SERVER['REQUEST_URI'] ?? '/portal-web/'), ENT_QUOTES, 'UTF-8');
                $ogTags = "\n    <!-- Dynamic Share Link Open Graph (Mode Baca) -->\n"
                    . "    <meta name=\"description\" content=\"{$ogDesc}\">\n"
                    . "    <meta property=\"og:type\" content=\"article\">\n"
                    . "    <meta property=\"og:site_name\" content=\"Magelang Ekspres\">\n"
                    . "    <meta property=\"og:title\" content=\"{$ogTitle}\">\n"
                    . "    <meta property=\"og:description\" content=\"{$ogDesc}\">\n"
                    . "    <meta property=\"og:image\" content=\"{$ogImg}\">\n"
                    . "    <meta property=\"og:url\" content=\"{$ogUrl}\">\n"
                    . "    <meta name=\"twitter:card\" content=\"summary_large_image\">\n"
                    . "    <meta name=\"twitter:title\" content=\"{$ogTitle}\">\n"
                    . "    <meta name=\"twitter:description\" content=\"{$ogDesc}\">\n"
                    . "    <meta name=\"twitter:image\" content=\"{$ogImg}\">\n";
                $htmlContent = preg_replace('/<title>.*?<\/title>/is', "<title>{$ogTitle} — Magelang Ekspres</title>", $htmlContent, 1) ?? $htmlContent;
                $htmlContent = str_replace('</head>', $ogTags . '</head>', $htmlContent);
            }
        }
    }

    header('Content-Type: text/html; charset=utf-8');
    header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
    header('Pragma: no-cache');
    if (function_exists('gzencode') && str_contains($_SERVER['HTTP_ACCEPT_ENCODING'] ?? '', 'gzip')) {
        $gz = gzencode($htmlContent, 6);
        if ($gz !== false) {
            header('Content-Encoding: gzip');
            header('Vary: Accept-Encoding');
            header('Content-Length: ' . strlen($gz));
            echo $gz;
            return true;
        }
    }
    echo $htmlContent;
    return true;
}

// 5. Jika mengakses root '/', sajikan portal-web/index.html atau redirect
if ($uri === '/' || $uri === '/index.html') {
    header('Location: /portal-web/');
    exit;
}

// 6. Fallback ke backend/public/index.php
require __DIR__ . '/backend/public/index.php';
