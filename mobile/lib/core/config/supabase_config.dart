import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SupabaseConfig {
  static const String url = 'https://dcxvcnfucvaolilvfaem.supabase.co';
  static const String publishableKey = 'sb_publishable_D1m-9Pdbj3P5MOzxKPvheA_vy4eySXF';
  
  // Backend API base URL - Perangkat saat ini (Device IP)
  static const String currentDeviceIp = '192.168.1.9';
  static String activeHost = '192.168.1.9:8080';

  static Future<void> loadSavedHost() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('custom_backend_host');
      if (saved != null && saved.trim().isNotEmpty) {
        activeHost = saved.trim();
      }
    } catch (_) {}
  }

  static Future<void> setActiveHost(String host) async {
    final clean = host.replaceAll('http://', '').replaceAll('https://', '').replaceAll('/api', '').replaceAll('/', '').trim();
    if (clean.isNotEmpty) {
      activeHost = clean;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('custom_backend_host', clean);
      } catch (_) {}
    }
  }

  static String get apiBaseUrl {
    if (kIsWeb) {
      try {
        final host = Uri.base.host;
        final port = Uri.base.port;
        if (port == 8080) {
          return '${Uri.base.origin}/api';
        }
        if (host.isNotEmpty && host != 'localhost' && host != '127.0.0.1') {
          return 'http://$host:8080/api';
        }
      } catch (_) {}
      return 'http://127.0.0.1:8080/api';
    }
    return 'http://$activeHost/api';
  }
  
  // Brand info
  static const String appName = 'Magelang Ekspres';
  static const String appDownloadName = 'Koran Digital ME';
  static const String tagline = 'Portal Berita & E-Paper Digital Magelang';
  static const String instagram = 'https://www.instagram.com/magelangekspres.id';
  static const String phone = '(0293) 310846';
  static const String address = 'Jl. Ahmad Yani No.348, Kedungsari, Kec. Magelang Utara, Kota Magelang, Jawa Tengah 59155';
  static const String operatingHours = 'Senin – Jumat 09.00 – 16.00 WIB';
  
  // QRIS Payment
  static const String qrisMerchant = 'PT Wahana Semesta Magelang Digital';
  static const String qrisBankAccount = '185-00-0396800-2';
  static const String qrisBankName = 'Mandiri Magelang';
  static const int subscriptionPrice = 25000;
}
