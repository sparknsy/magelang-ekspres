import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, rootBundle;
import 'package:http/http.dart' as http;
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/config/api_config.dart';
import '../services/article_service.dart';
import '../services/subscription_service.dart';
import '../widgets/app_brand_header.dart';
import 'premium_screen.dart';

enum _ReaderThemeMode { light, dark }

class EpaperScreen extends StatefulWidget {
  const EpaperScreen({
    super.key,
    required this.isSaved,
    required this.onToggleSaved,
    this.publication,
    this.onOpenArticle,
  });

  final bool isSaved;
  final VoidCallback onToggleSaved;
  final Map<String, dynamic>? publication;
  final ValueChanged<Map<String, String>>? onOpenArticle;

  @override
  State<EpaperScreen> createState() => _EpaperScreenState();
}

class _EpaperScreenState extends State<EpaperScreen> with SingleTickerProviderStateMixin {
  // Cache memori statis (maks 32 halaman PDF & cache Mode Artikel per edisi agar instan 0 ms)
  static final Map<String, Uint8List> _pdfMemoryCache = {};
  static final Map<String, List<Map<String, String>>> _readingModeCache = {};
  static Uint8List? _preloadedSamplePdf;
  static bool _pdfrxInitialized = false;

  late final TabController _tabController;
  final PdfViewerController _pdfController = PdfViewerController();

  List<String> _editionPageUrls = [];
  final Set<int> _prefetchingPages = {};
  int _pendingTargetPage = 1;
  bool get _isPerPagePdfMode => _editionPageUrls.length > 1;

  Uint8List? _pdfBytes;
  bool _isLoadingPdf = true;
  String? _errorMessage;
  int _pageNumber = 1;
  int _totalPages = 1;
  bool _isFullscreen = false;
  double _baseZoom = 1.0;
  double _zoomRatio = 1.0;

