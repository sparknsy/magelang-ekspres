import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/api_config.dart';
import 'saved_service.dart';
import 'subscription_service.dart';

/// Pengelola sesi autentikasi terpadu (Backend PHP API + Supabase + Firebase Google)
/// Memastikan login, register, Google sign-in, bookmark, dan status VIP selalu sinkron realtime
class AuthSessionService {
  static const String _prefSessionKey = 'me_unified_user_session_v2';
  static const String _prefTokenKey = 'me_unified_auth_token_v2';
  static const String _prefAvatarPrefix = 'me_profile_avatar_b64_v1_';

  static final ValueNotifier<Map<String, dynamic>?> currentUserNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  static final ValueNotifier<Uint8List?> avatarBytesNotifier =
      ValueNotifier<Uint8List?>(null);

  static String? _authToken;
  static bool _initialized = false;

  static Map<String, dynamic>? get currentUser => currentUserNotifier.value;
  static String? get authToken => _authToken;
  static bool get isLoggedIn => currentUserNotifier.value != null;
  static Uint8List? get avatarBytes => avatarBytesNotifier.value;

  static String _avatarStorageKey([String? emailOverride]) {
    final e = (emailOverride ?? currentEmail ?? '').trim().toLowerCase();
    return '$_prefAvatarPrefix${e.isNotEmpty ? e : 'guest'}';
  }

