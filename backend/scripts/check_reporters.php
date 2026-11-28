<?php
require_once __DIR__ . '/../vendor/autoload.php';
$dotenv = Dotenv\Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->safeLoad();
require_once __DIR__ . '/../src/Config/Database.php';

try {
    $pdo = App\Config\Database::connect();
    $stmt = $pdo->query("SELECT id, full_name, role, position, email FROM reporters ORDER BY id");
    $reps = $stmt->fetchAll(PDO::FETCH_ASSOC);
    echo json_encode($reps, JSON_PRETTY_PRINT);
} catch (Exception $e) {
    echo "ERROR: " . $e->getMessage();
}

