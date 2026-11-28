import 'package:flutter/material.dart';
import '../services/epaper_service.dart';
import '../services/subscription_service.dart';
import '../widgets/app_brand_header.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.onOpenArticle,
    required this.onOpenIssue,
    this.initialQuery = '',
  });

  final ValueChanged<Map<String, String>> onOpenArticle;
  final ValueChanged<Map<String, dynamic>> onOpenIssue;
  final String initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _searchController;
  String query = '';
  String activeFilter = 'Semua';

  final List<String> searchFilters = const [
    'Semua',
    'Koran E-Paper',
  ];

  final List<String> popularKeywords = const [
    'November',
    'Mei',
    'April',
    'Magelang',
    'Wonosobo',
    'Purworejo',
  ];

  @override
  void initState() {
    super.initState();
    query = widget.initialQuery;
    _searchController = TextEditingController(text: query);
    EpaperService.publicationsNotifier.addListener(_onDataChanged);
  }

  void _onDataChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshData() async {
    await EpaperService.fetchPublished(forceRefresh: true);
  }

  @override
  void dispose() {
    EpaperService.publicationsNotifier.removeListener(_onDataChanged);
    _searchController.dispose();
    super.dispose();
  }

  String _clean(String v) => v.toLowerCase().trim();

  List<Map<String, dynamic>> get filteredEpapers {
    final all = EpaperService.publicationsNotifier.value;
    if (query.trim().isEmpty) return all;
    final q = _clean(query);
    return all.where((p) {
      final title = _clean(p['title']?.toString() ?? '');
      final cat = _clean(p['category_name']?.toString() ?? '');
      final date = _clean(p['publication_date']?.toString() ?? '');
      final headline = _clean(p['headline']?.toString() ?? '');
      return title.contains(q) || cat.contains(q) || date.contains(q) || headline.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final inputBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final brandBlue = isDark ? const Color(0xFF38BDF8) : const Color(0xFF135CA8);

    final epapers = filteredEpapers;
    final totalCount = epapers.length;

    return SafeArea(
      child: Scaffold(
        backgroundColor: scaffoldBg,
        body: Column(
          children: [
            const AppBrandHeader(),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              color: cardBg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _searchController,
                    autofocus: false,
                    style: TextStyle(
                      fontSize: 13,
                      color: textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                    cursorColor: brandBlue,
                    onChanged: (val) => setState(() => query = val),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Cari e-paper atau tanggal edisi...',
                      hintStyle: TextStyle(fontSize: 13, color: textSecondary),
                      prefixIcon: Icon(Icons.search, color: brandBlue, size: 20),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.clear, color: textSecondary, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => query = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: inputBg,
                      contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: isDark
                            ? const BorderSide(color: Color(0xFF334155), width: 1)
                            : BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: isDark
                            ? const BorderSide(color: Color(0xFF334155), width: 1)
                            : BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: brandBlue, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: searchFilters.map((f) {
                        final isSelected = f == activeFilter;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(f),
                            selected: isSelected,
                            onSelected: (_) => setState(() => activeFilter = f),
                            selectedColor:
                                isDark ? const Color(0xFF0284C7) : const Color(0xFF102A43),
                            labelStyle: TextStyle(
                              color: isSelected
                                  ? Colors.white
                                  : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155)),
                              fontSize: 11,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            ),
                            backgroundColor:
                                isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                            checkmarkColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: isDark
                                    ? (isSelected ? const Color(0xFF38BDF8) : const Color(0xFF334155))
                                    : (isSelected ? const Color(0xFF102A43) : Colors.transparent),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: borderColor),

            if (query.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                color: cardBg,
                child: Row(
                  children: [
                    const Icon(Icons.trending_up, size: 16, color: Colors.orange),
                    const SizedBox(width: 6),
                    Text(
                      'Topik Populer:',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: textPrimary),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: popularKeywords.map((kw) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InkWell(
                                onTap: () {
                                  _searchController.text = kw;
                                  setState(() => query = kw);
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color:
                                        isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: Text(
                                    kw,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isDark
                                          ? const Color(0xFFCBD5E1)
                                          : const Color(0xFF475569),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            if (query.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: isDark
                    ? const Color(0xFF0C4A6E).withValues(alpha: 0.35)
                    : const Color(0xFFE0F2FE),
                child: Text(
                  'Ditemukan $totalCount hasil untuk "$query"',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                  ),
                ),
              ),

            Expanded(
              child: RefreshIndicator(
                onRefresh: _refreshData,
                child: totalCount == 0
                    ? ListView(
                        children: [
                          const SizedBox(height: 80),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.search_off, size: 48, color: textSecondary),
                                const SizedBox(height: 12),
                                Text(
                                  'Tidak ada hasil untuk "$query"',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Coba kata kunci lain atau periksa ejaan.',
                                  style: TextStyle(fontSize: 12, color: textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (epapers.isNotEmpty) ...[
                            Row(
                              children: [
                                Icon(Icons.menu_book, size: 16, color: brandBlue),
                                const SizedBox(width: 6),
                                Text(
                                  'Koran E-Paper (${epapers.length})',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            for (final p in epapers)
                              _buildEpaperItem(
                                p,
                                isDark,
                                cardBg,
                                borderColor,
                                textPrimary,
                                textSecondary,
                              ),
                            const SizedBox(height: 16),
                          ],
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEpaperItem(
    Map<String, dynamic> p,
    bool isDark,
    Color cardBg,
    Color borderColor,
    Color textPrimary,
    Color textSecondary,
  ) {
    final isPremium = SubscriptionService.isEditionPremium(p);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: ListTile(
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: (isPremium ? const Color(0xFFF59E0B) : const Color(0xFF0284C7))
                .withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(
            isPremium ? Icons.lock : Icons.picture_as_pdf,
            color: isPremium ? const Color(0xFFF59E0B) : const Color(0xFF0284C7),
            size: 20,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                p['title']?.toString() ?? 'Edisi Digital',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isPremium
                    ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                    : const Color(0xFF10B981).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                isPremium ? 'PREMIUM' : 'BEBAS',
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  color: isPremium ? const Color(0xFFF59E0B) : const Color(0xFF10B981),
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          p['publication_date']?.toString() ?? 'Edisi Terkini',
          style: TextStyle(fontSize: 10, color: textSecondary),
        ),
        trailing: Icon(Icons.chevron_right, size: 18, color: textSecondary),
        onTap: () => widget.onOpenIssue(p),
      ),
    );
  }
}
