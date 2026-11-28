<?php
require __DIR__ . '/backend/vendor/autoload.php';
Dotenv\Dotenv::createImmutable(__DIR__ . '/backend')->safeLoad();

try {
    $pdo = App\Config\Database::connect();
    echo "Connected to Supabase DB successfully!\n";
    $sql = file_get_contents(__DIR__ . '/backend/migrations/001_schema_updates.sql');
    $pdo->exec($sql);
    echo "Migration executed successfully!\n";
} catch (Exception $e) {
    echo "Error: " . $e->getMessage() . "\n";
}

