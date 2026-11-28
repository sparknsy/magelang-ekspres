import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'supabase_config.dart';

/// Konfigurasi terpusat API dan Backend untuk Magelang Ekspres Mobile
/// - Mendukung deteksi otomatis superkilat (< 700ms paralel) antara LAN HP, Emulator, Desktop, dan Web
/// - Tidak pernah memblokir tampilan awal aplikasi
class ApiConfig {
  static const String _prefKeyCustomHost = 'me_custom_api_host';
  static const String _envApiUrl = String.fromEnvironment('API_URL', defaultValue: '');

  static String _currentBaseUrl = '';
  static bool _hasCustomHost = false;
  static bool _isProbing = false;

  static final ValueNotifier<String> baseUrlNotifier = ValueNotifier<String>('');

  /// Inisialisasi konfigurasi API saat aplikasi dimulai (instan dari cache, lalu probe cepat paralel)
  static Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedHost = prefs.getString(_prefKeyCustomHost);

      if (savedHost != null && savedHost.trim().isNotEmpty) {
        _hasCustomHost = true;
        _setBaseUrl(_normalizeUrl(savedHost));
        debugPrint('[ApiConfig] Menggunakan host tersimpan: $_currentBaseUrl');
        return;
      }
    } catch (e) {
      debugPrint('[ApiConfig] Gagal memuat custom host: $e');
    }

    if (_envApiUrl.isNotEmpty) {
      _hasCustomHost = true;
      _setBaseUrl(_normalizeUrl(_envApiUrl));
      debugPrint('[ApiConfig] Menggunakan environment define: $_currentBaseUrl');
      return;
    }

    _setBaseUrl(_detectDefaultBaseUrl());
    debugPrint('[ApiConfig] Default API Base URL: $_currentBaseUrl');

    // Jalankan auto-discovery host backend tercepat di background (non-blocking)
    unawaited(probeFastestReachableHost());
  }

  static void _setBaseUrl(String normalized) {
    _currentBaseUrl = normalized;
    baseUrlNotifier.value = normalized;
    SupabaseConfig.activeHost = normalized
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'/api$'), '');
  }

  static String _detectDefaultBaseUrl() {
    if (kIsWeb) {
      try {
        final uri = Uri.base;
        if (uri.scheme == 'http' || uri.scheme == 'https') {
          if (uri.port == 8080) {
            return '${uri.origin}/api';
          }
          if (uri.host.isNotEmpty && uri.host != 'localhost' && uri.host != '127.0.0.1') {
            return '${uri.scheme}://${uri.host}:8080/api';
          }
        }
      } catch (_) {}
      return 'http://127.0.0.1:8080/api';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
        return 'http://127.0.0.1:8080/api';
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        // Di HP fisik, gunakan IP LAN server (bukan 10.0.2.2 yang hanya untuk emulator)
        return 'http://${SupabaseConfig.currentDeviceIp}:8080/api';
      case TargetPlatform.fuchsia:
        return 'http://127.0.0.1:8080/api';
    }
  }

  /// Probe paralel superkilat (< 750ms) untuk memilih endpoint backend lokal yang benar-benar aktif
  static Future<String> probeFastestReachableHost() async {
    if (_isProbing || _hasCustomHost) return baseUrl;
    _isProbing = true;
    try {
      final candidates = <String>{
        baseUrl,
        if (kIsWeb && (Uri.base.scheme == 'http' || Uri.base.scheme == 'https'))
          '${Uri.base.origin}/api',
        'http://${SupabaseConfig.currentDeviceIp}:8080/api',
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          'http://10.0.2.2:8080/api',
        if (kIsWeb ||
            defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux)
          'http://127.0.0.1:8080/api',
      }.toList();

      final completer = Completer<String?>();
      int pending = candidates.length;

      for (final candidate in candidates) {
        http
            .get(Uri.parse('$candidate/health'), headers: const {'Accept': 'application/json'})
            .timeout(const Duration(milliseconds: 750))
            .then((res) {
          if (res.statusCode == 200 && !completer.isCompleted) {
            completer.complete(candidate);
          }
        }).catchError((_) {}).whenComplete(() {
          pending--;
          if (pending == 0 && !completer.isCompleted) {
            completer.complete(null);
          }
        });
      }

      final fastest = await completer.future;
      if (fastest != null && fastest != _currentBaseUrl) {
        _setBaseUrl(fastest);
        debugPrint('[ApiConfig] Host backend aktif tercepat ditemukan: $fastest');
      }
      return baseUrl;
    } finally {
      _isProbing = false;
    }
  }

  /// URL dasar API aktif (contoh: `http://192.168.1.9:8080/api`)
  static String get baseUrl {
    if (_currentBaseUrl.isEmpty) {
      _setBaseUrl(_detectDefaultBaseUrl());
    }
    return _currentBaseUrl;
  }

  /// Host server tanpa `/api` (contoh: `http://192.168.1.9:8080`)
  static String get serverOrigin {
    final base = baseUrl;
    if (base.endsWith('/api')) {
      return base.substring(0, base.length - 4);
    }
    return base;
  }

  /// Simpan host kustom dari halaman Pengaturan
  static Future<void> setCustomHost(String host) async {
    final normalized = _normalizeUrl(host);
    _hasCustomHost = true;
    _setBaseUrl(normalized);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyCustomHost, normalized);
    } catch (e) {
      debugPrint('[ApiConfig] Gagal menyimpan custom host: $e');
    }
  }

  /// Reset host ke default sistem & deteksi ulang otomatis
  static Future<void> resetToDefault() async {
    _hasCustomHost = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKeyCustomHost);
    } catch (_) {}
    _setBaseUrl(_detectDefaultBaseUrl());
    unawaited(probeFastestReachableHost());
  }

  static String _normalizeUrl(String raw) {
    var url = raw.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.endsWith('/api')) {
      url = '$url/api';
    }
    return url;
  }

  /// Resolusi URL PDF untuk e-paper agar selalu valid baik relatif maupun absolut
  static String resolvePdfUrl(String? rawUrl, {String? id}) {
    if (rawUrl == null || rawUrl.trim().isEmpty) {
      if (id != null && id.isNotEmpty) {
        return '$baseUrl/download-pdf?type=epaper&id=$id';
      }
      return '';
    }

    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      if (trimmed.contains(':8080')) {
        return trimmed.replaceFirst(
          RegExp(r'http://(127\.0\.0\.1|localhost|192\.168\.\d+\.\d+|10\.0\.2\.2):8080'),
          serverOrigin,
        );
      }
      return trimmed;
    }

    var clean = trimmed;
    while (clean.startsWith('../')) {
      clean = clean.substring(3);
    }
    if (clean.startsWith('./')) {
      clean = clean.substring(2);
    }
    if (!clean.startsWith('/')) {
      clean = '/$clean';
    }
    return '$serverOrigin$clean';
  }

  /// Resolusi URL Gambar agar selalu valid
  static String resolveImageUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) {
      return 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600&q=75';
    }

    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      if (trimmed.contains(':8080')) {
        return trimmed.replaceFirst(
          RegExp(r'http://(127\.0\.0\.1|localhost|192\.168\.\d+\.\d+|10\.0\.2\.2):8080'),
          serverOrigin,
        );
      }
      return trimmed;
    }

    var clean = trimmed;
    while (clean.startsWith('../')) {
      clean = clean.substring(3);
    }
    if (clean.startsWith('./')) {
      clean = clean.substring(2);
    }
    if (!clean.startsWith('/')) {
      clean = '/$clean';
    }
    return '$serverOrigin$clean';
  }

  /// Standar HTTP Headers
  static Map<String, String> get headers => const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };
}
