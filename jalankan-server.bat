@echo off
title Magelang Ekspres - Server Terpadu (API + Portal + Admin)
for /f "tokens=4" %%a in ('route print ^| findstr 0.0.0.0.*0.0.0.0 ^| findstr /v "Default"') do set IP=%%a
if "%IP%"=="" set IP=192.168.1.9
echo =====================================================================
echo   MAGELANG EKSPRES - SERVER TERPADU (SUPER KILAT)
echo =====================================================================
echo.
echo   AKSES DARI KOMPUTER INI (LAPTOP/PC):
echo   - Portal Berita Pembaca : http://localhost:8080/portal-web/
echo   - Dashboard Admin Redaksi: http://localhost:8080/admin-web/
echo   - Aplikasi Mobile Web   : http://localhost:8080/mobile-web/
echo   - Endpoint REST API     : http://localhost:8080/api/health
echo.
echo   AKSES DARI PERANGKAT SAAT INI (HP / TABLET DI WI-FI):
echo   - Portal Berita Pembaca : http://%IP%:8080/portal-web/
echo   - Dashboard Admin Redaksi: http://%IP%:8080/admin-web/
echo   - Aplikasi Mobile Web   : http://%IP%:8080/mobile-web/
echo   - Endpoint REST API     : http://%IP%:8080/api/health
echo.
echo =====================================================================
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
