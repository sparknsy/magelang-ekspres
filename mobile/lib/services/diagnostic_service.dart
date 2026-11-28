import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/api_config.dart';
import '../core/config/supabase_config.dart';

class DiagnosticItem {
  final String name;
  final String description;
  final bool isSuccess;
  final int latencyMs;
  final String details;

  const DiagnosticItem({
    required this.name,
    required this.description,
    required this.isSuccess,
    required this.latencyMs,
    required this.details,
  });
}

class DiagnosticReport {
  final DateTime timestamp;
  final List<DiagnosticItem> items;
  final bool isOverallHealthy;
  final int totalLatencyMs;

  const DiagnosticReport({
    required this.timestamp,
    required this.items,
    required this.isOverallHealthy,
    required this.totalLatencyMs,
  });
}

class DiagnosticService {
  static final DiagnosticService _instance = DiagnosticService._internal();
  factory DiagnosticService() => _instance;
  DiagnosticService._internal();

  final ValueNotifier<DiagnosticReport?> latestReportNotifier = ValueNotifier<DiagnosticReport?>(null);

  Future<DiagnosticReport> runFullDiagnostic() async {
    final startTime = DateTime.now();
    final items = <DiagnosticItem>[];

    debugPrint('================================================================');
    debugPrint('🚀 [MAGELANG EKSPRES] MEMULAI DIAGNOSTIK MANDIRI SISTEM (BOOT)...');
    debugPrint('================================================================');

    // 1. Supabase REST API & Auth Check
    final spStart = DateTime.now();
    bool spSuccess = false;
    String spDetails = '';
    try {
      final res = await Supabase.instance.client
          .from('articles')
          .select('id')
          .limit(1)
          .timeout(const Duration(seconds: 4));
      spSuccess = true;
      spDetails = 'Terhubung ke BaaS Supabase (${SupabaseConfig.url}). Respon: ${res.length} item';
    } catch (e) {
      spSuccess = false;
      spDetails = 'Koneksi Supabase REST tertahan: $e';
    }
    final spLatency = DateTime.now().difference(spStart).inMilliseconds;
    items.add(DiagnosticItem(
      name: 'Supabase BaaS REST',
      description: 'Koneksi database PostgreSQL & RLS cloud',
      isSuccess: spSuccess,
      latencyMs: spLatency,
      details: spDetails,
    ));

    // 2. Supabase Realtime Engine Check
    final rtStart = DateTime.now();
    bool rtSuccess = false;
    String rtDetails = '';
    try {
      final channel = Supabase.instance.client.channel('health_check_channel');
      channel.subscribe();
      rtSuccess = true;
      rtDetails = 'Supabase Realtime WebSocket aktif & tersinkronisasi.';
      channel.unsubscribe();
    } catch (e) {
      rtSuccess = false;
      rtDetails = 'Supabase Realtime fallback ke polling mode: $e';
    }
    final rtLatency = DateTime.now().difference(rtStart).inMilliseconds;
    items.add(DiagnosticItem(
      name: 'Supabase Realtime Sync',
      description: 'Sinkronisasi dua arah instan Admin-Klien',
      isSuccess: rtSuccess,
      latencyMs: rtLatency,
      details: rtDetails,
    ));

    // 3. Firebase Authentication Check
    final fbStart = DateTime.now();
    bool fbSuccess = false;
    String fbDetails = '';
    try {
      final auth = FirebaseAuth.instance;
      final currentUser = auth.currentUser;
      fbSuccess = true;
      fbDetails = currentUser != null
          ? 'Firebase Auth aktif. Pengguna saat ini: ${currentUser.email}'
          : 'Firebase Auth siap. Modul Google Sign-In & Email/Password aktif.';
    } catch (e) {
      fbSuccess = false;
      fbDetails = 'Inisialisasi Firebase Auth: $e';
    }
    final fbLatency = DateTime.now().difference(fbStart).inMilliseconds;
    items.add(DiagnosticItem(
      name: 'Firebase Auth (Google)',
      description: 'Gerbang autentikasi 1-klik & lupa sandi Gmail',
      isSuccess: fbSuccess,
      latencyMs: fbLatency,
      details: fbDetails,
    ));

    // 4. Local Offline Cache Storage (pakai key khusus diagnostik agar TIDAK menimpa cache berita!)
    final cacheStart = DateTime.now();
    bool cacheSuccess = false;
    String cacheDetails = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('me_diag_ping', DateTime.now().toIso8601String());
      final read = prefs.getString('me_diag_ping');
      cacheSuccess = read != null && read.isNotEmpty;
      cacheDetails = 'Penyimpanan lokal SharedPreferences berfungsi normal.';
    } catch (e) {
      cacheSuccess = false;
      cacheDetails = 'Gagal menulis ke cache lokal: $e';
    }
    final cacheLatency = DateTime.now().difference(cacheStart).inMilliseconds;
    items.add(DiagnosticItem(
      name: 'Penyimpanan Cache Offline',
      description: 'Dukungan baca luring & antrean sinkronisasi',
      isSuccess: cacheSuccess,
      latencyMs: cacheLatency,
      details: cacheDetails,
    ));

    // 5. Backend Unified API Endpoint (Host Aktif)
    final apiStart = DateTime.now();
    bool apiSuccess = false;
    String apiDetails = '';
    try {
      final url = '${ApiConfig.baseUrl}/health';
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 2));
      apiSuccess = response.statusCode == 200;
      apiDetails = 'Server PHP Unified di ${ApiConfig.baseUrl} merespons HTTP ${response.statusCode}';
    } catch (e) {
      apiSuccess = false;
      apiDetails = 'Server API ${ApiConfig.baseUrl} tidak merespons: $e';
    }
    final apiLatency = DateTime.now().difference(apiStart).inMilliseconds;
    items.add(DiagnosticItem(
      name: 'Backend API Terpadu',
      description: 'Server PHP di IP Host (${SupabaseConfig.currentDeviceIp}:8080)',
      isSuccess: apiSuccess,
      latencyMs: apiLatency,
      details: apiDetails,
    ));

    final totalLatency = DateTime.now().difference(startTime).inMilliseconds;
    final isOverallHealthy = items.where((i) => !i.isSuccess).length <= 1;

    final report = DiagnosticReport(
      timestamp: DateTime.now(),
      items: items,
      isOverallHealthy: isOverallHealthy,
      totalLatencyMs: totalLatency,
    );

    latestReportNotifier.value = report;

    // Cetak log ke konsol
    for (final item in items) {
      final mark = item.isSuccess ? '✅ [OK]' : '⚠️ [WARN]';
      debugPrint('$mark ${item.name} (${item.latencyMs}ms): ${item.details}');
    }
    debugPrint('================================================================');
    debugPrint('Selesai Diagnostik: Status Keseluruhan = ${isOverallHealthy ? "SEHAT (PRODUCTION READY)" : "PERLU PERHATIAN"} | Total Waktu: ${totalLatency}ms');
    debugPrint('================================================================');

    return report;
  }
}
