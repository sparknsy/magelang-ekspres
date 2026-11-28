import 'package:flutter/material.dart';
import '../../models/publication_model.dart';
import '../../models/user_model.dart';
import '../../viewmodels/epaper_viewmodel.dart';

class EpaperReaderWidget extends StatefulWidget {
  final UserModel? user;
  final VoidCallback onOpenSubscribe;

  const EpaperReaderWidget({
    super.key,
    required this.user,
    required this.onOpenSubscribe,
  });

  @override
  State<EpaperReaderWidget> createState() => _EpaperReaderWidgetState();
}

class _EpaperReaderWidgetState extends State<EpaperReaderWidget> {
  final EpaperViewModel _epaperVM = EpaperViewModel();

  @override
  void initState() {
    super.initState();
    _epaperVM.addListener(_onVMUpdate);
  }

  void _onVMUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _epaperVM.removeListener(_onVMUpdate);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pub = _epaperVM.selectedPublication;

    if (pub == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                'Memuat edisi e-paper digital...',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      );
    }

    final hasAccess = _epaperVM.canUserReadIssue(widget.user, pub);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Horizontal Edition Switcher Bar (30 Hari Terakhir / Arsip Edisi)
        if (_epaperVM.publications.length > 1)
          Container(
            color: const Color(0xFF1E293B),
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              itemCount: _epaperVM.publications.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final item = _epaperVM.publications[idx];
                final isSelected = item.id == pub.id;
                final cleanTitle = item.title
                    .replaceAll('Koran Magelang Ekspres ', '')
                    .replaceAll('Magelang Expres ', '')
                    .replaceAll('Magelang Ekspres - ', '')
                    .replaceAll('Harian Magelang Ekspres - ', '')
                    .trim();
                return InkWell(
                  onTap: () => _epaperVM.selectPublication(item),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF0284C7) : const Color(0x14FFFFFF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF38BDF8) : Colors.white24,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isSelected) ...[
                          const Icon(Icons.check_circle_rounded, color: Colors.white, size: 14),
                          const SizedBox(width: 5),
                        ],
                        Text(
                          cleanTitle,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: item.isPremium ? const Color(0xFFF59E0B) : const Color(0xFF16A34A),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.isPremium ? 'VIP' : 'GRATIS',
                            style: TextStyle(
                              color: item.isPremium ? Colors.black : Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

        // Dark Blue Toolbar (Diposisikan di kiri: Edisi, Zoom in/out, Mode Baca Teks)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A), // Dark slate / Biru Tua rapi
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Edisi Info
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${pub.title} (${pub.dateLabel})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),

              // Zoom Controls (- 80% +) di sebelah edisi
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove, color: Colors.white, size: 16),
                      padding: const EdgeInsets.all(6),
                      constraints: const BoxConstraints(),
                      tooltip: 'Zoom Out',
                      onPressed: () => _epaperVM.zoomOut(),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        '${(_epaperVM.zoomLevel * 100).toInt()}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add, color: Colors.white, size: 16),
                      padding: const EdgeInsets.all(6),
                      constraints: const BoxConstraints(),
                      tooltip: 'Zoom In',
                      onPressed: () => _epaperVM.zoomIn(),
                    ),
                  ],
                ),
              ),

              // Tombol Mode Baca Teks di sebelah zoom
              ElevatedButton.icon(
                onPressed: () => _epaperVM.toggleTextMode(),
                icon: Icon(
                  _epaperVM.isTextMode ? Icons.image_outlined : Icons.menu_book_rounded,
                  size: 15,
                  color: Colors.white,
                ),
                label: Text(
                  _epaperVM.isTextMode ? 'Tampilan Gambar' : 'Mode Baca Teks',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _epaperVM.isTextMode ? const Color(0xFF0284C7) : const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),

              // Page selector badges
              Wrap(
                spacing: 4,
                children: List.generate(pub.totalPages, (index) {
                  final pageNum = index + 1;
                  final isCurrent = _epaperVM.currentPage == pageNum;
                  return InkWell(
                    onTap: () => _epaperVM.setPage(pageNum),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isCurrent ? const Color(0xFF0284C7) : Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Hal $pageNum',
                        style: TextStyle(
                          color: isCurrent ? Colors.white : Colors.white70,
                          fontSize: 11,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),

        // Main Viewer Area
        Expanded(
          child: hasAccess ? _buildAccessibleContent(pub) : _buildPaywallOverlay(pub),
        ),
      ],
    );
  }

  Widget _buildAccessibleContent(PublicationModel pub) {
    if (_epaperVM.isTextMode) {
      return Container(
        color: Colors.white,
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${pub.title} — Halaman ${_epaperVM.currentPage}',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Edisi: ${pub.dateLabel} | Status: ${pub.priceLabel}',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
              const Divider(height: 24),
              if (pub.articles.isNotEmpty) ...[
                for (final art in pub.articles) ...[
                  Text(
                    art is Map ? (art['title'] ?? 'Laporan Berita Edisi') : art.toString(),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, height: 1.3),
                  ),
                  const SizedBox(height: 6),
                  if (art is Map && art['author_name'] != null)
                    Text(
                      'Wartawan: ${art['author_name']} • Rubrik: ${art['category'] ?? 'Berita'}',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    art is Map && art['content'] != null
                        ? art['content'].toString()
                        : 'Laporan utama menyajikan ulasan komprehensif seputar perkembangan terbaru di wilayah eks Karesidenan Kedu. Investigasi dan verifikasi lapangan dihimpun langsung oleh tim jurnalis Harian Magelang Ekspres.',
                    style: TextStyle(
                      fontSize: 15 * _epaperVM.zoomLevel,
                      height: 1.6,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                  const Divider(height: 28),
                ]
              ] else ...[
                const Text(
                  'Tiga Pejabat Tersangka Kasus Proyek Pengadaan',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, height: 1.3),
                ),
                const SizedBox(height: 12),
                Text(
                  'MAGELANG — Kejaksaan Negeri menetapkan tiga tersangka baru dalam kasus dugaan korupsi proyek pembangunan infrastruktur publik di wilayah Kedu. Kepala Kejaksaan menyampaikan komitmen penegakan hukum tanpa pandang bulu untuk menjaga transparansi keuangan negara.\n\nInvestigasi lanjutan terus dilakukan bersama tim audit BPKP untuk menghitung total potensi kerugian negara yang ditaksir mencapai ratusan juta rupiah. Saksi-saksi tambahan telah dipanggil untuk melengkapi berkas perkara sebelum dilimpahkan ke Pengadilan Tipikor.',
                  style: TextStyle(
                    fontSize: 15 * _epaperVM.zoomLevel,
                    height: 1.6,
                    color: const Color(0xFF1E293B),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Container(
      color: const Color(0xFFE2E8F0),
      alignment: Alignment.center,
      child: InteractiveViewer(
        maxScale: 3.0,
        minScale: 0.5,
        child: Transform.scale(
          scale: _epaperVM.zoomLevel,
          child: Container(
            margin: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: pub.coverUrl.isNotEmpty
                ? Image.network(
                    pub.coverUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => _buildPlaceholderPage(pub),
                  )
                : _buildPlaceholderPage(pub),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholderPage(PublicationModel pub) {
    return Container(
      width: 580,
      height: 820,
      color: Colors.white,
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'MAGELANG EKSPRES',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 24,
                  letterSpacing: 1.2,
                  color: Color(0xFF0F172A),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                color: const Color(0xFF0F172A),
                child: Text(
                  'HALAMAN ${_epaperVM.currentPage}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'BERITA UTAMA • ${pub.dateLabel}',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey),
          ),
          const Divider(thickness: 2, height: 20),
          const SizedBox(height: 10),
          const Text(
            'Tiga Pejabat Tersangka Kasus Proyek',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.2),
          ),
          const SizedBox(height: 14),
          const Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'Pemerintah Kota Magelang bersama jajaran terkait terus mempercepat penyelesaian proyek strategis daerah. Kerja sama lintas sektoral ditingkatkan demi pelayanan publik yang transparan dan akuntabel.\n\nDalam sidang paripurna kemarin, disepakati alokasi anggaran tambahan untuk perbaikan fasilitas umum yang terdampak cuaca ekstrem beberapa waktu lalu.',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Kepala dinas menegaskan bahwa seluruh pengadaan wajib melewati sistem e-katalog terintegrasi guna mencegah indikasi kebocoran anggaran.\n\n"Masyarakat dapat mengawasi langsung transparansi setiap proyek lewat portal resmi," tuturnya di kantor redaksi Magelang Ekspres.',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaywallOverlay(PublicationModel pub) {
    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          elevation: 6,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_rounded, size: 48, color: Color(0xFF0284C7)),
                const SizedBox(height: 16),
                const Text(
                  'Edisi Ini Khusus VIP / Pelanggan',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Edisi "${pub.title}" bertanggal ${pub.dateLabel} memerlukan paket langganan aktif untuk membaca seluruh halamannya.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: widget.onOpenSubscribe,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Langganan VIP Sekarang (Rp25.000 / bln)'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
