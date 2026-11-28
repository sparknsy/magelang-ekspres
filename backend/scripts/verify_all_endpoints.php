<?php
$autoloadPath = __DIR__ . '/../vendor/autoload.php';
if (is_file($autoloadPath)) {
    require_once $autoloadPath;
    if (class_exists('\Dotenv\Dotenv')) {
        \Dotenv\Dotenv::createImmutable(__DIR__ . '/..')->safeLoad();
    }
} else {
    spl_autoload_register(static function (string $class): void {
        if (!str_starts_with($class, 'App\\')) return;
        $rel = str_replace('\\', DIRECTORY_SEPARATOR, substr($class, 4));
        $file = __DIR__ . '/../src/' . $rel . '.php';
        if (is_file($file)) require_once $file;
    });
}

function testRoute($method, $uri, $post = null, $token = null) {
    $_SERVER['REQUEST_METHOD'] = $method;
    $_SERVER['REQUEST_URI'] = $uri;
    $_GET = [];
    $parts = parse_url($uri);
    if (!empty($parts['query'])) {
        parse_str($parts['query'], $_GET);
    }
    if ($token) {
        $_SERVER['HTTP_AUTHORIZATION'] = 'Bearer ' . $token;
    } else {
        unset($_SERVER['HTTP_AUTHORIZATION']);
    }
    
    // capture
    chdir(__DIR__ . '/../public');
    ob_start();
    include __DIR__ . '/../public/index.php';
    $out = ob_get_clean();
    $data = json_decode($out, true);
    return $data;
}

echo "=== TEST 1: HEALTH ===\n";
$h = testRoute('GET', '/api/health');
echo "Health: " . ($h['success'] ? 'OK' : 'FAIL') . " - " . ($h['message'] ?? '') . "\n";

echo "\n=== TEST 2: CATEGORIES ===\n";
$c = testRoute('GET', '/api/categories');
echo "Total Categories: " . count($c['data'] ?? []) . "\n";
foreach (($c['data'] ?? []) as $cat) {
    echo " - " . $cat['name'] . " (" . $cat['slug'] . ")\n";
}

echo "\n=== TEST 3: REPORTERS (OFFICIAL 14 STAFF) ===\n";
$r = testRoute('GET', '/api/reporters');
echo "Total Reporters: " . count($r['data'] ?? []) . "\n";
$hasAhmad = false;
foreach (($r['data'] ?? []) as $rep) {
    if (stripos($rep['full_name'], 'ahmad') !== false) $hasAhmad = true;
    echo " - " . $rep['full_name'] . " [" . $rep['position'] . "] Skills: " . count($rep['skills']) . "\n";
}
echo "Contains Ahmad Apriyono? " . ($hasAhmad ? 'YES (ERROR)' : 'NO (PASSED)') . "\n";

echo "\n=== TEST 4: ARTICLES ===\n";
$a = testRoute('GET', '/api/articles?limit=10');
echo "Total Articles Returned: " . count($a['data'] ?? []) . "\n";
foreach (($a['data'] ?? []) as $art) {
    echo " - [" . ($art['category_name'] ?? 'General') . "] " . $art['title'] . " (Penulis: " . $art['author_name'] . ")\n";
}

echo "\n=== TEST 5: ADMIN USERS ===\n";
$u = testRoute('GET', '/api/admin/users');
echo "Total Admin Users: " . count($u['data'] ?? []) . "\n";
foreach (($u['data'] ?? []) as $adm) {
    echo " - " . $adm['full_name'] . " (@" . $adm['username'] . ") - " . $adm['position'] . " [Online: " . ($adm['is_online'] ? 'YES' : 'NO') . "]\n";
}

echo "\n=== TEST 6: PUBLICATIONS (E-PAPER) ===\n";
$p = testRoute('GET', '/api/publications');
echo "Total E-Papers: " . count($p['data'] ?? []) . "\n";
foreach (($p['data'] ?? []) as $pub) {
    echo " - " . $pub['title'] . " (" . $pub['publication_date'] . ")\n";
}

echo "\n=== TEST 7: STATS & TRANSACTIONS ===\n";
$s = testRoute('GET', '/api/stats');
echo "Total Articles: " . ($s['data']['total_articles'] ?? 0) . "\n";
echo "Total E-Paper: " . ($s['data']['total_publications'] ?? 0) . "\n";
echo "Total Subscribers: " . ($s['data']['total_subscribers'] ?? 0) . "\n";
echo "Total Revenue: Rp " . number_format($s['data']['total_revenue'] ?? 0) . "\n";
echo "Recent Subscribers: " . count($s['data']['recent_subscribers'] ?? []) . "\n";
echo "Recent Transactions: " . count($s['data']['recent_transactions'] ?? []) . "\n";

