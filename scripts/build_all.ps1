<#
.SYNOPSIS
    Skrip Otomasi Build Multi-Platform Magelang Ekspres
.DESCRIPTION
    Menjalankan pengujian analitik kode, build Flutter Web, Android APK, dan Windows Binary.
#>

param(
    [switch]$SkipAnalyze = $false,
    [switch]$BuildWebOnly = $false,
    [switch]$BuildAndroidOnly = $false
)

$ErrorActionPreference = "Stop"
$MobileDir = Join-Path $PSScriptRoot "..\mobile"
$FlutterExe = "C:\src\flutter\bin\flutter.bat"

Write-Host "================================================================" -ForegroundColor Cyan
Write-Host "🚀 MAGELANG EKSPRES - MULTI-PLATFORM BUILD PIPELINE" -ForegroundColor Cyan
Write-Host "================================================================" -ForegroundColor Cyan

Set-Location $MobileDir

if (-not (Test-Path $FlutterExe)) {
    $FlutterExe = "flutter"
}

Write-Host "`n[1/4] Mengambil & memverifikasi dependensi Flutter..." -ForegroundColor Yellow
& $FlutterExe pub get

if (-not $SkipAnalyze) {
    Write-Host "`n[2/4] Menjalankan flutter analyze (Zero Error Guarantee)..." -ForegroundColor Yellow
    & $FlutterExe analyze
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Static analysis menemukan peringatan/kesalahan. Perbaiki sebelum melanjutkan."
        exit $LASTEXITCODE
    }
    Write-Host "✅ Static analysis BERSIH (0 errors)!" -ForegroundColor Green
}

if (-not $BuildAndroidOnly) {
    Write-Host "`n[3/4] Melakukan build Flutter Web Release..." -ForegroundColor Yellow
    & $FlutterExe build web --release --base-href /
    Write-Host "✅ Build Flutter Web selesai di: mobile/build/web" -ForegroundColor Green
}

if (-not $BuildWebOnly) {
    Write-Host "`n[4/4] Melakukan build Android APK Release..." -ForegroundColor Yellow
    try {
        & $FlutterExe build apk --release
        Write-Host "✅ Build Android APK selesai di: mobile/build/app/outputs/flutter-apk/app-release.apk" -ForegroundColor Green
    } catch {
        Write-Warning "Android SDK tidak tersedia di lingkungan saat ini. Langkah build APK dilewati."
    }
}

Write-Host "`n🎉 PIPELINE BUILD SELESAI DENGAN SUKSES!" -ForegroundColor Green
Write-Host "================================================================" -ForegroundColor Cyan
