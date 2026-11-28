<?php
require_once __DIR__ . '/../vendor/autoload.php';
$dotenv = Dotenv\Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->safeLoad();
require_once __DIR__ . '/../src/Config/Database.php';

try {
    $pdo = App\Config\Database::connect();
    // Drop NOT NULL on user_id in payments and subscriptions
    $pdo->exec("ALTER TABLE public.payments ALTER COLUMN user_id DROP NOT NULL");
    $pdo->exec("ALTER TABLE public.subscriptions ALTER COLUMN user_id DROP NOT NULL");

    // Add user_email column if not exists
    $pdo->exec("ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS user_email TEXT");
    $pdo->exec("ALTER TABLE public.subscriptions ADD COLUMN IF NOT EXISTS user_email TEXT");

    echo "ALTER SUCCESS!\n";
} catch (Exception $e) {
    echo "ERROR: " . $e->getMessage() . "\n";
}

