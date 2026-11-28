import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import '../../core/config/supabase_config.dart';
import '../../models/article_model.dart';
import '../../models/publication_model.dart';
import '../../models/user_model.dart';
import '../../services/firebase_auth_service.dart';
import '../../viewmodels/articles_viewmodel.dart';
import '../../viewmodels/epaper_viewmodel.dart';
import '../../widgets/adaptive_layout.dart';
import '../../widgets/offline_banner.dart';
import '../admin/admin_dashboard_view.dart';
import '../diagnostics/diagnostic_view.dart';
import 'article_detail_view.dart';
import 'epaper_reader_widget.dart';
import 'subscription_widget.dart';

class ClientShell extends StatefulWidget {
  final UserModel user;

  const ClientShell({super.key, required this.user});

  @override
  State<ClientShell> createState() => _ClientShellState();
}

class _ClientShellState extends State<ClientShell> {
  int _currentIndex = 0;
  final ArticlesViewModel _articlesVM = ArticlesViewModel();
  final EpaperViewModel _epaperVM = EpaperViewModel();

  @override
  void initState() {
    super.initState();
    _articlesVM.addListener(_onVMUpdate);
    _epaperVM.addListener(_onVMUpdate);
  }

  void _onVMUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _articlesVM.removeListener(_onVMUpdate);
    _epaperVM.removeListener(_onVMUpdate);
    super.dispose();
  }

  void _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Akun?'),
        content: const Text('Apakah Anda yakin ingin keluar dari sesi aplikasi ini?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Keluar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await FirebaseAuthService().signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = AdaptiveLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: _buildTopAppBar(isDesktop),
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: IndexedStack(
              index: _currentIndex,
              children: [
                _buildNewsPortalTab(),
                EpaperReaderWidget(
                  user: widget.user,
                  onOpenSubscribe: () => setState(() => _currentIndex = 2),
                ),
                SubscriptionWidget(user: widget.user),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isDesktop
          ? null
          : BottomNavigationBar(
              currentIndex: _currentIndex,
              onTap: (index) => setState(() => _currentIndex = index),
              selectedItemColor: const Color(0xFF0284C7),
              unselectedItemColor: Colors.grey.shade600,
              type: BottomNavigationBarType.fixed,
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.newspaper_rounded),
                  label: 'Berita',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.menu_book_rounded),
                  label: 'E-Paper',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.workspace_premium_rounded),
                  label: 'Langganan VIP',
                ),
              ],
            ),
    );
  }

  Widget _buildTopAppBar(bool isDesktop) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.center,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Row(
            children: [
              // Brand
              Text(
                SupabaseConfig.appName.toUpperCase(),
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  letterSpacing: 0.5,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'DIGITAL',
                  style: TextStyle(
                    color: Color(0xFF0284C7),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              const Spacer(),

              // Desktop Navigation Pills
              if (isDesktop) ...[
                TextButton.icon(
                  onPressed: () => setState(() => _currentIndex = 0),
                  icon: const Icon(Icons.newspaper_rounded, size: 18),
                  label: const Text('Portal Berita'),
                  style: TextButton.styleFrom(
                    foregroundColor: _currentIndex == 0 ? const Color(0xFF0284C7) : const Color(0xFF334155),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _currentIndex = 1),
                  icon: const Icon(Icons.menu_book_rounded, size: 18),
                  label: const Text('Koran E-Paper'),
                  style: TextButton.styleFrom(
                    foregroundColor: _currentIndex == 1 ? const Color(0xFF0284C7) : const Color(0xFF334155),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _currentIndex = 2),
                  icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                  label: const Text('Langganan VIP'),
                  style: TextButton.styleFrom(
                    foregroundColor: _currentIndex == 2 ? const Color(0xFF0284C7) : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(width: 12),
              ],

              // Admin Button if user has admin privileges
              if (widget.user.isAdmin)
                IconButton(
                  tooltip: 'Buka Dashboard Admin',
                  icon: const Icon(Icons.admin_panel_settings_rounded, color: Color(0xFFD97706)),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => AdminDashboardView(user: widget.user)),
                    );
                  },
                ),

              // Diagnostic Tool
              IconButton(
                tooltip: 'Diagnostik Sistem',
                icon: const Icon(Icons.monitor_heart_outlined, color: Color(0xFF475569)),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const DiagnosticView()),
                  );
                },
              ),

              // Server Status Pill (Klik untuk cek / ubah IP server realtime)
              InkWell(
                onTap: _showServerConfigDialog,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    color: _articlesVM.isOnline ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                    border: Border.all(
                      color: _articlesVM.isOnline ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _articlesVM.isOnline ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _articlesVM.isOnline ? 'Online' : 'Offline',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: _articlesVM.isOnline ? const Color(0xFF047857) : const Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // User Info & Logout
              PopupMenuButton<String>(
                tooltip: 'Profil Pengguna',
                onSelected: (val) {
                  if (val == 'logout') _handleLogout();
                  if (val == 'diagnostic') {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const DiagnosticView()));
                  }
                  if (val == 'admin' && widget.user.isAdmin) {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => AdminDashboardView(user: widget.user)));
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    enabled: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.user.fullName, style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text(widget.user.email, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: widget.user.hasVipAccess ? Colors.green.shade50 : Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            widget.user.isAdmin
                                ? 'Admin Redaksi'
                                : (widget.user.hasVipAccess ? 'Pelanggan VIP' : 'Pembaca'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: widget.user.hasVipAccess ? Colors.green.shade800 : Colors.blue.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  if (widget.user.isAdmin)
                    const PopupMenuItem(
                      value: 'admin',
                      child: Row(
                        children: [
                          Icon(Icons.dashboard_customize_rounded, size: 18),
                          SizedBox(width: 8),
                          Text('Dashboard Admin'),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'diagnostic',
                    child: Row(
                      children: [
                        Icon(Icons.health_and_safety_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Cek Kesehatan Sistem'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'logout',
                    child: Row(
                      children: [
                        Icon(Icons.logout_rounded, size: 18, color: Colors.red),
                        SizedBox(width: 8),
                        Text('Keluar Akun', style: TextStyle(color: Colors.red)),
                      ],
                    ),
                  ),
                ],
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: const Color(0xFF0F172A),
                  backgroundImage: widget.user.photoUrl.isNotEmpty ? NetworkImage(widget.user.photoUrl) : null,
                  child: widget.user.photoUrl.isEmpty
                      ? Text(
                          widget.user.fullName.isNotEmpty ? widget.user.fullName[0].toUpperCase() : 'U',
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showServerConfigDialog() {
    final ipController = TextEditingController(text: SupabaseConfig.activeHost);
    String testResult = '';
    bool isTesting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Container(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.wifi_tethering_rounded, color: Color(0xFF0284C7)),
                        SizedBox(width: 8),
                        Text(
                          'Koneksi Server Realtime',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Alamat server backend yang sedang digunakan untuk sinkronisasi realtime frontend website, backend, dan aplikasi mobile.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ipController,
                  decoration: InputDecoration(
                    labelText: 'Host IP & Port Server',
                    hintText: 'Contoh: 192.168.1.9:8080',
                    prefixIcon: const Icon(Icons.dns_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('192.168.1.9:8080 (WiFi)', style: TextStyle(fontSize: 11)),
                      onPressed: () => setModalState(() => ipController.text = '192.168.1.9:8080'),
                    ),
                    ActionChip(
                      label: const Text('10.0.2.2:8080 (Emulator)', style: TextStyle(fontSize: 11)),
                      onPressed: () => setModalState(() => ipController.text = '10.0.2.2:8080'),
                    ),
                    ActionChip(
                      label: const Text('localhost:8080 (PC)', style: TextStyle(fontSize: 11)),
                      onPressed: () => setModalState(() => ipController.text = 'localhost:8080'),
                    ),
                  ],
                ),
                if (testResult.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: testResult.contains('Berhasil') ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: testResult.contains('Berhasil') ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA),
                      ),
                    ),
                    child: Text(
                      testResult,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: testResult.contains('Berhasil') ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: isTesting
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.speed_rounded, size: 16),
                        label: const Text('Tes Kecepatan'),
                        onPressed: isTesting
                            ? null
                            : () async {
                                setModalState(() => isTesting = true);
                                final sw = Stopwatch()..start();
                                try {
                                  final host = ipController.text.trim();
                                  final res = await http.get(Uri.parse('http://$host/api/health')).timeout(const Duration(milliseconds: 2000));
                                  sw.stop();
                                  if (res.statusCode == 200) {
                                    setModalState(() {
                                      testResult = '✅ Terhubung Superkilat! Respon: ${sw.elapsedMilliseconds} ms';
                                      isTesting = false;
                                    });
                                  } else {
                                    setModalState(() {
                                      testResult = '⚠️ Server merespon status ${res.statusCode}';
                                      isTesting = false;
                                    });
                                  }
                                } catch (e) {
                                  sw.stop();
                                  setModalState(() {
                                    testResult = '❌ Gagal terhubung (${sw.elapsedMilliseconds} ms): Periksa jaringan WiFi';
                                    isTesting = false;
                                  });
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.check_circle_outline, size: 16),
                        label: const Text('Terapkan & Simpan'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () async {
                          final host = ipController.text.trim();
                          if (host.isNotEmpty) {
                            Navigator.pop(ctx);
                            await SupabaseConfig.setActiveHost(host);
                            _articlesVM.refresh();
                            _epaperVM.refresh();
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Alamat server diatur ke $host. Sinkronisasi realtime aktif!'),
                                backgroundColor: const Color(0xFF16A34A),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildNewsPortalTab() {
    final allFiltered = _articlesVM.filteredArticles;
    final isDefaultView = _articlesVM.selectedCategory == 'Semua' && _articlesVM.searchQuery.isEmpty;
    final featuredArticle = (isDefaultView && allFiltered.isNotEmpty) ? allFiltered.first : null;
    final displayArticles = (isDefaultView && allFiltered.length > 1) ? allFiltered.skip(1).toList() : allFiltered;

    return RefreshIndicator(
      onRefresh: () async {
        await _articlesVM.refresh();
        await _epaperVM.refresh();
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // 1. Running Ticker Bar (Persis Web)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD97706),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'MAGELANG EKSPRES',
                        style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Akurat, Terpercaya, dan Menginspirasi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.grey.shade300, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Masthead Banner Resmi
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                child: Column(
                  children: [
                    Text(
                      'MAGELANG EKSPRES',
                      style: GoogleFonts.merriweather(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Akurat, Terpercaya, dan Menginspirasi',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFD97706),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Featured Hero Story (Berita Utama Unggulan)
              if (featuredArticle != null) ...[
                _buildHeroFeaturedCard(featuredArticle),
                const SizedBox(height: 20),
              ],

              // 4. "30 Hari Terakhir" (Koran Digital E-Paper Carousel)
              _buildEpaperSection(),
              const SizedBox(height: 20),

              // 5. "Edisi Pilihan & Liputan Khusus"
              _buildSpecialEditionsSection(),
              const SizedBox(height: 24),

              // 6. Header Rubrik Berita & Pencarian
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.list_alt_rounded, color: Color(0xFF135CA8), size: 22),
                      SizedBox(width: 8),
                      Text(
                        'Daftar Berita Magelang Ekspres',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${allFiltered.length} Artikel',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Search & Filter Bar
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (val) => _articlesVM.setSearchQuery(val),
                      decoration: InputDecoration(
                        hintText: 'Cari berita, topik, liputan...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade200),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Category Pills
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _articlesVM.categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = _articlesVM.categories[index];
                    final isSelected = _articlesVM.selectedCategory == cat;
                    return InkWell(
                      onTap: () => _articlesVM.setCategory(cat),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF0F172A) : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected ? const Color(0xFF0F172A) : Colors.grey.shade300,
                          ),
                        ),
                        child: Text(
                          cat,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            color: isSelected ? Colors.white : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              // Live Status Badge
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFF16A34A),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Berita Realtime Tersinkronisasi',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 7. Article Cards Grid / List
              if (displayArticles.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Text(
                      'Tidak ada artikel ditemukan untuk kategori ini.',
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWideScreen = constraints.maxWidth > 700;
                    if (isWideScreen) {
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 12,
                          mainAxisExtent: 135,
                        ),
                        itemCount: displayArticles.length,
                        itemBuilder: (context, index) {
                          return _buildArticleCard(displayArticles[index]);
                        },
                      );
                    }
                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: displayArticles.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        return _buildArticleCard(displayArticles[index]);
                      },
                    );
                  },
                ),

              // 8. Official Publisher Footer
              _buildOfficialFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroFeaturedCard(ArticleModel article) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ArticleDetailView(article: article)),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                SizedBox(
                  height: 190,
                  width: double.infinity,
                  child: article.coverUrl.isNotEmpty
                      ? Image.network(
                          article.coverUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: const Color(0xFF0F172A),
                            alignment: Alignment.center,
                            child: const Text('Magelang Ekspres', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                        )
                      : Container(color: const Color(0xFF0F172A)),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.8),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC2626),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'BERITA UTAMA',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          article.categoryName.toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 12,
                  left: 14,
                  right: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        article.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.person_outline, size: 12, color: Colors.white70),
                          const SizedBox(width: 4),
                          Text(
                            article.authorName,
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                          const SizedBox(width: 10),
                          const Icon(Icons.schedule, size: 12, color: Colors.white70),
                          const SizedBox(width: 4),
                          Text(
                            article.publishedAt != null
                                ? '${article.publishedAt!.day}/${article.publishedAt!.month}/${article.publishedAt!.year}'
                                : 'Terkini',
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      article.excerpt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, height: 1.3),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ArticleDetailView(article: article)),
                      );
                    },
                    icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                    label: const Text('Baca'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF135CA8),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEpaperSection() {
    final pubs = _epaperVM.publications;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.menu_book_rounded, color: Color(0xFF135CA8), size: 20),
                const SizedBox(width: 8),
                const Text(
                  '30 Hari Terakhir',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'Bebas Akses',
                    style: TextStyle(color: Color(0xFF16A34A), fontSize: 9.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            TextButton(
              onPressed: () => setState(() => _currentIndex = 1),
              child: const Text(
                'Lihat E-Paper >',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF135CA8)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 195,
          child: pubs.isEmpty
              ? Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(20),
                  child: const Text('Memuat edisi koran digital...', style: TextStyle(color: Colors.grey)),
                )
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: pubs.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final p = pubs[index];
                    return _buildEpaperCarouselCard(p);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildEpaperCarouselCard(PublicationModel pub) {
    return InkWell(
      onTap: () {
        _epaperVM.selectPublication(pub);
        setState(() => _currentIndex = 1);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 130,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  pub.coverUrl.isNotEmpty
                      ? Image.network(
                          pub.coverUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: const Color(0xFF0F172A),
                            alignment: Alignment.center,
                            child: const Text('Koran ME', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        )
                      : Container(
                          color: const Color(0xFF0F172A),
                          alignment: Alignment.center,
                          child: const Text('Koran ME', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: pub.isPremium ? const Color(0xFFD97706) : const Color(0xFF16A34A),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        pub.isPremium ? 'VIP' : 'Free',
                        style: const TextStyle(fontSize: 8.5, color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 6,
                    left: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        '8 Halaman',
                        style: TextStyle(fontSize: 8, color: Colors.white, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pub.dateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    pub.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecialEditionsSection() {
    final specials = [
      {
        'title': 'Pesona Destinasi Wisata Anyar Lembah Sumbing',
        'date': 'Oktober 2026',
        'image': 'https://images.unsplash.com/photo-1506744038136-46273834b3fb?w=600',
        'category': 'Edisi Wisata',
      },
      {
        'title': 'Investigasi & Kemajuan Pertanian Cerdas Kedu Raya',
        'date': 'Oktober 2026',
        'image': 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600',
        'category': 'Edisi Pertanian',
      },
      {
        'title': 'Geliat Ekonomi Kreatif & Sentra Kerajinan Borobudur',
        'date': 'September 2026',
        'image': 'https://images.unsplash.com/photo-1513635269975-59663e0ac1ad?w=600',
        'category': 'Edisi Bisnis',
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.workspace_premium_outlined, color: Color(0xFFD97706), size: 20),
            SizedBox(width: 8),
            Text(
              'Edisi Pilihan & Liputan Khusus',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Edisi tematik mendalam: Prestasi atlet Kedu, investigasi pertanian, hingga lereng Sumbing',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 140,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: specials.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final sp = specials[index];
              return Container(
                width: 220,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    SizedBox(
                      width: 80,
                      height: double.infinity,
                      child: Image.network(
                        sp['image']!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(color: const Color(0xFF0F172A)),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD97706).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                sp['category']!,
                                style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              sp['title']!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, height: 1.2),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              sp['date']!,
                              style: TextStyle(fontSize: 9.5, color: Colors.grey.shade500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOfficialFooter() {
    return Container(
      margin: const EdgeInsets.only(top: 28, bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_rounded, color: Color(0xFF38BDF8), size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'PT Wahana Semesta Magelang Digital',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text('Disway Network', style: TextStyle(color: Colors.white70, fontSize: 9)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Penerbit Resmi Koran Pagi & Portal Berita Digital Magelang Ekspres. Menghadirkan berita terpercaya, kritis, dan berimbang seputar Kota Magelang, Kabupaten Magelang, dan Eks-Karesidenan Kedu.',
            style: TextStyle(color: Colors.grey.shade400, fontSize: 10.5, height: 1.35),
          ),
          const Divider(color: Colors.white24, height: 18),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 14, color: Colors.amber),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Jl. Ahmad Yani No.348, Kedungsari, Magelang Utara, Kota Magelang 59155',
                  style: TextStyle(color: Colors.grey.shade300, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.phone_outlined, size: 14, color: Color(0xFF38BDF8)),
              const SizedBox(width: 6),
              Text(
                'Redaksi: (0293) 310846 | Instagram: @magelangekspres.id',
                style: TextStyle(color: Colors.grey.shade300, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildArticleCard(ArticleModel article) {
    return Card(
      elevation: 0.5,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ArticleDetailView(article: article)),
          );
        },
        child: SizedBox(
          height: 125,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left: Miniature E-Paper proportioned cover (Aspect 3/4, compact w-95)
              SizedBox(
                width: 95,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    article.coverUrl.isNotEmpty
                        ? Image.network(
                            article.coverUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              color: const Color(0xFF0F172A),
                              alignment: Alignment.center,
                              child: const Text('ME', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                          )
                        : Container(
                            color: const Color(0xFF0F172A),
                            alignment: Alignment.center,
                            child: const Text('ME', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                    Positioned(
                      bottom: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          article.publishedAt != null
                              ? '${article.publishedAt!.year}-${article.publishedAt!.month.toString().padLeft(2, '0')}-${article.publishedAt!.day.toString().padLeft(2, '0')}'
                              : 'Terkini',
                          style: const TextStyle(fontSize: 8, color: Colors.white, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Right: Metadata, Title, Excerpt, Author, and Baca Action
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  article.categoryName.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                              ),
                              if (article.isPremium) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD97706).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'VIP',
                                    style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            article.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              height: 1.22,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          if (article.excerpt.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              article.excerpt,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: Colors.grey.shade600, height: 1.25),
                            ),
                          ],
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              article.authorName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 9.5, color: Colors.grey.shade500),
                            ),
                          ),
                          const Row(
                            children: [
                              Text(
                                'Baca',
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF135CA8)),
                              ),
                              SizedBox(width: 2),
                              Icon(Icons.arrow_forward_ios, size: 9, color: Color(0xFF135CA8)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
