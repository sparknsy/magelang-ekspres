<?php
require_once __DIR__ . '/../vendor/autoload.php';
$dotenv = Dotenv\Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->safeLoad();
require_once __DIR__ . '/../src/Config/Database.php';

try {
    $pdo = App\Config\Database::connect();
    // Update headline article author to Wiwid Arif
    $pdo->exec("UPDATE public.articles SET author_name = 'Wiwid Arif' WHERE title ILIKE '%Ciremai%'");
    echo "Headline author updated to Wiwid Arif.\n";
} catch (Exception $e) {
    echo "Error: " . $e->getMessage();
}

