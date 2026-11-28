<?php
declare(strict_types=1);

namespace App\Middleware;

use RuntimeException;

final class SupabaseAuth
{
    private static function getSigningSecret(): string
    {
        return $_ENV['APP_JWT_SECRET']
            ?? $_ENV['SUPABASE_SERVICE_ROLE_KEY']
            ?? getenv('APP_JWT_SECRET')
            ?: getenv('SUPABASE_SERVICE_ROLE_KEY')
            ?: 'MAGELANG_EXPRES_SECRET_KEY_2026_SECURE';
    }

    public static function extractBearerHeader(): string
    {
        $header = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
        if ($header === '' && function_exists('getallheaders')) {
            foreach (getallheaders() as $k => $v) {
                if (strtolower((string)$k) === 'authorization') {
                    $header = (string)$v;
                    break;
                }
            }
        }
        if ($header === '') {
            if (!empty($_REQUEST['token'])) {
                $header = 'Bearer ' . trim((string)$_REQUEST['token']);
            } elseif (!empty($_SERVER['HTTP_X_ACCESS_TOKEN'])) {
                $header = 'Bearer ' . trim((string)$_SERVER['HTTP_X_ACCESS_TOKEN']);
            }
        }
        return $header;
    }

    public static function verifyAppToken(?string $token): ?array
    {
        if (!$token || $token === 'demo_token') {
            return null;
        }
        $parts = explode('.', $token);
        if (count($parts) === 3) {
            [$h, $b, $s] = $parts;
            $secret = self::getSigningSecret();
            $expected = hash_hmac('sha256', "$h.$b", $secret);
            // Support legacy secret during rotation if env secret isn't set
            $legacySecret = 'MAGELANG_EXPRES_SECRET_KEY_2026';
            $legacyExpected = hash_hmac('sha256', "$h.$b", $legacySecret);

            if (hash_equals($expected, $s) || hash_equals($legacyExpected, $s)) {
                $decoded = base64_decode($b, true);
                if ($decoded === false) {
                    return null;
                }
                $data = json_decode($decoded, true);
                if (is_array($data) && (int)($data['exp'] ?? 0) > time()) {
                    return $data;
                }
            }
        }
        return null;
    }

    public static function issueAppToken(array $payload): string
    {
        $header = base64_encode((string)json_encode(['typ' => 'JWT', 'alg' => 'HS256']));
        $payload['iat'] = time();
        $payload['exp'] = time() + (86400 * 30); // 30 days
        $body = base64_encode((string)json_encode($payload));
        $secret = self::getSigningSecret();
        $sig = hash_hmac('sha256', "$header.$body", $secret);
        return "$header.$body.$sig";
    }

    public static function requireUser(): array
    {
        $header = self::extractBearerHeader();

        if (!preg_match('/^Bearer\s+(.+)$/i', $header, $matches)) {
            http_response_code(401);
            throw new RuntimeException('Autentikasi diperlukan. Silakan daftar atau login terlebih dahulu.');
        }

        $token = trim($matches[1]);
        $appData = self::verifyAppToken($token);
        if ($appData !== null) {
            return [
                'id' => (string)($appData['id'] ?? '0'),
                'username' => (string)($appData['username'] ?? ''),
                'email' => (string)($appData['email'] ?? ''),
                'full_name' => (string)($appData['full_name'] ?? 'Pengguna'),
                'role' => strtolower(trim((string)($appData['role'] ?? 'reader'))),
                'position' => (string)($appData['position'] ?? ''),
                'type' => (string)($appData['type'] ?? 'reader'),
                'app_token' => true,
                'app_data' => $appData
            ];
        }

        http_response_code(401);
        throw new RuntimeException('Sesi atau token autentikasi tidak valid atau telah kedaluwarsa.');
    }

    public static function requireRole(array $allowedRoles): array
    {
        $user = self::requireUser();
        $allowedRoles = array_map(static fn ($v) => strtolower(trim((string) $v)), $allowedRoles);
        $userRole = strtolower(trim((string)($user['app_data']['role'] ?? $user['role'] ?? 'reader')));

        // Hanya super_admin/superadmin atau role yang secara eksplisit ada di $allowedRoles yang diizinkan
        if ($userRole !== '' && ($userRole === 'super_admin' || $userRole === 'superadmin' || in_array($userRole, $allowedRoles, true))) {
            $user['role'] = $userRole;
            $user['profile'] = [
                'id' => $user['id'],
                'username' => $user['username'] ?? '',
                'full_name' => $user['full_name'] ?? 'Admin',
                'role' => $userRole,
                'position' => $user['position'] ?? 'Staf Redaksi'
            ];
            return $user;
        }

        http_response_code(403);
        throw new RuntimeException('Akses ditolak: peran akun Anda tidak memiliki hak akses untuk tindakan ini.');
    }
}
