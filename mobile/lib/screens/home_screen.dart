import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/epaper_service.dart';
import '../services/subscription_service.dart';
import '../widgets/app_brand_header.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenIssue,
    this.onOpenArticle,
    this.onOpenPremium,
    this.onOpenSearch,
  });

  final ValueChanged<Map<String, dynamic>> onOpenIssue;
  final ValueChanged<Map<String, String>>? onOpenArticle;
  final VoidCallback? onOpenPremium;
  final VoidCallback? onOpenSearch;

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  final ScrollController scrollController = ScrollController();

  final GlobalKey epaperKey = GlobalKey();
  final GlobalKey redaksiKey = GlobalKey();

  String get formattedCurrentDate {
    final now = DateTime.now();
    const days = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
    const months = [
      '', 'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
    ];
    return '${days[now.weekday % 7]}, ${now.day} ${months[now.month]} ${now.year}';
  }

  @override
  void initState() {
    super.initState();
    EpaperService.publicationsNotifier.addListener(_onDataUpdated);
    SubscriptionService.isVipNotifier.addListener(_onDataUpdated);
  }

  void _onDataUpdated() {
    if (mounted) setState(() {});
  }

  Future<void> _handleRefresh() async {
    await EpaperService.fetchPublished(forceRefresh: true);
  }

  void scrollToTarget(String section) {
    GlobalKey? targetKey;
    if (section == 'epaper') targetKey = epaperKey;
    if (section == 'redaksi') targetKey = redaksiKey;

    if (section == 'beranda') {
      scrollController.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
      return;
    }

    if (targetKey != null && targetKey.currentContext != null) {
      Scrollable.ensureVisible(
        targetKey.currentContext!,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        alignment: 0.05,
      );
    }
  }

  void _launchExternalUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    EpaperService.publicationsNotifier.removeListener(_onDataUpdated);
    SubscriptionService.isVipNotifier.removeListener(_onDataUpdated);
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const navyColor = Color(0xFF102A43);
    final cardBorder = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textSubColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final publications = EpaperService.publicationsNotifier.value;
    final top5 = publications.take(5).toList();
    final freePubs = publications.where((p) => !SubscriptionService.isEditionPremium(p)).toList();
    final displayFree = freePubs.isNotEmpty ? freePubs : publications.take(2).toList();

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: CustomScrollView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // ===================================================================
          // HEADER UTAMA PINNED (STICKY DI ATAS AGAR LOGO TIDAK HILANG SAAT SCROLL/KLIK MENU)
          // ===================================================================
          SliverAppBar(
            pinned: true,
            floating: false,
            elevation: 0.5,
            backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
            foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
            toolbarHeight: 64,
            titleSpacing: 0,
            automaticallyImplyLeading: false,
            title: const AppBrandHeader(
              showBottomDivider: false,
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            ),
          ),

          // BARIS SUB-HEADER: BUTTON SIDEBAR MENU + TANGGAL SISTEM + LANGGANAN VIP
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              color: isDark ? const Color(0xFF0F172A) : Colors.white,
              child: Row(
                      children: [
                        // Button Sidebar (Ditaruh di Bawah Logo)
                        Builder(
                          builder: (btnCtx) => InkWell(
                            onTap: () {
                              Scaffold.of(btnCtx).openDrawer();
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.menu_rounded,
                                    color: isDark ? Colors.white : navyColor,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Menu',
                                    style: TextStyle(
                                      color: isDark ? Colors.white : navyColor,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Kapsul Tanggal Aktual Sistem
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 12,
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF135CA8),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    formattedCurrentDate,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF059669),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Tombol Langganan VIP
                        ElevatedButton.icon(
                          onPressed: widget.onOpenPremium,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0C2542),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.workspace_premium,
                            color: Color(0xFFFBBF24),
                            size: 14,
                          ),
                          label: const Text(
                            'Premium',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

          // Divider Pemisah
          SliverToBoxAdapter(
            child: Divider(
              height: 1,
              thickness: 1,
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
            ),
          ),

          // ===================================================================
          // FITUR HERO EPAPER HARI INI (KOMPONEN INTERAKTIF SESUAI WEB)
          // ===================================================================
          SliverToBoxAdapter(
            child: _buildHeroEpaperSection(context, isDark),
          ),

          // ===================================================================
          // SECTION E-PAPER HARIAN UTAMA (TAMPILAN WARNA PUTIH BERSIH)
          // ===================================================================
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            sliver: SliverToBoxAdapter(
              child: Container(
                key: epaperKey,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F1E2E) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: isDark ? const Color(0xFF1E3A8A).withValues(alpha: 0.5) : const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Badge E-Paper Harian Utama
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isDark ? const Color(0xFF1E3A8A) : const Color(0xFFBAE6FD)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.menu_book_rounded, color: Color(0xFF0284C7), size: 13),
                              SizedBox(width: 5),
                              Text(
                                'E-PAPER HARIAN UTAMA',
                                style: TextStyle(
                                  color: Color(0xFF0284C7),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Koran Digital Magelang Ekspres',
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Akses edisi cetak dalam mode baca gulir cepat & nyaman khusus aplikasi Magelang Ekspres.',
                      style: TextStyle(
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Baris Header 5 Edisi Terakhir
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '5 Edisi Terakhir (Geser)',
                          style: TextStyle(
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Mode Baca Gulir',
                          style: TextStyle(
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Slider Horizontal 5 Edisi Terakhir (0 ms instan dari cache reaktif)
                    if (top5.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: Text(
                            'Belum ada edisi e-paper.',
                            style: TextStyle(
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        height: 205,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: top5.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (context, idx) {
                            final pub = top5[idx];
                            final isPremium = SubscriptionService.isEditionPremium(pub);
                            final cover = pub['cover_url']?.toString() ?? '';
                            final title = pub['title']?.toString() ?? 'Edisi #${idx + 1}';
                            final date = pub['publication_date']?.toString() ?? '';

                            return GestureDetector(
                              onTap: () => widget.onOpenIssue(pub),
                              child: Container(
                                width: 176,
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Stack(
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              const BorderRadius.vertical(top: Radius.circular(14)),
                                          child: AspectRatio(
                                            aspectRatio: 16 / 9,
                                            child: cover.isNotEmpty
                                                ? Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      ImageFiltered(
                                                        imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                                        child: CachedNetworkImage(
                                                          imageUrl: cover,
                                                          fit: BoxFit.cover,
                                                          memCacheWidth: 200,
                                                          color: Colors.black.withValues(alpha: 0.25),
                                                          colorBlendMode: BlendMode.darken,
                                                          errorWidget: (_, __, ___) =>
                                                              Container(color: const Color(0xFF0F172A)),
                                                        ),
                                                      ),
                                                      CachedNetworkImage(
                                                        imageUrl: cover,
                                                        fit: BoxFit.contain,
                                                        memCacheWidth: 360,
                                                        placeholder: (_, __) =>
                                                            _defaultCoverPlaceholder(idx + 1),
                                                        errorWidget: (_, __, ___) =>
                                                            _defaultCoverPlaceholder(idx + 1),
                                                      ),
                                                    ],
                                                  )
                                                : _defaultCoverPlaceholder(idx + 1),
                                          ),
                                        ),
                                        Positioned(
                                          top: 6,
                                          left: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(alpha: 0.72),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'Edisi #${idx + 1}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          top: 6,
                                          right: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isPremium
                                                  ? const Color(0xFFEAB308)
                                                  : const Color(0xFF10B981),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              isPremium ? 'PREMIUM' : 'GRATIS',
                                              style: TextStyle(
                                                color: isPremium ? Colors.black : Colors.white,
                                                fontSize: 8,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            date.isNotEmpty ? date : 'Edisi Terkini',
                                            style: TextStyle(
                                              color: isDark
                                                  ? const Color(0xFF94A3B8)
                                                  : const Color(0xFF64748B),
                                              fontSize: 8.5,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              height: 1.2,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(vertical: 4),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF0284C7),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            alignment: Alignment.center,
                                            child: const Text(
                                              'Baca E-Paper',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                    const SizedBox(height: 14),
                    _buildEpaperCategoryCarousel(
                      context: context,
                      isDark: isDark,
                      sectionTitle: '30 Hari Terakhir',
                      badgeText: 'Khusus Premium',
                      badgeColor: const Color(0xFF1D6FD6),
                      bannerBg: const Color(0xFF103A6E),
                      bannerTextColor: Colors.white,
                      bannerTitle: 'Langganan Magelang Ekspres Digital Premium & dapatkan akses ePaper 30 hari terakhir',
                      showSubscribeBtn: true,
                      showBuyBtnOnCards: false,
                      items: publications.isNotEmpty ? publications : displayFree,
                    ),
                    const SizedBox(height: 16),
                    _buildEpaperCategoryCarousel(
                      context: context,
                      isDark: isDark,
                      sectionTitle: 'Arsip ePaper',
                      badgeText: 'Beli Eceran',
                      badgeColor: const Color(0xFFD61F26),
                      bannerBg: const Color(0xFF0077D7),
                      bannerTextColor: Colors.white,
                      bannerTitle: 'Butuh mencari referensi artikel lama? Beli akses secara eceran edisi ePaper lama.',
                      showSubscribeBtn: false,
                      showBuyBtnOnCards: true,
                      items: publications.isNotEmpty ? publications : displayFree,
                    ),
                    const SizedBox(height: 16),
                    _buildEpaperCategoryCarousel(
                      context: context,
                      isDark: isDark,
                      sectionTitle: 'Edisi Spesial',
                      badgeText: 'Edisi Spesial',
                      badgeColor: const Color(0xFFD61F26),
                      bannerBg: const Color(0xFFFCD116),
                      bannerTextColor: const Color(0xFF0F172A),
                      bannerTitle: 'Edisi spesial harian Magelang Ekspres yang menjadi favorit pembaca.',
                      showSubscribeBtn: false,
                      showBuyBtnOnCards: true,
                      isSpecialStyle: true,
                      items: publications.isNotEmpty ? publications : displayFree,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ===================================================================
          // FOOTER RAPI & MODERN SESUAI IDENTITAS RESMI
          // ===================================================================
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  // 1. Kartu Informasi Kantor Redaksi Magelang Ekspres
                  _buildKantorRedaksiCard(context),
                  const SizedBox(height: 14),

                  // 2. Baris Tautan Cepat Layanan Digital & Media Sosial
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => _launchExternalUrl('https://magelangekspres.disway.id/kategori/kota-magelang'),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: cardBorder),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.language, color: Color(0xFF0284C7), size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  'Portal Disway ME',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => _launchExternalUrl('https://www.instagram.com/magelangekspres.id?psln=MWlldzV0bzhvdjQ3MQ=='),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: cardBorder),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.camera_alt_outlined, color: Color(0xFFE1306C), size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  'Instagram Resmi',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 3. Footer Hak Cipta & Penerbit Resmi
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'PT Wahana Semesta Magelang Digital • Disway Network',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Akurat, Terpercaya, dan Menginspirasi',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '© 2026 Magelang Ekspres • Hak Cipta Dilindungi Undang-Undang.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9,
                            color: textSubColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Widget Kotak Informasi Kantor Redaksi Magelang Ekspres
  Widget _buildKantorRedaksiCard(BuildContext context) {
    return Container(
      key: redaksiKey,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1E2E), // Warna navy elegan latar belakang
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF334155), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Baris 1: Ikon Gedung + Kantor Redaksi Magelang Ekspres + Tombol Lihat Profil ↗
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Text('🏢', style: TextStyle(fontSize: 15)),
                  SizedBox(width: 8),
                  Text(
                    'Kantor Redaksi Magelang Ekspres',
                    style: TextStyle(
                      color: Color(0xFFFBBF24), // Kuning emas
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => _showKantorRedaksiModal(context),
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Lihat Profil',
                        style: TextStyle(
                          color: Color(0xFF38BDF8), // Biru langit
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(Icons.arrow_outward, color: Color(0xFF38BDF8), size: 12),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Baris 2: Ikon Pin Lokasi + Alamat Lengkap
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('📍', style: TextStyle(fontSize: 13)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Jl. Ahmad Yani No.348, Kedungsari, Kec. Magelang Utara, Kota Magelang, Jawa Tengah 59155',
                  style: TextStyle(
                    color: Color(0xFFF8FAFC),
                    fontSize: 10.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),

          // Baris 3: Ikon Telepon & Jam Operasional
          const Row(
            children: [
              Text('📞', style: TextStyle(fontSize: 12)),
              SizedBox(width: 5),
              Text(
                'Telepon: ',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
              ),
              Text(
                '(0293) 310846',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(width: 12),
              Text('🕒', style: TextStyle(fontSize: 12)),
              SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Senin – Jumat 09.00 – 16.00 WIB',
                  style: TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontSize: 10,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Menampilkan modal profil kantor redaksi
  void _showKantorRedaksiModal(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F1E2E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text('🏢', style: TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kantor Redaksi Magelang Ekspres',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Kantor Redaksi & Penerbitan Digital Resmi',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF135CA8),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: isDark ? const Color(0xFF334155) : Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              'Alamat & Kontak:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Jl. Ahmad Yani No.348, Kedungsari, Kec. Magelang Utara, Kota Magelang, Jawa Tengah 59155\nTelepon: (0293) 310846\nJam Operasional: Senin – Jumat 09.00 – 16.00 WIB',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Dewan Redaksi & Manajemen:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '• Penerbit: PT Wahana Semesta Magelang Digital (Disway Network)\n• Pemimpin Redaksi: Wiwid Arif\n• Redaktur Pelaksana: Gatot Setia Budi\n• Rekening Resmi: Bank Mandiri 185-00-0396800-2 a/n PT Wahana Semesta Magelang Digital',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Widget Carousel Kategori Edisi dengan Banner Khusus di Sebelah Kiri (Referensi Gambar 5, 6, 7)
  Widget _buildEpaperCategoryCarousel({
    required BuildContext context,
    required bool isDark,
    required String sectionTitle,
    required String badgeText,
    required Color badgeColor,
    required Color bannerBg,
    required Color bannerTextColor,
    required String bannerTitle,
    required bool showSubscribeBtn,
    required bool showBuyBtnOnCards,
    bool isSpecialStyle = false,
    required List<Map<String, dynamic>> items,
  }) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              sectionTitle,
              style: TextStyle(
                color: titleColor,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Lihat Semua',
              style: TextStyle(
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF135CA8),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: showBuyBtnOnCards ? 268 : 235,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (ctx, idx) {
              if (idx == 0) {
                return Container(
                  width: 196,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: bannerBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badgeText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            bannerTitle,
                            style: TextStyle(
                              color: bannerTextColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                      if (showSubscribeBtn)
                        ElevatedButton(
                          onPressed: () => widget.onOpenPremium?.call(),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF54A318),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          child: const Text(
                            'Berlangganan',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isSpecialStyle ? 'KOLEKSI EDISI TEMATIK' : 'ARSIP KORAN DIGITAL',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF103A6E),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }

              final pub = items[idx - 1];
              final isEditionVip = SubscriptionService.isEditionPremium(pub);
              final cover = pub['cover_url']?.toString() ?? '';
              final title = pub['headline']?.toString() ?? pub['title']?.toString() ?? 'Edisi Digital';
              final date = pub['publication_date']?.toString() ?? 'Edisi Terkini';

              return GestureDetector(
                onTap: () => widget.onOpenIssue(pub),
                child: Container(
                  width: 172,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderCol),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Mini masthead koran
                      Container(
                        padding: const EdgeInsets.only(bottom: 4),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: Color(0xFF135CA8), width: 1.5)),
                        ),
                        child: const Center(
                          child: Text(
                            'MAGELANG EKSPRES',
                            style: TextStyle(
                              fontFamily: 'serif',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF135CA8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: titleColor,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: cover.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: cover,
                                      fit: BoxFit.cover,
                                      memCacheWidth: 320,
                                      errorWidget: (_, __, ___) => _defaultCoverPlaceholder(idx),
                                    )
                                  : _defaultCoverPlaceholder(idx),
                            ),
                            Positioned(
                              bottom: 5,
                              right: 5,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  isEditionVip ? (isSpecialStyle ? 'Rp 15.000' : 'Rp 5.000') : 'Bebas Akses',
                                  style: TextStyle(
                                    color: isEditionVip ? const Color(0xFFFACC15) : const Color(0xFF34D399),
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Edisi $date',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: subColor, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                      if (showBuyBtnOnCards) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          height: 30,
                          child: ElevatedButton(
                            onPressed: () => widget.onOpenIssue(pub),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF54A318),
                              foregroundColor: Colors.white,
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                              elevation: 0,
                            ),
                            child: Text(
                              isEditionVip ? 'Beli Sekarang' : 'Baca Sekarang',
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Widget Hero Banner ePaper Koran Lipat Modern (Info Baru + Sampul Foto Koran Pas Proporsional)
  Widget _buildHeroEpaperSection(BuildContext context, bool isDark) {
    final topList = EpaperService.publicationsNotifier.value;
    final todayEdition = topList.isNotEmpty ? topList.first : null;
    final editionDate = todayEdition?['publication_date']?.toString() ?? 'Hari Ini';
    final editionPages = todayEdition?['total_pages'] ?? todayEdition?['pages'] ?? 8;
    final editionCover = todayEdition?['cover_url']?.toString() ??
        'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600';
    final isTodayVip = SubscriptionService.isEditionPremium(todayEdition);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F3B73), Color(0xFF0C2444)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF38BDF8).withValues(alpha: 0.25),
          width: 1.2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Lembaran Koran Lipat Putih/Krem dengan Sampul Potret Pas + Info Hari Ini
            GestureDetector(
              onTap: () {
                if (todayEdition != null) {
                  widget.onOpenIssue(todayEdition);
                } else {
                  scrollToTarget('epaper');
                }
              },
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFFAF8F2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2DFD5),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Masthead
                    Container(
                      padding: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: isDark ? const Color(0xFF475569) : const Color(0xFF0F172A),
                            width: 1.5,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: isTodayVip ? const Color(0xFFF59E0B) : const Color(0xFF059669),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              isTodayVip ? 'LANGGANAN' : 'BEBAS AKSES',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                color: isTodayVip ? Colors.black : Colors.white,
                              ),
                            ),
                          ),
                          Text(
                            'MAGELANG EKSPRES',
                            style: TextStyle(
                              fontFamily: 'serif',
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : const Color(0xFF0E294B),
                            ),
                          ),
                          Text(
                            '$editionPages Hal',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Kiri: Info "Baca ePaper Edisi Hari Ini!" | Kanan: Sampul Potret Pas 3:4
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Baca ePaper Edisi Hari Ini!',
                                style: TextStyle(
                                  fontFamily: 'serif',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  height: 1.22,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Dapatkan berita terkini dari harian Magelang Ekspres edisi $editionDate.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  ElevatedButton(
                                    onPressed: () => widget.onOpenPremium?.call(),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF54A318),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      elevation: 0,
                                    ),
                                    child: const Text(
                                      'Berlangganan',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => scrollToTarget('epaper'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                                      side: BorderSide(
                                        color: isDark ? Colors.white38 : const Color(0xFFCBD5E1),
                                      ),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    child: const Text(
                                      'Sampul & Harga',
                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Sampul Koran Potret Pas (3:4) tanpa kotak blur lebar
                        SizedBox(
                          width: 104,
                          child: AspectRatio(
                            aspectRatio: 3 / 4,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: CachedNetworkImage(
                                imageUrl: editionCover,
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                memCacheWidth: 320,
                                errorWidget: (_, __, ___) => Container(
                                  color: const Color(0xFF0F172A),
                                  alignment: Alignment.center,
                                  child: const Icon(Icons.newspaper, color: Colors.white54, size: 28),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // BAGIAN BAWAH HERO: Tombol "Baca e-Paper" & Langganan Premium
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (todayEdition != null) {
                        widget.onOpenIssue(todayEdition);
                      } else {
                        scrollToTarget('epaper');
                      }
                    },
                    icon: const Icon(Icons.auto_stories, size: 15),
                    label: const Text(
                      'Baca e-Paper',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF529E1C),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: () => widget.onOpenPremium?.call(),
                  icon: const Icon(Icons.workspace_premium, size: 15),
                  label: const Text(
                    'Langganan Premium',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    foregroundColor: const Color(0xFF0F172A),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _defaultCoverPlaceholder(int editionNum) {
    return Container(
      color: const Color(0xFF102A43),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.newspaper, color: Colors.white, size: 28),
          const SizedBox(height: 4),
          const Text(
            'MAGELANG',
            style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w900),
          ),
          const Text(
            'EKSPRES',
            style: TextStyle(color: Color(0xFFBA2525), fontSize: 8, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 2),
          Text(
            'Edisi #$editionNum',
            style: const TextStyle(color: Colors.white70, fontSize: 8),
          ),
        ],
      ),
    );
  }
}
