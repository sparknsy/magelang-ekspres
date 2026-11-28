<?php
require_once __DIR__ . '/../vendor/autoload.php';
$dotenv = Dotenv\Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->safeLoad();
require_once __DIR__ . '/../src/Config/Database.php';

try {
    $pdo = App\Config\Database::connect();
    foreach (['payments', 'publications'] as $t) {
        $cols = $pdo->query("SELECT column_name, data_type FROM information_schema.columns WHERE table_name='$t'")->fetchAll(PDO::FETCH_KEY_PAIR);
        echo "--- Table: $t ---\n";
        print_r($cols);
    }
} catch (Exception $e) {
    echo "ERROR: " . $e->getMessage() . "\n";
}

