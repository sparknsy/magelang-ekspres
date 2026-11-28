@echo off
title MAGELANG EKSPRES - PANDUAN JALANKAN FLUTTER
cls
echo =====================================================================
echo         MAGELANG EKSPRES - PENGELOLA APLIKASI FLUTTER MOBILE
echo =====================================================================
echo.
echo Pilih aksi yang ingin Anda jalankan:
echo [1] Jalankan di Browser Google Chrome (flutter run -d chrome)
echo [2] Jalankan di HP Android via Kabel USB (flutter run)
echo [3] Build File APK Android Siap Pasang (.apk)
echo [4] Periksa Masalah Kode (dart analyze)
echo [5] Keluar
echo.
set /p opt="Ketik nomor pilihan (1/2/3/4/5) lalu tekan Enter: "

cd /d "%~dp0mobile"

if "%opt%"=="1" (
    echo.
    echo Menjalankan Flutter di Chrome...
    C:\src\flutter\bin\flutter.bat run -d chrome
    goto selesai
)

if "%opt%"=="2" (
    echo.
    echo Memeriksa perangkat Android yang terhubung...
    C:\src\flutter\bin\flutter.bat devices
    echo.
    echo Menjalankan aplikasi ke HP Android...
    C:\src\flutter\bin\flutter.bat run
    goto selesai
)

if "%opt%"=="3" (
    echo.
    echo Sedang mem-build APK Android Release...
    C:\src\flutter\bin\flutter.bat build apk --release
    echo.
    echo Lokasi File APK Jadi:
    echo %~dp0mobile\build\app\outputs\flutter-apk\app-release.apk
    goto selesai
)

if "%opt%"=="4" (
    echo.
    echo Memeriksa kode Dart/Flutter...
    C:\src\flutter\bin\cache\dart-sdk\bin\dart.exe analyze .
    goto selesai
)

:selesai
echo.
echo Selesai.
pause
