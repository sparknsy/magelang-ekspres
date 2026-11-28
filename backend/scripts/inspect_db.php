<?php
require_once __DIR__ . '/../vendor/autoload.php';
$dotenv = Dotenv\Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->safeLoad();
require_once __DIR__ . '/../src/Config/Database.php';

try {
    $pdo = App\Config\Database::connect();
    $stmt = $pdo->query("SELECT table_name FROM information_schema.tables WHERE table_schema='public' ORDER BY table_name");
    $tables = $stmt->fetchAll(PDO::FETCH_COLUMN);
    echo "TABLES:\n" . implode("\n", $tables) . "\n\n";

    foreach (['profiles', 'reporters', 'users', 'subscription_plans', 'subscriptions', 'portal_settings', 'articles', 'categories'] as $t) {
        if (in_array($t, $tables)) {
            $cols = $pdo->query("SELECT column_name, data_type FROM information_schema.columns WHERE table_name='$t'")->fetchAll(PDO::FETCH_KEY_PAIR);
            echo "--- Table: $t ---\n";
            print_r($cols);
        }
    }
} catch (Exception $e) {
    echo "ERROR: " . $e->getMessage() . "\n";
}

