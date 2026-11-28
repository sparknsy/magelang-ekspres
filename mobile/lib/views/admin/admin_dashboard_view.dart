import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../viewmodels/admin_viewmodel.dart';
import '../diagnostics/diagnostic_view.dart';

class AdminDashboardView extends StatefulWidget {
  final UserModel user;

  const AdminDashboardView({super.key, required this.user});

  @override
  State<AdminDashboardView> createState() => _AdminDashboardViewState();
}

class _AdminDashboardViewState extends State<AdminDashboardView> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final AdminViewModel _adminVM = AdminViewModel();

  // Form Controllers untuk Artikel
  final _articleTitleController = TextEditingController();
  final _articleCategoryController = TextEditingController(text: 'Kota Magelang');
  final _articleContentController = TextEditingController();
  final _articleExcerptController = TextEditingController();
  final _articleAuthorController = TextEditingController(text: 'Redaksi Magelang Ekspres');
  bool _articleIsPremium = false;

  // Form Controllers untuk E-Paper
  final _pubTitleController = TextEditingController(text: 'Magelang Ekspres');
  final _pubDateController = TextEditingController(text: 'Jumat, 15 November 2026');
  final _pubCoverUrlController = TextEditingController();
  final _pubPagesController = TextEditingController(text: '8');
  bool _pubIsPremium = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _adminVM.addListener(_onVMUpdate);
  }

  void _onVMUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController.dispose();
    _adminVM.removeListener(_onVMUpdate);
    _articleTitleController.dispose();
    _articleCategoryController.dispose();
    _articleContentController.dispose();
    _articleExcerptController.dispose();
    _articleAuthorController.dispose();
    _pubTitleController.dispose();
    _pubDateController.dispose();
    _pubCoverUrlController.dispose();
    _pubPagesController.dispose();
    super.dispose();
  }

  void _handleCreateArticle() async {
    if (_articleTitleController.text.trim().isEmpty || _articleContentController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul dan isi artikel wajib diisi!'), backgroundColor: Colors.red),
      );
      return;
    }

    final success = await _adminVM.publishArticle(
      title: _articleTitleController.text.trim(),
      category: _articleCategoryController.text.trim(),
      content: _articleContentController.text.trim(),
      excerpt: _articleExcerptController.text.trim(),
      author: _articleAuthorController.text.trim(),
      isPremium: _articleIsPremium,
    );

    if (success && mounted) {
      _articleTitleController.clear();
      _articleContentController.clear();
      _articleExcerptController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Artikel berhasil dipublikasikan secara Realtime ke seluruh pembaca!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _handleCreatePublication() async {
    if (_pubTitleController.text.trim().isEmpty || _pubDateController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul dan tanggal edisi wajib diisi!'), backgroundColor: Colors.red),
      );
      return;
    }

    final success = await _adminVM.publishPublication(
      title: _pubTitleController.text.trim(),
      dateLabel: _pubDateController.text.trim(),
      coverUrl: _pubCoverUrlController.text.trim(),
      isPremium: _pubIsPremium,
      totalPages: int.tryParse(_pubPagesController.text) ?? 8,
    );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Edisi E-Paper berhasil diunggah secara Realtime!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: const Text(
          'Dashboard Admin Redaksi',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: const Color(0xFF0F172A), // Bersih, tanpa logo
        foregroundColor: Colors.white,
        elevation: 1,
        actions: [
          IconButton(
            tooltip: 'Diagnostik Kesehatan Sistem',
            icon: const Icon(Icons.monitor_heart_outlined, color: Colors.white70),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const DiagnosticView()));
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: const Color(0xFF0284C7),
          indicatorWeight: 3,
          tabs: const [
            Tab(icon: Icon(Icons.article_outlined, size: 18), text: 'Kelola Berita'),
            Tab(icon: Icon(Icons.menu_book_outlined, size: 18), text: 'Kelola E-Paper'),
            Tab(icon: Icon(Icons.payments_outlined, size: 18), text: 'Verifikasi QRIS'),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Metric Summary Cards
                  _buildMetricCards(),
                  const SizedBox(height: 20),

                  // Tab Views
                  SizedBox(
                    height: 800,
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildArticlesTab(),
                        _buildPublicationsTab(),
                        _buildPaymentsTab(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCards() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth > 700 ? 3 : 1;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _buildStatCard(
              title: 'Total Artikel',
              value: '${_adminVM.totalArticlesCount}',
              subtitle: 'Tersinkronisasi Realtime',
              icon: Icons.newspaper_rounded,
              color: const Color(0xFF0284C7),
              width: count == 3 ? (constraints.maxWidth - 32) / 3 : double.infinity,
            ),
            _buildStatCard(
              title: 'Total E-Paper',
              value: '${_adminVM.totalPublicationsCount}',
              subtitle: 'Edisi Digital Koran',
              icon: Icons.menu_book_rounded,
              color: const Color(0xFF16A34A),
              width: count == 3 ? (constraints.maxWidth - 32) / 3 : double.infinity,
            ),
            _buildStatCard(
              title: 'Pembayaran Menunggu',
              value: '${_adminVM.pendingPaymentsCount}',
              subtitle: 'Perlu Konfirmasi Admin',
              icon: Icons.pending_actions_rounded,
              color: const Color(0xFFD97706),
              width: count == 3 ? (constraints.maxWidth - 32) / 3 : double.infinity,
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
    required double width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0F172A))),
              Text(subtitle, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildArticlesTab() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Form Tambah
        Expanded(
          flex: 5,
          child: Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Terbitkan Berita Baru', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _articleTitleController,
                      decoration: const InputDecoration(labelText: 'Judul Berita', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _articleCategoryController,
                      decoration: const InputDecoration(labelText: 'Kategori (Kota Magelang, dsb)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _articleExcerptController,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Ringkasan Berita (Excerpt)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _articleContentController,
                      maxLines: 6,
                      decoration: const InputDecoration(labelText: 'Isi Lengkap Berita', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text('Khusus Langganan VIP'),
                      value: _articleIsPremium,
                      onChanged: (val) => setState(() => _articleIsPremium = val),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: _adminVM.isProcessing ? null : _handleCreateArticle,
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: Text(_adminVM.isProcessing ? 'Menerbitkan...' : 'Terbitkan Realtime'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),

        // Daftar Artikel
        Expanded(
          flex: 6,
          child: Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Daftar Artikel (${_adminVM.articles.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      itemCount: _adminVM.articles.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final a = _adminVM.articles[index];
                        return ListTile(
                          title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                          subtitle: Text('${a.categoryName} • ${a.authorName}', style: const TextStyle(fontSize: 12)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                            onPressed: () => _adminVM.deleteArticle(a.id),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPublicationsTab() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Form Unggah Edisi
        Expanded(
          flex: 5,
          child: Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Unggah Edisi E-Paper Baru', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _pubTitleController,
                      decoration: const InputDecoration(labelText: 'Nama Terbitan', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pubDateController,
                      decoration: const InputDecoration(labelText: 'Tanggal Terbit', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pubPagesController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Jumlah Halaman', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text('Edisi VIP (Nonaktifkan jika Bebas Akses/Free)'),
                      value: _pubIsPremium,
                      onChanged: (val) => setState(() => _pubIsPremium = val),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: _adminVM.isProcessing ? null : _handleCreatePublication,
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: Text(_adminVM.isProcessing ? 'Mengunggah...' : 'Unggah E-Paper Realtime'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),

        // Daftar Edisi E-Paper
        Expanded(
          flex: 6,
          child: Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Daftar Edisi Koran (${_adminVM.publications.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      itemCount: _adminVM.publications.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final pub = _adminVM.publications[index];
                        return ListTile(
                          title: Text(pub.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                          subtitle: Text('${pub.dateLabel} • ${pub.totalPages} Halaman • ${pub.priceLabel}', style: const TextStyle(fontSize: 12)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                            onPressed: () => _adminVM.deletePublication(pub.id),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentsTab() {
    final pending = _adminVM.payments.where((p) => p.isPending).toList();

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Verifikasi Transaksi Langganan VIP', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Text(
              'Menampilkan transaksi QRIS yang menunggu konfirmasi admin. Sekali klik "Setujui", status pengguna otomatis menjadi VIP secara realtime!',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (pending.isEmpty)
              const Expanded(
                child: Center(
                  child: Text('Tidak ada pembayaran yang menunggu verifikasi saat ini.', style: TextStyle(color: Colors.grey)),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: pending.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final payment = pending[index];
                    return ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFFEF3C7),
                        child: Icon(Icons.payment_rounded, color: Color(0xFFD97706)),
                      ),
                      title: Text('${payment.userName} (${payment.userEmail})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      subtitle: Text('Invoice: ${payment.invoiceNo} • Rp${payment.amountIdr} • ${payment.planName}'),
                      trailing: ElevatedButton(
                        onPressed: _adminVM.isProcessing ? null : () => _adminVM.confirmUserPayment(payment),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Setujui & Jadikan VIP'),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
