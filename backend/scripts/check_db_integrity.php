<?php
require_once __DIR__ . '/../vendor/autoload.php';
\Dotenv\Dotenv::createImmutable(__DIR__ . '/..')->safeLoad();

use App\Config\Database;

$pdo = Database::connect();

echo "1. CATEGORIES COUNT: " . $pdo->query("SELECT count(*) FROM public.categories")->fetchColumn() . "\n";
foreach ($pdo->query("SELECT id, name, slug FROM public.categories ORDER BY id ASC") as $c) {
    echo "   [{$c['id']}] {$c['name']} ({$c['slug']})\n";
}

echo "\n2. REPORTERS (STAFF) COUNT: " . $pdo->query("SELECT count(*) FROM public.reporters")->fetchColumn() . "\n";
foreach ($pdo->query("SELECT id, full_name, position, role FROM public.reporters ORDER BY id ASC") as $r) {
    echo "   [{$r['id']}] {$r['full_name']} - {$r['position']}\n";
}

$ahmadCount = $pdo->query("SELECT count(*) FROM public.reporters WHERE full_name ILIKE '%ahmad%'")->fetchColumn();
echo "   Ahmad in reporters: " . $ahmadCount . " (MUST BE 0)\n";

$ahmadArticles = $pdo->query("SELECT count(*) FROM public.articles WHERE author_name ILIKE '%ahmad%'")->fetchColumn();
echo "   Ahmad in articles: " . $ahmadArticles . " (MUST BE 0)\n";

echo "\n3. ARTICLES COUNT: " . $pdo->query("SELECT count(*) FROM public.articles")->fetchColumn() . "\n";
foreach ($pdo->query("SELECT a.id, a.title, c.name as category, a.author_name FROM public.articles a LEFT JOIN public.categories c ON c.id = a.category_id ORDER BY a.id ASC LIMIT 5") as $a) {
    echo "   [{$a['id']}] {$a['title']} | Rubrik: {$a['category']} | Penulis: {$a['author_name']}\n";
}

echo "\n4. PUBLICATIONS (E-PAPER) COUNT: " . $pdo->query("SELECT count(*) FROM public.publications")->fetchColumn() . "\n";
foreach ($pdo->query("SELECT id, title, publication_date FROM public.publications ORDER BY id ASC") as $p) {
    echo "   [{$p['id']}] {$p['title']} ({$p['publication_date']})\n";
}