  // Pengaturan Mode Baca Teks (ukuran teks+gambar & tema nyaman mata)
  double _readerFontScale = 1.0;
  _ReaderThemeMode _readerTheme = _ReaderThemeMode.light;
  List<Map<String, String>> _liveReadingModeArticles = [];
  String? _copiedShareSlug;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final pubId = widget.publication?['id']?.toString();
    if (pubId != null && _readingModeCache.containsKey(pubId)) {
      _liveReadingModeArticles = _readingModeCache[pubId]!;
    }
    _loadReaderPrefs();
    _loadPdfDocument();
    _fetchReadingModeArticles();
  }

  Future<void> _fetchReadingModeArticles() async {
    final pubId = widget.publication?['id']?.toString();
    if (pubId == null || pubId.isEmpty) return;
    if (_readingModeCache.containsKey(pubId) && _readingModeCache[pubId]!.isNotEmpty) {
      if (mounted) {
        setState(() => _liveReadingModeArticles = _readingModeCache[pubId]!);
      }
      return;
    }
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/reading-mode?publication_id=${Uri.encodeComponent(pubId)}'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final list = decoded is Map ? decoded['data'] : null;
        if (list is List && list.isNotEmpty) {
          final parsed = <Map<String, String>>[];
          for (int i = 0; i < list.length; i++) {
            final item = list[i];
            if (item is Map) {
              final rawContent = (item['content'] ?? item['excerpt'] ?? '').toString();
              final cleanText = ArticleService.stripHtmlToReadableText(rawContent);
              final pgNum = (item['page_number'] ?? item['slot_order'] ?? (i + 1)).toString();
              parsed.add({
                'id': (item['article_id'] ?? item['id'] ?? 'rm_$i').toString(),
                'page_number': pgNum,
                'page': 'Halaman $pgNum',
                'rubric': (item['category_name'] ?? 'MODE BACA').toString().toUpperCase(),
                'title': (item['title'] ?? '').toString(),
                'summary': (item['excerpt'] ?? '').toString().isNotEmpty ? item['excerpt'].toString() : cleanText,
                'content': cleanText,
                'category': (item['category_name'] ?? 'Mode Baca').toString(),
                'author_name': (item['author_name'] ?? 'Redaksi Magelang Ekspres').toString(),
                'source_file': (item['source_file'] ?? '').toString(),
                'cover_image': (item['cover_image'] ?? '').toString(),
                'cover_url': (item['cover_image'] ?? '').toString(),
                'share_slug': (item['share_slug'] ?? 'mode-baca-${item['id'] ?? i}').toString(),
                'date': (widget.publication?['publication_date'] ?? 'Edisi Terkini').toString(),
              });
            }
          }
          if (parsed.isNotEmpty) {
            _readingModeCache[pubId] = parsed;
            if (mounted) {
              setState(() => _liveReadingModeArticles = parsed);
            }
          }
        }
      }
    } catch (_) {}
  }

  void _copyShareLink(String slug) {
    final pubId = widget.publication?['id']?.toString() ?? '1';
    final shareUrl = '${ApiConfig.serverOrigin}/portal-web/?read=${Uri.encodeComponent(slug)}&edition=${Uri.encodeComponent(pubId)}';
    Clipboard.setData(ClipboardData(text: shareUrl));
    setState(() => _copiedShareSlug = slug);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _copiedShareSlug == slug) {
        setState(() => _copiedShareSlug = null);
      }
    });
  }

  Future<void> _loadReaderPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final scale = prefs.getDouble('me_epaper_text_scale');
      final themeIdx = prefs.getInt('me_epaper_text_theme');
      if (!mounted) return;
      setState(() {
        if (scale != null && scale >= 0.75 && scale <= 1.50) {
          _readerFontScale = scale;
        }
        if (themeIdx != null && themeIdx >= 0 && themeIdx < _ReaderThemeMode.values.length) {
          _readerTheme = _ReaderThemeMode.values[themeIdx];
        } else if (Theme.of(context).brightness == Brightness.dark) {
          _readerTheme = _ReaderThemeMode.dark;
        }
      });
    } catch (_) {}
  }

  void _setReaderFontScale(double scale) {
    final clamped = scale.clamp(0.75, 1.50);
    setState(() => _readerFontScale = clamped);
    SharedPreferences.getInstance()
        .then((p) => p.setDouble('me_epaper_text_scale', clamped))
        .catchError((_) => false);
  }

  void _setReaderTheme(_ReaderThemeMode mode) {
    setState(() => _readerTheme = mode);
    SharedPreferences.getInstance()
        .then((p) => p.setInt('me_epaper_text_theme', mode.index))
        .catchError((_) => false);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<String> _resolveEditionPageUrls() {
    final publication = widget.publication ?? {};
    final pubId = publication['id']?.toString() ?? 'default';
    final rawPages = publication['pages'];
    final urls = <String>[];

    if (rawPages is List && rawPages.isNotEmpty) {
      for (final item in rawPages) {
        if (item is Map) {
          final u = (item['url'] ?? item['file_url'] ?? '').toString().trim();
          if (u.isNotEmpty) {
            final resolved = ApiConfig.resolvePdfUrl(u, id: pubId);
            if (resolved.isNotEmpty) urls.add(resolved);
          }
        }
      }
    }

    if (urls.isEmpty) {
      final rawPdf = publication['pdf_url']?.toString();
      final resolved = ApiConfig.resolvePdfUrl(rawPdf, id: pubId);
      if (resolved.isNotEmpty) urls.add(resolved);
    }
    return urls;
  }

  Future<Uint8List?> _downloadPdfBytes(String resolvedPdfUrl) async {
    if (_pdfMemoryCache.containsKey(resolvedPdfUrl)) {
      return _pdfMemoryCache[resolvedPdfUrl];
    }
    final isRemoteHttp =
        resolvedPdfUrl.startsWith('http://') || resolvedPdfUrl.startsWith('https://');

    Uint8List? bytes;
    if (isRemoteHttp) {
      try {
        final response = await http
            .get(Uri.parse(resolvedPdfUrl), headers: ApiConfig.headers)
            .timeout(const Duration(seconds: 20));
        if (response.statusCode == 200 &&
            response.bodyBytes.length > 100 &&
            response.bodyBytes[0] == 0x25 &&
            response.bodyBytes[1] == 0x50) {
          bytes = response.bodyBytes;
        }
      } catch (netErr) {
        debugPrint('[EpaperScreen] Gagal mengunduh PDF dari server: $netErr');
      }
    } else if (!isRemoteHttp) {
      if (_preloadedSamplePdf != null) {
        bytes = _preloadedSamplePdf;
      } else {
        final byteData = await rootBundle.load('assets/sample_epaper.pdf');
        bytes = byteData.buffer.asUint8List();
        _preloadedSamplePdf = bytes;
      }
    }

    if (bytes != null && bytes.isNotEmpty) {
      if (_pdfMemoryCache.length >= 32) {
        _pdfMemoryCache.remove(_pdfMemoryCache.keys.first);
      }
      _pdfMemoryCache[resolvedPdfUrl] = bytes;
    }
    return bytes;
  }

  void _prefetchAdjacentPages(int centerPage) {
    if (!_isPerPagePdfMode) return;
    final targets = [centerPage + 1, centerPage + 2, centerPage - 1, centerPage + 3]
        .where((p) => p >= 1 && p <= _editionPageUrls.length);
    for (final p in targets) {
      final url = _editionPageUrls[p - 1];
      if (_pdfMemoryCache.containsKey(url) || _prefetchingPages.contains(p)) continue;
      _prefetchingPages.add(p);
      _downloadPdfBytes(url).whenComplete(() => _prefetchingPages.remove(p));
    }
  }

  Future<void> _loadPageAt(int pageNum) async {
    final safePage = pageNum.clamp(1, _editionPageUrls.isNotEmpty ? _editionPageUrls.length : 1);
    _pendingTargetPage = safePage;
    final pubId = widget.publication?['id']?.toString() ?? 'default';
    final targetUrl = _editionPageUrls.isNotEmpty
        ? _editionPageUrls[safePage - 1]
        : ApiConfig.resolvePdfUrl(widget.publication?['pdf_url']?.toString(), id: pubId);

    if (_pdfMemoryCache.containsKey(targetUrl)) {
      if (!mounted) return;
      setState(() {
        _pdfBytes = _pdfMemoryCache[targetUrl];
        _isLoadingPdf = false;
        _errorMessage = null;
        _pageNumber = safePage;
        _zoomRatio = 1.0;
      });
      _prefetchAdjacentPages(safePage);
      return;
    }

    if (mounted) {
      setState(() {
        _pageNumber = safePage;
        _isLoadingPdf = true;
        _errorMessage = null;
      });
    }

    try {
      final bytes = await _downloadPdfBytes(targetUrl);
      if (!mounted || _pendingTargetPage != safePage) return;

      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _errorMessage = 'Gagal memuat halaman $safePage PDF koran dari server.';
          _isLoadingPdf = false;
        });
        return;
      }

      setState(() {
        _pdfBytes = bytes;
        _isLoadingPdf = false;
        _errorMessage = null;
        _pageNumber = safePage;
        _zoomRatio = 1.0;
      });
      _prefetchAdjacentPages(safePage);
    } catch (e) {
      if (!mounted || _pendingTargetPage != safePage) return;
      setState(() {
        _errorMessage = 'Gagal memuat file PDF: $e';
        _isLoadingPdf = false;
      });
    }
  }

  Future<void> _loadPdfDocument() async {
    if (!_pdfrxInitialized) {
      _pdfrxInitialized = true;
      try {
        await pdfrxFlutterInitialize();
      } catch (e) {
        debugPrint('[EpaperScreen] pdfrx lazy init notice: $e');
      }
    }

    _editionPageUrls = _resolveEditionPageUrls();
    if (_editionPageUrls.length > 1) {
      _totalPages = _editionPageUrls.length;
    }
    await _loadPageAt(_pageNumber);
  }

  /// Gabungkan 5 artikel Mode Baca asli dari edisi publikasi agar selalu aktual & dilengkapi foto + Share Link
  List<Map<String, String>> _buildEditionTextItems() {
    if (_liveReadingModeArticles.isNotEmpty) {
      return _liveReadingModeArticles;
    }
    final List<Map<String, String>> result = [];
    final pub = widget.publication ?? {};
    final pubDate = pub['publication_date']?.toString() ?? 'Hari ini';
    final rawArticles = pub['articles'];

    if (rawArticles is List && rawArticles.isNotEmpty) {
      for (int i = 0; i < rawArticles.length; i++) {
        final item = rawArticles[i];
        if (item is Map) {
          final title = (item['title'] ?? '').toString().trim();
          if (title.isEmpty) continue;
          final pageNum = (item['page_number'] ?? item['page'] ?? (i + 1)).toString();
          final cat = (item['category_name'] ?? item['category'] ?? 'Berita Utama').toString();
          final author = (item['author_name'] ?? 'Redaksi Magelang Ekspres').toString();
          final rawContent = (item['content'] ?? item['summary'] ?? item['excerpt'] ?? '').toString();
          final cleanContent = ArticleService.stripHtmlToReadableText(rawContent);
          final coverImg = (item['cover_image'] ?? item['cover_url'] ?? '').toString();
          result.add({
            'id': (item['id'] ?? 'ep_${pub['id']}_$i').toString(),
            'page_number': pageNum,
            'page': 'Halaman $pageNum',
            'rubric': cat.toUpperCase(),
            'title': title,
            'summary': (item['excerpt'] ?? '').toString().isNotEmpty
                ? item['excerpt'].toString()
                : cleanContent,
            'content': cleanContent,
            'category': cat,
            'author_name': author,
            'source_file': (item['source_file'] ?? '').toString(),
            'cover_image': coverImg,
            'cover_url': coverImg,
            'date': pubDate,
          });
        }
      }
    }

    return result;
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
  }

  void _applyPdfZoom(double targetRatio) {
    if (!_pdfController.isReady) return;
    final clampedRatio = targetRatio.clamp(0.75, 3.0);
    final nextScale = (_baseZoom * clampedRatio).clamp(_pdfController.minScale, _pdfController.maxScale);
    _pdfController.setZoom(_pdfController.centerPosition, nextScale);
    setState(() => _zoomRatio = clampedRatio);
  }

  void _zoomIn() => _applyPdfZoom(_zoomRatio + 0.25);

  void _zoomOut() => _applyPdfZoom(_zoomRatio - 0.25);

  void _resetZoom() => _applyPdfZoom(1.0);

  void _jumpToPage(int target) {
    final safePage = target.clamp(1, _totalPages);
    if (_isPerPagePdfMode) {
      _loadPageAt(safePage);
      return;
    }
    if (!_pdfController.isReady) return;
    _pdfController.goToPage(pageNumber: safePage);
    setState(() => _pageNumber = safePage);
  }

  void _prevPage() {
    if (_pageNumber > 1) _jumpToPage(_pageNumber - 1);
  }

  void _nextPage() {
    if (_pageNumber < _totalPages) _jumpToPage(_pageNumber + 1);
  }

  void _showJumpToPageDialog() {
    int target = _pageNumber;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.menu_book_rounded, color: Color(0xFF0284C7)),
            SizedBox(width: 8),
            Text('Menuju Halaman', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pilih nomor halaman koran (1 sampai $_totalPages):',
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
            ),
            const SizedBox(height: 12),
            TextField(
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '1 - $_totalPages',
                prefixIcon: const Icon(Icons.menu_book),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (val) {
                final n = int.tryParse(val);
                if (n != null) target = n;
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              if (target >= 1 && target <= _totalPages) {
                Navigator.pop(ctx);
                _jumpToPage(target);
              }
            },
            child: const Text('Buka Halaman', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadPdf(String url) async {
    if (url.isEmpty) return;
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('[EpaperScreen] Unduh PDF notice: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final publication = widget.publication ?? {};
    final title = publication['title']?.toString() ?? 'Koran Magelang Ekspres Edisi Digital';
    final rawPdf = publication['pdf_url']?.toString();
    final pubId = publication['id']?.toString();
    final resolvedPdfUrl = ApiConfig.resolvePdfUrl(rawPdf, id: pubId);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC);
    final barBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final isPremium = SubscriptionService.isEditionPremium(publication);
    if (isPremium && !SubscriptionService.isVip) {
      return Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 0,
          backgroundColor: barBg,
          elevation: 0,
          title: const AppBrandHeader(
            showBackButton: true,
            showBottomDivider: false,
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFF59E0B), width: 2),
                  ),
                  child: const Icon(Icons.lock_rounded, size: 42, color: Color(0xFFF59E0B)),
                ),
                const SizedBox(height: 20),
                Text(
                  'Edisi Khusus Pelanggan Premium',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Edisi "$title" hanya dapat diakses oleh pelanggan aktif koran digital Magelang Ekspres.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: textSecondary, height: 1.4),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(builder: (_) => const PremiumScreen()),
                      );
                    },
                    icon: const Icon(Icons.workspace_premium, color: Colors.white, size: 20),
                    label: const Text(
                      'Berlangganan Premium Sekarang',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF135CA8),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('Kembali ke Beranda', style: TextStyle(color: textSecondary, fontSize: 12)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                // Header & TabBar dalam AnimatedSize agar masuk/keluar layar penuh MULUS 0 ms tanpa reload PDF
                AnimatedSize(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  child: _isFullscreen
                      ? const SizedBox.shrink()
                      : Material(
                          color: barBg,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppBrandHeader(
                                showBackButton: true,
                                showBottomDivider: false,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Layar Penuh',
                                      icon: Icon(Icons.fullscreen, size: 20, color: textPrimary),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                      onPressed: _toggleFullscreen,
                                    ),
                                    IconButton(
                                      tooltip: 'Unduh Edisi PDF',
                                      icon: Icon(Icons.download_rounded, size: 20, color: textPrimary),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                      onPressed: () => _downloadPdf(resolvedPdfUrl),
                                    ),
                                    IconButton(
                                      tooltip: widget.isSaved ? 'Hapus bookmark' : 'Simpan bookmark',
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                      onPressed: widget.onToggleSaved,
                                      icon: Icon(
                                        widget.isSaved ? Icons.bookmark : Icons.bookmark_border,
                                        color: widget.isSaved ? Colors.red : textPrimary,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  color: barBg,
                                  border: Border(bottom: BorderSide(color: borderColor)),
                                ),
                                child: TabBar(
                                  controller: _tabController,
                                  labelColor: const Color(0xFF0284C7),
                                  unselectedLabelColor: textSecondary,
                                  indicatorColor: const Color(0xFF0284C7),
                                  indicatorWeight: 3,
                                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  tabs: const [
                                    Tab(icon: Icon(Icons.view_day_rounded, size: 18), text: 'Mode Baca Koran'),
                                    Tab(icon: Icon(Icons.article_outlined, size: 18), text: 'Mode Baca Teks'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _buildVerticalScrollEpaperReader(isDark),
                      _buildAdaptiveTextReadingView(isDark),
                    ],
                  ),
                ),
              ],
            ),
            if (_isFullscreen)
              Positioned(
                top: 10,
                right: 12,
                child: Material(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    onTap: _toggleFullscreen,
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.fullscreen_exit, color: textPrimary, size: 17),
                          const SizedBox(width: 5),
                          Text(
                            'Keluar Layar Penuh',
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// =========================================================================
  /// 1. MODE BACA KORAN — GULIR KE BAWAH (SUPERKILAT, 100% FIT-TO-SCREEN)
  /// =========================================================================
  Widget _buildVerticalScrollEpaperReader(bool isDark) {
    final canvasBg = isDark ? const Color(0xFF0B1320) : const Color(0xFFF1F5F9);
    final barBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    // Dukung edisi hasil Upload Folder berisi halaman gambar (100% fit-to-screen tanpa terpotong)
    final rawFolderPages = widget.publication?['pages'];
    final List<String> folderImageUrls = [];
    if (rawFolderPages is List) {
      for (final pg in rawFolderPages) {
        if (pg is Map) {
          final pType = (pg['type'] ?? pg['file_type'] ?? '').toString();
          final pUrl = (pg['url'] ?? pg['file_url'] ?? '').toString();
          if (pType == 'image' && pUrl.isNotEmpty) {
            final resolved = ApiConfig.resolveImageUrl(pUrl);
            if (resolved.isNotEmpty) folderImageUrls.add(resolved);
          }
        }
      }
    }
    if (folderImageUrls.isNotEmpty) {
      return Container(
        color: canvasBg,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 28),
          itemCount: folderImageUrls.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (ctx, i) => Container(
            decoration: BoxDecoration(
              color: barBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 3.5,
                  child: CachedNetworkImage(
                    imageUrl: folderImageUrls[i],
                    fit: BoxFit.contain,
                    width: double.infinity,
                    placeholder: (_, __) => const SizedBox(
                      height: 320,
                      child: Center(child: CircularProgressIndicator(color: Color(0xFF0284C7))),
                    ),
                    errorWidget: (_, __, ___) => const SizedBox(
                      height: 220,
                      child: Center(child: Icon(Icons.broken_image_outlined, size: 36)),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Halaman ${i + 1} dari ${folderImageUrls.length}',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isLoadingPdf) {
      return Container(
        color: canvasBg,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Color(0xFF0284C7)),
              const SizedBox(height: 14),
              Text(
                'Menyiapkan Halaman Koran...',
                style: TextStyle(color: textPrimary, fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null || _pdfBytes == null) {
      return _buildPdfErrorView(canvasBg, textPrimary, textSecondary);
    }

    return Container(
      color: canvasBg,
      child: Column(
        children: [
          // Toolbar ringkas: Indikator Halaman + Zoom In/Out
          if (!_isFullscreen)
            Container(
              margin: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: barBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: _showJumpToPageDialog,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Halaman $_pageNumber dari $_totalPages',
                            style: TextStyle(
                              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Icon(
                            Icons.arrow_drop_down,
                            size: 16,
                            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(Icons.zoom_out_rounded, color: textSecondary, size: 20),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    onPressed: _zoomOut,
                  ),
                  InkWell(
                    onTap: _resetZoom,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: Text(
                        '${(_zoomRatio * 100).round()}%',
                        style: const TextStyle(
                          color: Color(0xFF0284C7),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.zoom_in_rounded, color: textSecondary, size: 20),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    onPressed: _zoomIn,
                  ),
                ],
              ),
            ),

          // Pembaca Koran Gulir Vertikal ke Bawah (Scroll terus tanpa patah & stabil saat fullscreen)
          Expanded(
            child: PdfViewer.data(
              _pdfBytes!,
              key: ValueKey<String>('epaper_pdf_${widget.publication?['id'] ?? 'edisi'}_p${_isPerPagePdfMode ? _pageNumber : 0}'),
              sourceName: 'epaper_${widget.publication?['id'] ?? 'edisi'}_p${_isPerPagePdfMode ? _pageNumber : 1}.pdf',
              controller: _pdfController,
              params: PdfViewerParams(
                margin: 10,
                backgroundColor: canvasBg,
                onViewerReady: (document, controller) {
                  if (!mounted) return;
                  setState(() {
                    if (!_isPerPagePdfMode) {
                      _totalPages = document.pages.length;
                      _pageNumber = controller.pageNumber ?? 1;
                    } else {
                      _totalPages = _editionPageUrls.length;
                    }
                    _baseZoom = controller.currentZoom > 0 ? controller.currentZoom : 1.0;
                    _zoomRatio = 1.0;
                  });
                },
                onPageChanged: (pageNumber) {
                  if (!mounted || pageNumber == null || _isPerPagePdfMode) return;
                  if (pageNumber != _pageNumber) {
                    setState(() => _pageNumber = pageNumber);
                  }
                },
              ),
            ),
          ),

          // Bottom Navigation Persis Referensi: < [Page] > dari [Total] & [ ☰ Mode Artikel ]
          if (!_isFullscreen)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: barBg,
                border: Border(top: BorderSide(color: borderColor)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
                    offset: const Offset(0, -2),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    // < [1] > dari 10
                    Material(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        onTap: _pageNumber > 1 ? _prevPage : null,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: 20,
                            color: _pageNumber > 1 ? textPrimary : textSecondary.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: _showJumpToPageDialog,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor),
                        ),
                        child: Text(
                          '$_pageNumber',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Material(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        onTap: _pageNumber < _totalPages ? _nextPage : null,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: _pageNumber < _totalPages ? textPrimary : textSecondary.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'dari $_totalPages',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                    const Spacer(),
                    // [ ☰ Mode Artikel ] Button
                    Material(
                      color: const Color(0xFF0284C7),
                      borderRadius: BorderRadius.circular(10),
                      elevation: 1,
                      child: InkWell(
                        onTap: () => _showModeArtikelBottomSheet(isDark),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.menu_rounded, size: 16, color: Colors.white),
                              SizedBox(width: 6),
                              Text(
                                'Mode Artikel',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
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

  /// =========================================================================
  /// 2. MODE BACA TEKS NYAMAN (TEMA SIANG/GELAP + ZOOM TEKS & GAMBAR)
  /// =========================================================================
  Widget _buildAdaptiveTextReadingView(bool systemDark) {
    Color canvasBg;
    Color cardBg;
    Color borderColor;
    Color textPrimary;
    Color textSecondary;

    switch (_readerTheme) {
      case _ReaderThemeMode.dark:
        canvasBg = const Color(0xFF090D16);
        cardBg = const Color(0xFF141C2B);
        borderColor = const Color(0xFF283548);
        textPrimary = const Color(0xFFF1F5F9);
        textSecondary = const Color(0xFF94A3B8);
        break;
      case _ReaderThemeMode.light:
        canvasBg = const Color(0xFFF8FAFC);
        cardBg = Colors.white;
        borderColor = const Color(0xFFE2E8F0);
        textPrimary = const Color(0xFF0F172A);
        textSecondary = const Color(0xFF475569);
        break;
    }

    final items = _buildEditionTextItems();

    return Container(
      color: canvasBg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                _buildThemeChip('Siang', _ReaderThemeMode.light, Colors.white, const Color(0xFF0F172A)),
                const SizedBox(width: 6),
                _buildThemeChip('Gelap', _ReaderThemeMode.dark, const Color(0xFF0F172A), Colors.white),
                const Spacer(),
                IconButton(
                  tooltip: 'Perkecil Teks & Gambar',
                  icon: Icon(Icons.zoom_out_rounded, size: 19, color: textPrimary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: () => _setReaderFontScale(_readerFontScale - 0.1),
                ),
                InkWell(
                  onTap: () => _setReaderFontScale(1.0),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                    child: Text(
                      '${(_readerFontScale * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Perbesar Teks & Gambar',
                  icon: Icon(Icons.zoom_in_rounded, size: 19, color: textPrimary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: () => _setReaderFontScale(_readerFontScale + 0.1),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final p = items[i];
                final itemImg = ApiConfig.resolveImageUrl(p['cover_url']);
                final scaledThumbH = (150.0 * _readerFontScale).clamp(105.0, 260.0);
                return InkWell(
                  onTap: () {
                    if (widget.onOpenArticle != null) {
                      widget.onOpenArticle!({
                        'id': p['id'] ?? 'epaper_art_${i + 1}',
                        'title': p['title'] ?? '',
                        'category': p['category'] ?? 'Berita',
                        'date': p['date'] ?? 'Hari ini',
                        'author_name': p['author_name'] ?? 'Redaksi Magelang Ekspres',
                        'cover_url': p['cover_url'] ?? '',
                        'excerpt': p['summary'] ?? '',
                        'content': (p['content'] ?? '').isNotEmpty ? p['content']! : (p['summary'] ?? ''),
                      });
                    }
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                p['page'] ?? 'Hal ${i + 1}',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10 * _readerFontScale,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                p['rubric'] ?? 'BERITA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: const Color(0xFF0284C7),
                                  fontSize: 10.5 * _readerFontScale,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Icon(Icons.arrow_forward_ios_rounded, size: 12, color: textSecondary),
                          ],
                        ),
                        if (itemImg.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: CachedNetworkImage(
                              imageUrl: itemImg,
                              width: double.infinity,
                              height: scaledThumbH,
                              fit: BoxFit.cover,
                              memCacheWidth: 700,
                              placeholder: (_, __) => Container(
                                height: scaledThumbH,
                                color: borderColor.withValues(alpha: 0.3),
                              ),
                              errorWidget: (_, __, ___) => const SizedBox.shrink(),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Text(
                          p['title'] ?? '',
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 16 * _readerFontScale,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          p['summary'] ?? '',
                          style: TextStyle(
                            fontSize: 13.5 * _readerFontScale,
                            color: textSecondary,
                            height: 1.65,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Text(
                                  'Baca Berita Lengkap',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(Icons.arrow_forward_rounded, size: 13, color: Color(0xFF0284C7)),
                              ],
                            ),
                            InkWell(
                              onTap: () => _copyShareLink(p['share_slug'] ?? 'mode-baca-${p['id'] ?? i}'),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _copiedShareSlug == (p['share_slug'] ?? 'mode-baca-${p['id'] ?? i}')
                                      ? const Color(0xFFDCFCE7)
                                      : const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _copiedShareSlug == (p['share_slug'] ?? 'mode-baca-${p['id'] ?? i}')
                                          ? Icons.check_rounded
                                          : Icons.link_rounded,
                                      size: 13,
                                      color: _copiedShareSlug == (p['share_slug'] ?? 'mode-baca-${p['id'] ?? i}')
                                          ? const Color(0xFF15803D)
                                          : const Color(0xFF0369A1),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _copiedShareSlug == (p['share_slug'] ?? 'mode-baca-${p['id'] ?? i}')
                                          ? 'Link Disalin!'
                                          : 'Share Link',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: _copiedShareSlug == (p['share_slug'] ?? 'mode-baca-${p['id'] ?? i}')
                                            ? const Color(0xFF15803D)
                                            : const Color(0xFF0369A1),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeChip(String label, _ReaderThemeMode mode, Color bg, Color fg) {
    final active = _readerTheme == mode;
    return GestureDetector(
      onTap: () => _setReaderTheme(mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? const Color(0xFF0284C7) : Colors.grey.withValues(alpha: 0.4),
            width: active ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: fg,
          ),
        ),
      ),
    );
  }

  Widget _buildPdfErrorView(Color canvasBg, Color textPrimary, Color textSecondary) {
    return Container(
      color: canvasBg,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 48),
            const SizedBox(height: 14),
            Text(
              'Gagal Membuka E-Paper',
              style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage ?? 'Dokumen PDF tidak dapat dimuat.',
              textAlign: TextAlign.center,
              style: TextStyle(color: textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadPdfDocument,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Muat Ulang E-Paper', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }


  void _showModeArtikelBottomSheet(bool isDark) {
    final sheetBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    // Ambil artikel yang sesuai dengan halaman aktif (_pageNumber)
    final allArticles = _buildEditionTextItems();
    final pageArticles = allArticles.where((a) {
      final pn = int.tryParse(a['page_number'] ?? a['page'] ?? '') ?? 1;
      return pn == _pageNumber;
    }).toList();

    // Jika halaman belum memiliki artikel khusus, tampilkan seluruh artikel edisi
    final displayArticles = pageArticles.isNotEmpty
        ? pageArticles
        : allArticles;

    showModalBottomSheet(
      context: context,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Mode Artikel — Hal. $_pageNumber',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                      color: textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (displayArticles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'Tidak ada artikel teks pada halaman ini.',
                        style: TextStyle(color: textSecondary, fontSize: 13),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: displayArticles.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) {
                        final art = displayArticles[i];
                        final imgUrl = ApiConfig.resolveImageUrl(art['cover_image'] ?? art['image'] ?? '');
                        final title = art['title'] ?? 'Artikel Berita';
                        final rubric = (art['category'] ?? art['category_name'] ?? 'Berita').toUpperCase();

                        return InkWell(
                          onTap: () {
                            Navigator.pop(ctx);
                            _openSimpleArticleDialog(art, isDark);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: textPrimary,
                                          height: 1.3,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        rubric,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: textSecondary,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (imgUrl.isNotEmpty) ...[
                                  const SizedBox(width: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: CachedNetworkImage(
                                      imageUrl: imgUrl,
                                      width: 60,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, __, ___) => const SizedBox.shrink(),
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
            ),
          ),
        );
      },
    );
  }

  void _openSimpleArticleDialog(Map<String, String> art, bool isDark) {
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final imgUrl = ApiConfig.resolveImageUrl(art['cover_url'] ?? art['cover_image'] ?? art['image'] ?? '');
    final title = art['title'] ?? 'Artikel Berita';
    final category = (art['category'] ?? art['category_name'] ?? 'BERITA').toUpperCase();
    final rawContent = (art['content'] ?? art['summary'] ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();
    final firstChar = rawContent.isNotEmpty ? rawContent[0] : '';
    final restText = rawContent.length > 1 ? rawContent.substring(1) : '';
    double dialogFontSize = 15.5 * _readerFontScale;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'SimpleArticleReader',
      pageBuilder: (ctx, anim1, anim2) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Scaffold(
              backgroundColor: bg,
              body: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Hero Gelap dengan Cover + Tombol Kembali, Bookmark, & [Aa] (Referensi Gambar 2)
                    Stack(
                      children: [
                        SizedBox(
                          height: 290,
                          width: double.infinity,
                          child: imgUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: imgUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => Container(color: const Color(0xFF0F243D)),
                                )
                              : Container(color: const Color(0xFF0F243D)),
                        ),
                        Container(
                          height: 290,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                const Color(0xFF0B192C).withValues(alpha: 0.85),
                                const Color(0xFF0F243D).withValues(alpha: 0.72),
                                const Color(0xFF0B192C).withValues(alpha: 0.96),
                              ],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                        SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                                      onPressed: () => Navigator.pop(ctx),
                                    ),
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: Icon(
                                            widget.isSaved ? Icons.bookmark : Icons.bookmark_border,
                                            color: Colors.white,
                                          ),
                                          onPressed: widget.onToggleSaved,
                                        ),
                                        InkWell(
                                          onTap: () {
                                            setDialogState(() {
                                              dialogFontSize = dialogFontSize >= 20 ? 14.0 : dialogFontSize + 2.0;
                                            });
                                          },
                                          borderRadius: BorderRadius.circular(8),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.16),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: const Text(
                                              '[Aa]',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  category,
                                  style: const TextStyle(
                                    color: Color(0xFFFACC15),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w900,
                                    height: 1.28,
                                  ),
                                ),
                                if ((art['summary'] ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    art['summary']!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.82),
                                      fontSize: 12.5,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Konten Berita Bersih dengan Drop Cap
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Oleh ${art['author_name'] ?? 'Tim Redaksi'}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${art['date'] ?? 'Edisi Terkini'} • Halaman ${art['page_number'] ?? _pageNumber}${(art['source_file'] ?? '').isNotEmpty ? '\nSumber: ${art['source_file']}' : ' • Sumber: Arsip Redaksi Magelang Ekspres'}',
                            style: TextStyle(fontSize: 11.5, color: textSecondary),
                          ),
                          const SizedBox(height: 16),
                          if (firstChar.isNotEmpty)
                            RichText(
                              text: TextSpan(
                                children: [
                                  TextSpan(
                                    text: firstChar,
                                    style: TextStyle(
                                      fontSize: dialogFontSize * 2.2,
                                      fontWeight: FontWeight.w900,
                                      color: textPrimary,
                                      height: 1.0,
                                    ),
                                  ),
                                  TextSpan(
                                    text: restText,
                                    style: TextStyle(
                                      fontSize: dialogFontSize,
                                      height: 1.75,
                                      color: textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 28),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                final targetPage = int.tryParse(art['page_number'] ?? '') ?? _pageNumber;
                                if (targetPage > 0 && targetPage <= _totalPages) {
                                  _jumpToPage(targetPage);
                                }
                              },
                              icon: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 18),
                              label: const Text(
                                'Baca ePaper',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: 2,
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
        );
      },
    );
  }

}
