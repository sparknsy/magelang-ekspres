#!/usr/bin/env bash
# ==============================================================================
# Script Deploy Flutter Web - Magelang Ekspres
# ==============================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOBILE_DIR="$SCRIPT_DIR/../mobile"
PUBLIC_DIR="$SCRIPT_DIR/../backend/public"

echo "=== Memulai Build Flutter Web Magelang Ekspres ==="
cd "$MOBILE_DIR"

flutter pub get
flutter analyze
flutter build web --release --base-href /

echo "=== Menyalin build web ke direktori hosting ==="
if [ -d "$PUBLIC_DIR" ]; then
    mkdir -p "$PUBLIC_DIR/app"
    cp -r build/web/* "$PUBLIC_DIR/app/"
    echo "✅ Aplikasi Web berhasil disebarkan ke: $PUBLIC_DIR/app"
fi

echo "=== Selesai Deploy Web ==="
