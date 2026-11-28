<?php
declare(strict_types=1);

namespace App\Config;

use PDO;
use RuntimeException;

final class Database
{
    public static function connect(): PDO
    {
        $flagFile = sys_get_temp_dir() . DIRECTORY_SEPARATOR . 'magelang_expres_db_offline.flag';
        if (is_file($flagFile) && (time() - (int)@filemtime($flagFile)) < 300) {
            throw new RuntimeException('Fast local persistent store active.');
        }

        $host = $_ENV['DB_HOST'] ?? '';
        $port = $_ENV['DB_PORT'] ?? '5432';
        $name = $_ENV['DB_NAME'] ?? 'postgres';
        $user = $_ENV['DB_USER'] ?? '';
        $pass = $_ENV['DB_PASSWORD'] ?? '';

        if ($host === '' || $user === '' || $pass === '') {
            @touch($flagFile);
            throw new RuntimeException('Konfigurasi database belum lengkap.');
        }

        try {
            $dsn = sprintf(
                'pgsql:host=%s;port=%s;dbname=%s;sslmode=%s',
                $host,
                $port,
                $name,
                $_ENV['DB_SSLMODE'] ?? 'require'
            );

            return new PDO($dsn, $user, $pass, [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES => false,
                PDO::ATTR_TIMEOUT => 1,
            ]);
        } catch (\Throwable $e) {
            @touch($flagFile);
            throw new RuntimeException('Database remote offline, menggunakan LocalStore: ' . $e->getMessage());
        }
    }
}
