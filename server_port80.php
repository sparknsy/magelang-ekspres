<?php
// Auto-Redirect dari port 80 ke port 8080 agar jika user lupa mengetik :8080, otomatis diarahkan
$host = explode(':', $_SERVER['HTTP_HOST'] ?? '127.0.0.1')[0];
$uri = $_SERVER['REQUEST_URI'] ?? '/';
header("Location: http://{$host}:8080{$uri}", true, 302);
exit;
