<?php
function callApi($method, $url, $data = null, $token = null) {
    $curl = curl_init('http://127.0.0.1:8080' . $url);
    $headers = ['Content-Type: application/json'];
    if ($token) $headers[] = 'Authorization: Bearer ' . $token;

    curl_setopt_array($curl, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CUSTOMREQUEST => $method,
        CURLOPT_HTTPHEADER => $headers,
        CURLOPT_TIMEOUT => 5
    ]);
    if ($data !== null) {
        curl_setopt($curl, CURLOPT_POSTFIELDS, json_encode($data));
    }
    $res = curl_exec($curl);
    $code = curl_getinfo($curl, CURLINFO_HTTP_CODE);
    curl_close($curl);
    return ['status' => $code, 'body' => json_decode($res, true) ?: $res];
}

echo "1. Health: ";
$r1 = callApi('GET', '/api/health');
echo $r1['status'] . ' ' . json_encode($r1['body']) . "\n";

echo "2. QRIS: ";
$r2 = callApi('GET', '/api/qris/generate?amount=25000');
echo $r2['status'] . ' ' . ($r2['body']['data']['merchant_name'] ?? 'ERR') . "\n";

echo "3. Admin Login (Gatot): ";
$r3 = callApi('POST', '/api/admin/login', ['username' => 'gatot', 'password' => 'Admin123!']);
echo $r3['status'] . ' ' . ($r3['body']['message'] ?? 'ERR') . "\n";
$adminToken = $r3['body']['data']['token'] ?? null;

echo "4. Reader Register (Gmail): ";
$r4 = callApi('POST', '/api/auth/register', ['full_name' => 'Budi Santoso', 'email' => 'budisantoso.mgl@gmail.com', 'password' => 'budi1234']);
echo $r4['status'] . ' ' . ($r4['body']['message'] ?? 'ERR') . "\n";
$readerToken = $r4['body']['data']['token'] ?? null;

echo "5. QRIS Payment Confirmation: ";
$r5 = callApi('POST', '/api/subscriptions/subscribe', ['email' => 'budisantoso.mgl@gmail.com', 'amount' => 25000], $readerToken);
echo $r5['status'] . ' ' . ($r5['body']['message'] ?? 'ERR') . "\n";

echo "6. Stats (Verified in Admin Dashboard): ";
$r6 = callApi('GET', '/api/stats');
echo $r6['status'] . ' Subscribers: ' . ($r6['body']['data']['total_subscribers'] ?? 0) . ' Revenue: Rp ' . number_format($r6['body']['data']['total_revenue'] ?? 0) . "\n";

echo "7. Reporters: ";
$r7 = callApi('GET', '/api/reporters');
echo $r7['status'] . ' Total: ' . count($r7['body']['data'] ?? []) . "\n";

