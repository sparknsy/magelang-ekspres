import 'dart:async';
import 'package:flutter/material.dart';
import 'home_shell.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _scaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: const Interval(0.0, 0.8, curve: Curves.easeIn)),
    );

    _slideAnimation = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    _animController.forward();

    // Durasi splash screen superkilat (< 0.5 detik) agar aplikasi langsung siap dipakai
    _navTimer = Timer(const Duration(milliseconds: 450), _navigateToHome);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage('assets/images/logo-aplikasi.png'), context);
  }

  void _navigateToHome() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => const HomeShell(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Background Gradient Mewah & Modern (Deep Navy Atmosphere)
    final bgGradient = isDark
        ? const LinearGradient(
            colors: [Color(0xFF060B14), Color(0xFF0B192C), Color(0xFF040810)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          )
        : const LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFFF0F5FA), Color(0xFFE2EBF5)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          );

    final titleColor = isDark ? Colors.white : const Color(0xFF0C2542);
    final accentCyan = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final metaColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Scaffold(
      body: Stack(
        children: [
          // 1. Kanvas Gradasi Latar Belakang
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(gradient: bgGradient),
          ),

          // 2. Efek Ambient Glow Halus di Tengah
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    (isDark ? const Color(0xFF0284C7) : const Color(0xFF38BDF8))
                        .withValues(alpha: isDark ? 0.16 : 0.20),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 1.0],
                ),
              ),
            ),
          ),

          // 3. Konten Utama Terpusat Secara Proporsional
          SafeArea(
            child: SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: Column(
                children: [
                  const Spacer(flex: 3),

                  // Bagian Logo & Identitas Media
                  AnimatedBuilder(
                    animation: _animController,
                    builder: (context, child) {
                      return FadeTransition(
                        opacity: _fadeAnimation,
                        child: SlideTransition(
                          position: _slideAnimation,
                          child: Transform.scale(
                            scale: _scaleAnimation.value,
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // LOGO UTAMA: Tampil Bersih, Posisi Pas, TANPA BORDER
                        Container(
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.14),
                                blurRadius: 28,
                                spreadRadius: 2,
                                offset: const Offset(0, 10),
                              ),
                              if (isDark)
                                BoxShadow(
                                  color: const Color(0xFF38BDF8).withValues(alpha: 0.12),
                                  blurRadius: 24,
                                  offset: const Offset(0, 2),
                                ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: Image.asset(
                              'assets/images/logo-aplikasi.png',
                              width: 104,
                              height: 104,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 104,
                                height: 104,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF102A43),
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  'ME',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 36,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),

                        // Kapsul Kategori Minimalis
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: accentCyan.withValues(alpha: isDark ? 0.15 : 0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'KORAN DIGITAL & PORTAL BERITA',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: accentCyan,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Nama Masthead MAGELANG EKSPRES
                        Text(
                          'MAGELANG EKSPRES',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                            color: titleColor,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 5),

                        // Slogan Resmi (Merah Tebal Miring Resmi)
                        const Text(
                          'Akurat, Terpercaya, dan Menginspirasi',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFDC2626),
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(flex: 3),

                  // 4. Indikator Loading Modern Minimalis
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Smooth Slim Progress Indicator
                      SizedBox(
                        width: 36,
                        height: 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            backgroundColor: metaColor.withValues(alpha: 0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(accentCyan),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Memuat Edisi Hari Ini...',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: metaColor,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'PT Wahana Semesta Magelang Digital',
                        style: TextStyle(
                          fontSize: 9.5,
                          color: metaColor.withValues(alpha: 0.65),
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
