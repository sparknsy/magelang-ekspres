@echo off
title MAGELANG EKSPRES - SERVER TERPADU
cls
echo =====================================================================
echo           MAGELANG EKSPRES - UNIFIED ROUTER SERVER (PORT 8080)
echo =====================================================================
echo.
echo Mendeteksi IP jaringan saat ini...
for /f "tokens=4" %%a in ('route print ^| findstr 0.0.0.0.*0.0.0.0 ^| findstr /v "Default"') do set IP=%%a
if "%IP%"=="" set IP=192.168.1.9
echo.
echo =====================================================================
echo   LINK AKSES DI LAPTOP / KOMPUTER:
echo   1. Portal Berita : http://localhost:8080/portal-web/
echo   2. Dashboard Admin: http://localhost:8080/admin-web/
echo   3. Aplikasi Mobile: http://localhost:8080/mobile-web/
echo.
echo   LINK AKSES DI HP ANDROID (Wi-Fi Yang Sama):
echo   1. Portal Berita : http://%IP%:8080/portal-web/
echo   2. Dashboard Admin: http://%IP%:8080/admin-web/
echo   3. Aplikasi Mobile: http://%IP%:8080/mobile-web/
echo =====================================================================
echo.
echo Server PHP sedang berjalan di 0.0.0.0:8080...
echo Tekan Ctrl+C untuk menghentikan server.
echo.
where php >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    php -S 0.0.0.0:8080 "%~dp0server.php"
) else if exist "C:\laragon\bin\php\php-8.3.30-Win32-vs16-x64\php.exe" (
    "C:\laragon\bin\php\php-8.3.30-Win32-vs16-x64\php.exe" -S 0.0.0.0:8080 "%~dp0server.php"
) else (
    for /d %%D in ("C:\laragon\bin\php\php-*") do (
        if exist "%%D\php.exe" (
            "%%D\php.exe" -S 0.0.0.0:8080 "%~dp0server.php"
            goto done_server
        )
    )
    echo [ERROR] PHP tidak ditemukan di PATH maupun C:\laragon\bin\php\
)
:done_server
pause
