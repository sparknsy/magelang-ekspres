<?php
$_SERVER['REQUEST_METHOD'] = 'GET';
$_SERVER['REQUEST_URI'] = '/api/health';
chdir(__DIR__ . '/../public');
ob_start();
include __DIR__ . '/../public/index.php';
$out = ob_get_clean();
echo "HEALTH RESPONSE:\n" . $out . "\n\n";

$_SERVER['REQUEST_METHOD'] = 'GET';
$_SERVER['REQUEST_URI'] = '/api/qris/generate?amount=25000';
$_GET['amount'] = '25000';
ob_start();
include __DIR__ . '/../public/index.php';
$out2 = ob_get_clean();
echo "QRIS RESPONSE:\n" . $out2 . "\n\n";

