<?php
require_once __DIR__ . '/../vendor/autoload.php';
\Dotenv\Dotenv::createImmutable(__DIR__ . '/..')->safeLoad();

use App\Config\Database;

$pdo = Database::connect();

// 1. Delete garbage articles (slebew, uji, etc.)
$pdo->exec("DELETE FROM public.articles WHERE title ILIKE '%SLEBEW%' OR title ILIKE '%Artikel Uji%'");
echo "Deleted test/dummy articles.\n";

// 2. Fix category Magelang Ekspress -> Magelang Ekspres
$pdo->exec("UPDATE public.categories SET name = 'Magelang Ekspres', slug = 'magelang-expres' WHERE name ILIKE '%magelang ekspress%' OR slug = 'magelang-ekspress'");
echo "Fixed category name to Magelang Ekspres.\n";

// 3. Fix publication [1] Edisi Percobaan -> valid edition
$pdo->exec("
    UPDATE public.publications
    SET title = 'Magelang Ekspres Edisi Khusus Pengenalan Digital',
        publisher = 'Magelang Ekspres',
        cover_url = 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600',
        pdf_url = 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf'
    WHERE id = 1 OR title ILIKE '%Edisi Percobaan%'
");
echo "Fixed trial publication #1.\n";

// 4. Fill any missing author_name with Wiwid Arif or Gatot Setia Budi
$pdo->exec("UPDATE public.articles SET author_name = 'Wiwid Arif' WHERE author_name IS NULL OR trim(author_name) = ''");
echo "Filled missing author names.\n";

echo "CLEANUP FINISHED.\n";

