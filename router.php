<?php
/**
 * Unified Router for Magelang Ekspres (Backend API + Portal Web + Admin Web)
 * Supports:
 * - Backend API: /api/* and /uploads/*
 * - Frontend Portal: /portal-web/*
 * - Dashboard Admin: /admin-web/*
 */

$uri = urldecode(parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/');

// Strip optional /magelang_expres prefix if accessed with subfolder path on port 8080
if (str_starts_with($uri, '/magelang_expres/')) {
    $uri = substr($uri, strlen('/magelang_expres'));
} elseif ($uri === '/magelang_expres') {
    $uri = '/';
}

// 1. Serve uploaded files from backend/public/uploads or assets/uploads with CORS & Range support
if ((str_starts_with($uri, '/uploads/') || preg_match('/\.pdf$/i', $uri)) && !str_contains($uri, '..')) {
    $candidates = [
        __DIR__ . $uri,
        __DIR__ . '/backend/public' . $uri,
        __DIR__ . '/assets' . $uri,
    ];
    foreach ($candidates as $uploadFile) {
        if (is_file($uploadFile)) {
            $ext = strtolower(pathinfo($uploadFile, PATHINFO_EXTENSION));
            $mimes = [
                'jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'png' => 'image/png',
                'gif' => 'image/gif', 'webp' => 'image/webp', 'svg' => 'image/svg+xml',
                'pdf' => 'application/pdf'
            ];
            header('Access-Control-Allow-Origin: *');
            header('Access-Control-Allow-Methods: GET, HEAD, OPTIONS');
            header('Access-Control-Allow-Headers: Range, Content-Type, Authorization, X-Requested-With, X-Device-Id');
            header('Access-Control-Expose-Headers: Accept-Ranges, Content-Length, Content-Range');
            header('Accept-Ranges: bytes');
            if (isset($mimes[$ext])) {
                header('Content-Type: ' . $mimes[$ext]);
            }
            if ($ext === 'pdf') {
                header('Content-Disposition: inline; filename="' . basename($uploadFile) . '"');
            }
            header('Content-Length: ' . filesize($uploadFile));
            readfile($uploadFile);
            return true;
        }
    }
}

// 2. Route all /api/* or /backend/public/* requests to backend/public/index.php
if (str_starts_with($uri, '/api') || str_starts_with($uri, '/backend/public')) {
    require __DIR__ . '/backend/public/index.php';
    return true;
}

// 3. Redirect root "/" to "/portal-web/"
if ($uri === '/' || $uri === '') {
    header('Location: /portal-web/');
    exit;
}

// 4. Serve static files in workspace (portal-web, admin-web, assets)
$filePath = __DIR__ . $uri;
if (is_dir($filePath)) {
    if (!str_ends_with($uri, '/')) {
        header('Location: ' . $uri . '/');
        exit;
    }
    if (is_file($filePath . '/index.html')) {
        header('Content-Type: text/html; charset=utf-8');
        readfile($filePath . '/index.html');
        return true;
    }
}

if (is_file($filePath)) {
    return false; // Let PHP built-in server serve the static file directly
}

// Fallback to Backend API router
require __DIR__ . '/backend/public/index.php';
return true;
