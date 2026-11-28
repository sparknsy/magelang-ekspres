import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/api_config.dart';
import 'core/config/firebase_config.dart';
import 'core/config/supabase_config.dart';
import 'core/network/connection_state_manager.dart';
import 'screens/home_shell.dart';
import 'services/article_service.dart';
import 'services/auth_session_service.dart';
import 'services/epaper_service.dart';
import 'services/saved_service.dart';
import 'services/subscription_service.dart';
import 'services/supabase_realtime_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Render frame pertama seketika tanpa blokir jaringan agar opening mulus 60fps
  runApp(const MagelangExpresApp());

  // 2. Jalankan inisialisasi latar belakang setelah frame pertama selesai digambar
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_initBackgroundServices());
  });
}

Future<void> _initBackgroundServices() async {
  // Fase 1: Konfigurasi lokal superkilat (pdfrx dimuat lazy saat E-Paper dibuka)
  await Future.wait([
    ApiConfig.initialize().catchError((_) {}),
    SavedService.initialize().catchError((_) {}),
    SubscriptionService.initialize().catchError((_) {}),
    AuthSessionService.initialize().catchError((_) {}),
  ]);

  // Fase 2: Muat cache artikel & e-paper instan + segarkan dari backend
  unawaited(ArticleService.warmCacheAndRefresh());
  unawaited(EpaperService.warmCacheAndRefresh());

  // Beri jeda singkat 300ms agar animasi/interaksi awal tetap mulus sebelum SDK cloud aktif
  await Future<void>.delayed(const Duration(milliseconds: 300));

  // Fase 3: Inisialisasi layanan cloud (Firebase & Supabase) secara paralel non-blocking
  await Future.wait([
    FirebaseConfig.initialize().catchError((e) {
      debugPrint('[main] Firebase init warning: $e');
      return null;
    }),
    Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    ).catchError((e) {
      debugPrint('[main] Supabase init warning: $e');
      return Supabase.instance;
    }),
  ]);

  // Fase 4: Sinkronisasi realtime hemat daya
  try {
    ConnectionStateManager().startMonitoring();
    final realtimeService = SupabaseRealtimeService();
    await realtimeService.initialize();
    realtimeService.startRealtimeBackgroundSync();
  } catch (e) {
    debugPrint('[main] Realtime init warning: $e');
  }
}

class MagelangExpresApp extends StatefulWidget {
  const MagelangExpresApp({super.key});

  @override
  State<MagelangExpresApp> createState() => MagelangExpresAppState();

  static MagelangExpresAppState of(BuildContext context) =>
      context.findAncestorStateOfType<MagelangExpresAppState>()!;
}

class MagelangExpresAppState extends State<MagelangExpresApp> {
  ThemeMode themeMode = ThemeMode.light;
  double fontScale = 1.0;

  // Cache ThemeData sekali saja agar build() tidak pernah mengunduh/re-build font berulang di HP
  static final ThemeData _lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0F172A),
      primary: const Color(0xFF0F172A),
      secondary: const Color(0xFF135CA8),
      surface: Colors.white,
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: const Color(0xFFF8FAFC),
    appBarTheme: const AppBarTheme(
      elevation: 0,
      backgroundColor: Colors.white,
      foregroundColor: Color(0xFF0F172A),
    ),
  );

  static final ThemeData _darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF135CA8),
      primary: const Color(0xFF38BDF8),
      secondary: const Color(0xFF0284C7),
      surface: const Color(0xFF0F172A),
      brightness: Brightness.dark,
    ),
    scaffoldBackgroundColor: const Color(0xFF090D16),
    appBarTheme: const AppBarTheme(
      elevation: 0,
      backgroundColor: Color(0xFF0F172A),
      foregroundColor: Colors.white,
    ),
  );

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isDark = prefs.getBool('app_theme_dark');
      final scale = prefs.getDouble('app_font_scale');
      if (mounted) {
        setState(() {
          if (isDark != null) {
            themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
          }
          if (scale != null && scale >= 0.8 && scale <= 1.4) {
            fontScale = scale;
          }
        });
      }
    } catch (_) {}
  }

  void toggleTheme(bool dark) {
    setState(() {
      themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    });
    SharedPreferences.getInstance()
        .then((p) => p.setBool('app_theme_dark', dark))
        .catchError((_) => false);
  }

  void setFontScale(double scale) {
    setState(() {
      fontScale = scale;
    });
    SharedPreferences.getInstance()
        .then((p) => p.setDouble('app_font_scale', scale))
        .catchError((_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Magelang Ekspres',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(fontScale),
          ),
          child: child!,
        );
      },
      home: const HomeShell(),
    );
  }
}
