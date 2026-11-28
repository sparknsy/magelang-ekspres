<?php
require_once __DIR__ . '/../vendor/autoload.php';
$dotenv = Dotenv\Dotenv::createImmutable(__DIR__ . '/..');
$dotenv->safeLoad();

function testReq($method, $uri, $payload = null, $token = null) {
    $_SERVER['REQUEST_METHOD'] = $method;
    $_SERVER['REQUEST_URI'] = $uri;
    if ($token) {
        $_SERVER['HTTP_AUTHORIZATION'] = 'Bearer ' . $token;
    } else {
        unset($_SERVER['HTTP_AUTHORIZATION']);
    }

    // Capture php://input
    if ($payload !== null) {
        // Use stream wrapper or temp file for input simulation
    }

    ob_start();
    // Simulate endpoint logic via cURL or direct code
}

echo "API Suite Test Preparation\n";