  /// Muat foto profil lokal dari perangkat (0 ms instan)
  static Future<void> loadLocalAvatar([String? emailOverride]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final b64 = prefs.getString(_avatarStorageKey(emailOverride));
      if (b64 != null && b64.isNotEmpty) {
        avatarBytesNotifier.value = base64Decode(b64);
      } else {
        avatarBytesNotifier.value = null;
      }
    } catch (_) {
      avatarBytesNotifier.value = null;
    }
  }

  /// Validasi aman & simpan foto profil dari perangkat (JPEG/PNG/WebP, maks 1.5 MB) + sinkron ke backend
  static Future<String?> saveProfileAvatar(Uint8List bytes) async {
    if (bytes.length < 16) {
      return 'File foto tidak valid atau kosong.';
    }
    if (bytes.length > 1600000) {
      return 'Ukuran foto terlalu besar (maksimal 1.5 MB).';
    }

    // Validasi magic bytes gambar agar aman
    String? mime;
    if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      mime = 'image/jpeg';
    } else if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      mime = 'image/png';
    } else if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      mime = 'image/webp';
    }
    if (mime == null) {
      return 'Format foto harus JPG, PNG, atau WebP.';
    }

    final b64 = base64Encode(bytes);
    avatarBytesNotifier.value = bytes;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_avatarStorageKey(), b64);
    } catch (_) {}

    // Sinkronkan ke backend PHP secara aman di background jika user login
    final email = currentEmail;
    if (email != null && email.isNotEmpty) {
      unawaited(_syncAvatarUploadToBackend(email, 'data:$mime;base64,$b64'));
    }
    return null;
  }

  static Future<void> _syncAvatarUploadToBackend(String email, String dataUri) async {
    try {
      final res = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/profile/avatar'),
            headers: {
              ...ApiConfig.headers,
              if (_authToken != null && _authToken!.isNotEmpty)
                'Authorization': 'Bearer $_authToken',
            },
            body: jsonEncode({'email': email, 'image_base64': dataUri}),
          )
          .timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final json = jsonDecode(res.body);
        final url = json['data']?['photo_url']?.toString();
        if (url != null && url.isNotEmpty && currentUserNotifier.value != null) {
          final updated = Map<String, dynamic>.from(currentUserNotifier.value!)
            ..['photo_url'] = url;
          currentUserNotifier.value = updated;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_prefSessionKey, jsonEncode(updated));
        }
      }
    } catch (_) {}
  }

  /// Hapus foto profil dari perangkat & backend dengan aman
  static Future<void> deleteProfileAvatar() async {
    avatarBytesNotifier.value = null;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_avatarStorageKey());
      if (currentUserNotifier.value != null) {
        final updated = Map<String, dynamic>.from(currentUserNotifier.value!)
          ..['photo_url'] = '';
        currentUserNotifier.value = updated;
        await prefs.setString(_prefSessionKey, jsonEncode(updated));
      }
    } catch (_) {}

    final email = currentEmail;
    if (email != null && email.isNotEmpty) {
      try {
        await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/profile/avatar/delete'),
              headers: {
                ...ApiConfig.headers,
                if (_authToken != null && _authToken!.isNotEmpty)
                  'Authorization': 'Bearer $_authToken',
              },
              body: jsonEncode({'email': email}),
            )
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  static String? get currentEmail {
    final localEmail = currentUserNotifier.value?['email']?.toString().trim();
    if (localEmail != null && localEmail.isNotEmpty) return localEmail;
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  /// Muat sesi tersimpan secara instan dari SharedPreferences (0 ms), lalu verifikasi di background
  static Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      _authToken = prefs.getString(_prefTokenKey);
      final raw = prefs.getString(_prefSessionKey);
      if (raw != null && raw.isNotEmpty) {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        currentUserNotifier.value = map;
      } else {
        // Cek apakah ada sesi Supabase yang sudah aktif
        try {
          final spUser = Supabase.instance.client.auth.currentUser;
          if (spUser != null) {
            currentUserNotifier.value = {
              'id': spUser.id,
              'email': spUser.email ?? '',
              'full_name': spUser.userMetadata?['full_name'] ??
                  (spUser.email?.split('@').first ?? 'Tamu'),
              'username': spUser.userMetadata?['username'] ?? '',
              'phone': spUser.phone ?? '',
              'role': 'reader',
              'provider': 'supabase',
            };
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[AuthSessionService] Init warning: $e');
    }

    // Muat foto profil lokal secara instan & sinkronkan status VIP secara non-blocking
    await loadLocalAvatar();
    final email = currentEmail;
    if (email != null && email.isNotEmpty) {
      unawaited(syncStatusWithBackend(email));
    }
  }

  /// Simpan sesi aktif ke memori & SharedPreferences
  static Future<void> setSession(Map<String, dynamic> user, {String? token}) async {
    final normalized = Map<String, dynamic>.from(user);
    currentUserNotifier.value = normalized;
    if (token != null && token.isNotEmpty) {
      _authToken = token;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSessionKey, jsonEncode(normalized));
      if (_authToken != null) {
        await prefs.setString(_prefTokenKey, _authToken!);
      }
    } catch (_) {}

    final isSub = normalized['is_subscribed'] == true ||
        normalized['is_vip'] == true ||
        normalized['role'] == 'super_admin' ||
        normalized['role'] == 'admin';
    if (isSub) {
      final expStr = normalized['subscription_expires_at']?.toString();
      await SubscriptionService.setVip(
        true,
        expiryDate: expStr != null ? DateTime.tryParse(expStr) : null,
      );
    }

    final email = normalized['email']?.toString() ?? '';
    await loadLocalAvatar(email);
    if (email.isNotEmpty) {
      unawaited(SavedService.initialize(userEmail: email));
      unawaited(syncStatusWithBackend(email));
    }
  }

  /// Login via Backend PHP `/api/auth/login`
  static Future<Map<String, dynamic>> loginViaBackend({
    required String email,
    required String password,
  }) async {
    final res = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/auth/login'),
          headers: ApiConfig.headers,
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
          }),
        )
        .timeout(const Duration(milliseconds: 2500));

    final body = jsonDecode(res.body);
    if (res.statusCode == 200 && body is Map && body['success'] == true) {
      final data = body['data'] as Map<String, dynamic>? ?? {};
      final user = Map<String, dynamic>.from(data['user'] as Map? ?? {});
      final token = (data['access_token'] ?? data['token'] ?? '').toString();
      await setSession(user, token: token);
      return user;
    }

    final message = (body is Map ? body['message'] : null)?.toString() ??
        'Email atau kata sandi tidak valid.';
    throw Exception(message);
  }

  /// Registrasi via Backend PHP `/api/auth/register`
  static Future<Map<String, dynamic>> registerViaBackend({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    final res = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/auth/register'),
          headers: ApiConfig.headers,
          body: jsonEncode({
            'full_name': fullName.trim(),
            'username': username.trim().toLowerCase(),
            'email': email.trim(),
            'password': password,
          }),
        )
        .timeout(const Duration(milliseconds: 2500));

    final body = jsonDecode(res.body);
    if ((res.statusCode == 200 || res.statusCode == 201) &&
        body is Map &&
        body['success'] == true) {
      final data = body['data'] as Map<String, dynamic>? ?? {};
      final user = Map<String, dynamic>.from(data['user'] as Map? ?? {});
      final token = (data['access_token'] ?? data['token'] ?? '').toString();
      await setSession(user, token: token);
      return user;
    }

    final message = (body is Map ? body['message'] : null)?.toString() ??
        'Pendaftaran gagal. Silakan periksa data Anda.';
    throw Exception(message);
  }

  /// Sinkronisasi status langganan VIP & favorit dengan Backend secara realtime
  static Future<void> syncStatusWithBackend(String email) async {
    if (email.trim().isEmpty) return;
    try {
      final headers = <String, String>{
        ...ApiConfig.headers,
        if (_authToken != null && _authToken!.isNotEmpty)
          'Authorization': 'Bearer $_authToken',
      };
      final res = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}/subscriptions/check?email=${Uri.encodeComponent(email.trim())}',
            ),
            headers: headers,
          )
          .timeout(const Duration(milliseconds: 2000));

      if (res.statusCode == 200) {
        final json = jsonDecode(res.body);
        if (json is Map && json['success'] == true && json['data'] is Map) {
          final data = Map<String, dynamic>.from(json['data'] as Map);
          final isSub = data['is_subscribed'] == true;
          final expStr = data['expires_at']?.toString();
          await SubscriptionService.setVip(
            isSub,
            expiryDate: expStr != null ? DateTime.tryParse(expStr) : null,
          );

          final cur = currentUserNotifier.value;
          if (cur != null) {
            final updated = Map<String, dynamic>.from(cur)
              ..['is_subscribed'] = isSub
              ..['subscription_status'] = data['subscription_status'] ?? (isSub ? 'active' : 'none')
              ..['subscription_expires_at'] = expStr;
            currentUserNotifier.value = updated;
          }
        }
      }
    } catch (_) {}
  }

  /// Keluar akun & bersihkan sesi + slot perangkat di backend
  static Future<void> signOut() async {
    final email = currentEmail;
    try {
      if (email != null && email.isNotEmpty) {
        await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/auth/logout'),
              headers: {
                ...ApiConfig.headers,
                if (_authToken != null) 'Authorization': 'Bearer $_authToken',
              },
              body: jsonEncode({'email': email}),
            )
            .timeout(const Duration(milliseconds: 1500));
      }
    } catch (_) {}

    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}

    _authToken = null;
    currentUserNotifier.value = null;
    await SubscriptionService.setVip(false);
    await loadLocalAvatar('');

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefSessionKey);
      await prefs.remove(_prefTokenKey);
    } catch (_) {}
  }
}
