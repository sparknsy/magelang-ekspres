<?php
function crc16_ccitt(string $data): string {
    $crc = 0xFFFF;
    for ($i = 0; $i < strlen($data); $i++) {
        $x = (($crc >> 8) ^ ord($data[$i])) & 0xFF;
        $x ^= $x >> 4;
        $crc = (($crc << 8) ^ ($x << 12) ^ ($x << 5) ^ $x) & 0xFFFF;
    }
    return strtoupper(str_pad(dechex($crc), 4, '0', STR_PAD_LEFT));
}

function buildQrisPayload(string $merchantName, string $account, string $amount = '25000'): string {
    $payload = '';
    // 00: Payload Format Indicator
    $payload .= '000201';
    // 01: Point of Initiation (12 = dynamic/static)
    $payload .= '010212';

    // 26: Merchant Account Information
    $accInner = '0014ID.CO.MANDIRI' . '01' . str_pad((string)strlen($account), 2, '0', STR_PAD_LEFT) . $account . '0215ID10200219830490303UMI';
    $payload .= '26' . str_pad((string)strlen($accInner), 2, '0', STR_PAD_LEFT) . $accInner;

    // 51: Domestic Merchant
    $sub51 = '0014ID.LINKAJA.WWW01189360091800219830490215ID10200219830490303UMI';
    $payload .= '51' . str_pad((string)strlen($sub51), 2, '0', STR_PAD_LEFT) . $sub51;

    // 52: Merchant Category Code (General / Digital Publishing)
    $payload .= '52045411';
    // 53: Transaction Currency (360 = IDR)
    $payload .= '5303360';
    // 54: Transaction Amount
    if (!empty($amount) && $amount !== '0') {
        $payload .= '54' . str_pad((string)strlen($amount), 2, '0', STR_PAD_LEFT) . $amount;
    }
    // 58: Country Code
    $payload .= '5802ID';
    // 59: Merchant Name (Max 25 chars for standard, or full)
    $mName = mb_substr(strtoupper($merchantName), 0, 25);
    $payload .= '59' . str_pad((string)strlen($mName), 2, '0', STR_PAD_LEFT) . $mName;
    // 60: Merchant City
    $city = 'MAGELANG';
    $payload .= '60' . str_pad((string)strlen($city), 2, '0', STR_PAD_LEFT) . $city;
    // 61: Postal Code
    $payload .= '610559155';
    // 62: Additional Data Field (Invoice / Reference)
    $inv = '0107KORAN25';
    $payload .= '62' . str_pad((string)strlen($inv), 2, '0', STR_PAD_LEFT) . $inv;

    // 63: CRC16 Checksum
    $payload .= '6304';
    $crc = crc16_ccitt($payload);
    return $payload . $crc;
}

$qris = buildQrisPayload('PT WAHANA SEMESTA MAGELANG DIGITAL', '185-00-0396800-2', '25000');
echo "Generated QRIS String:\n$qris\n";
echo "Length: " . strlen($qris) . "\n";

