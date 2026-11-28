import 'package:flutter/material.dart';
import '../services/epaper_service.dart';
import '../widgets/app_brand_header.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({
    super.key,
    required this.savedIds,
    required this.onOpenArticle,
    required this.onOpenIssue,
    required this.onToggleSaved,
  });

  final Set<String> savedIds;
  final ValueChanged<Map<String, String>> onOpenArticle;
  final ValueChanged<Map<String, dynamic>> onOpenIssue;
  final ValueChanged<String> onToggleSaved;

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  @override
  void initState() {
    super.initState();
    EpaperService.publicationsNotifier.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    EpaperService.publicationsNotifier.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    await EpaperService.fetchPublished(forceRefresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textTitleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSubColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final brandBlue = isDark ? const Color(0xFF38BDF8) : const Color(0xFF135CA8);

    final publications = EpaperService.publicationsNotifier.value;
    final savedPublications = publications.where((pub) {
      final id = pub['id']?.toString() ?? '';
      return widget.savedIds.contains(id);
    }).toList();

    final isEmpty = savedPublications.isEmpty;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            AppBrandHeader(
              trailing: IconButton(
                icon: Icon(Icons.refresh, color: brandBlue, size: 22),
                tooltip: 'Segarkan',
                onPressed: _refresh,
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (savedPublications.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(Icons.newspaper, color: brandBlue, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'E-Paper Tersimpan (${savedPublications.length})',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: textTitleColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ...savedPublications.map((pub) {
                        final id = pub['id']?.toString() ?? '';
                        final title = pub['title']?.toString() ?? 'E-Paper Magelang Ekspres';
                        final date = pub['publication_date']?.toString() ?? '';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: borderColor),
                          ),
                          child: ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            leading: Container(
                              width: 44,
                              height: 50,
                              decoration: BoxDecoration(
                                color: brandBlue.withValues(alpha: isDark ? 0.2 : 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(Icons.auto_stories, color: brandBlue, size: 24),
                            ),
                            title: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: textTitleColor,
                              ),
                            ),
                            subtitle: Text(
                              date.isNotEmpty ? date : 'Magelang Ekspres Digital',
                              style: TextStyle(color: textSubColor, fontSize: 11),
                            ),
                            onTap: () => widget.onOpenIssue(pub),
                            trailing: IconButton(
                              tooltip: 'Hapus bookmark',
                              icon: const Icon(Icons.bookmark_remove, color: Colors.red),
                              onPressed: () => widget.onToggleSaved(id),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 16),
                    ],
                    if (isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 60),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.bookmark_border_rounded,
                                size: 64,
                                color: textSubColor.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Belum Ada E-Paper Tersimpan',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: textTitleColor,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tekan ikon bookmark pada edisi koran digital\nuntuk menyimpannya ke daftar baca nanti.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textSubColor,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
