import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config/api_config.dart';
import '../services/article_service.dart';
import '../widgets/app_brand_header.dart';

enum _ArticleReadingTheme { light, sepia, dark }

class ArticleScreen extends StatefulWidget {
  const ArticleScreen({
    super.key,
    required this.article,
    required this.isSaved,
    required this.onToggleSaved,
  });

  final Map<String, String> article;
  final bool isSaved;
  final VoidCallback onToggleSaved;

  @override
  State<ArticleScreen> createState() => _ArticleScreenState();
}

class _ArticleScreenState extends State<ArticleScreen> {
  double _fontScale = 1.0;
  bool _isFullscreen = false;
  late bool _savedLocal;
  _ArticleReadingTheme? _readingTheme;

  @override
  void initState() {
    super.initState();
    _savedLocal = widget.isSaved;
    _loadReaderPrefs();
  }

  Future<void> _loadReaderPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final scale = prefs.getDouble('me_article_font_scale');
      final themeIdx = prefs.getInt('me_article_reader_theme');
      if (!mounted) return;
      setState(() {
        if (scale != null && scale >= 0.75 && scale <= 1.50) {
          _fontScale = scale;
        }
        if (themeIdx != null && themeIdx >= 0 && themeIdx < _ArticleReadingTheme.values.length) {
          _readingTheme = _ArticleReadingTheme.values[themeIdx];
        }
      });
    } catch (_) {}
  }

  void _setFontScale(double next) {
    final clamped = next.clamp(0.75, 1.50);
    setState(() => _fontScale = clamped);
    SharedPreferences.getInstance()
        .then((p) => p.setDouble('me_article_font_scale', clamped))
        .catchError((_) => false);
  }

  void _openImageLightbox(String imageUrl, String caption) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Center(
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 16,
              right: 16,
              child: SafeArea(
                child: IconButton(
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 20,
                child: SafeArea(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _setReadingTheme(_ArticleReadingTheme theme) {
    setState(() => _readingTheme = theme);
    SharedPreferences.getInstance()
        .then((p) => p.setInt('me_article_reader_theme', theme.index))
        .catchError((_) => false);
  }

  void _shareArticle() {
    final title = widget.article['title'] ?? 'Berita Magelang Ekspres';
    final excerpt = ArticleService.stripHtmlToReadableText(widget.article['excerpt'] ?? '');
    final url = '${ApiConfig.serverOrigin}/portal-web/index.html?article=${widget.article['id']}';
    Share.share('$title\n\n$excerpt\n\nBaca selengkapnya di Magelang Ekspres:\n$url');
  }

  int _estimateReadingMinutes(String text) {
    final words = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    return (words / 180).ceil().clamp(1, 30);
  }

  @override
  Widget build(BuildContext context) {
    final systemDark = Theme.of(context).brightness == Brightness.dark;
    final activeTheme =
        _readingTheme ?? (systemDark ? _ArticleReadingTheme.dark : _ArticleReadingTheme.light);

    Color scaffoldBg;
    Color toolbarBg;
    Color textTitleColor;
    Color textBodyColor;
    Color textExcerptColor;
    Color excerptBg;
    Color tagBg;
    Color tagBorder;
    Color tagTextColor;
    Color metaTextColor;
    Color dividerColor;

    switch (activeTheme) {
      case _ArticleReadingTheme.sepia:
        scaffoldBg = const Color(0xFFF6EFE0);
        toolbarBg = const Color(0xFFEDE2CB);
        textTitleColor = const Color(0xFF2D2113);
        textBodyColor = const Color(0xFF3E2F1E);
        textExcerptColor = const Color(0xFF53402A);
        excerptBg = const Color(0xFFEDE2CB);
        tagBg = const Color(0xFFEDE2CB);
        tagBorder = const Color(0xFFD8C5A3);
        tagTextColor = const Color(0xFF8A5416);
        metaTextColor = const Color(0xFF7A6347);
        dividerColor = const Color(0xFFD8C5A3);
        break;
      case _ArticleReadingTheme.dark:
        scaffoldBg = const Color(0xFF090D16);
        toolbarBg = const Color(0xFF111827);
        textTitleColor = Colors.white;
        textBodyColor = const Color(0xFFE2E8F0);
        textExcerptColor = const Color(0xFFCBD5E1);
        excerptBg = const Color(0xFF1E293B);
        tagBg = const Color(0xFF1E293B);
        tagBorder = const Color(0xFF334155);
        tagTextColor = const Color(0xFF38BDF8);
        metaTextColor = const Color(0xFF94A3B8);
        dividerColor = const Color(0xFF334155);
        break;
      case _ArticleReadingTheme.light:
        scaffoldBg = Colors.white;
        toolbarBg = const Color(0xFFF8FAFC);
        textTitleColor = const Color(0xFF0F172A);
        textBodyColor = const Color(0xFF1E293B);
        textExcerptColor = const Color(0xFF334155);
        excerptBg = const Color(0xFFF8FAFC);
        tagBg = const Color(0xFFF1F5F9);
        tagBorder = const Color(0xFFE2E8F0);
        tagTextColor = const Color(0xFF135CA8);
        metaTextColor = const Color(0xFF64748B);
        dividerColor = const Color(0xFFE2E8F0);
        break;
    }

    const blueBrand = Color(0xFF135CA8);

    final title = widget.article['title'] ?? 'Berita Magelang Ekspres';
    final category = widget.article['category'] ?? 'Berita';
    final date = widget.article['date'] ?? widget.article['published_at'] ?? 'Terkini';
    final author = widget.article['author_name'] ?? 'Redaksi Magelang Ekspres';
    final authorRole = widget.article['author_role'] ?? 'Wartawan';
    final coverUrl = ApiConfig.resolveImageUrl(widget.article['cover_url']);
    final rawExcerpt = widget.article['excerpt'] ?? '';
    final cleanExcerpt = ArticleService.stripHtmlToReadableText(rawExcerpt);
    final rawContent =
        widget.article['content'] ?? widget.article['body'] ?? widget.article['excerpt'] ?? '';
    final cleanContent = ArticleService.stripHtmlToReadableText(rawContent);
    final paragraphs = cleanContent
        .split(RegExp(r'\n\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final normalizedExcerpt = cleanExcerpt.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
    final normalizedContent = cleanContent.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
    final showExcerptBox = cleanExcerpt.isNotEmpty &&
        normalizedExcerpt != normalizedContent &&
        !normalizedContent.startsWith(normalizedExcerpt);
    final readMins = _estimateReadingMinutes(cleanContent);
    final scaledImageHeight = (220.0 * _fontScale).clamp(145.0, 390.0);
    final scaledMaxWidth = (740.0 * _fontScale).clamp(320.0, 1120.0);
    final scaledAvatarRadius = (16.0 * _fontScale).clamp(13.0, 24.0);

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                // Header & Toolbar dalam AnimatedSize agar masuk/keluar layar penuh MULUS tanpa reload
                AnimatedSize(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  child: _isFullscreen
                      ? const SizedBox.shrink()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppBrandHeader(
                              showBackButton: true,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      Icons.fullscreen_rounded,
                                      size: 20,
                                      color: systemDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                    tooltip: 'Mode Fokus Layar Penuh',
                                    onPressed: () => setState(() => _isFullscreen = true),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      _savedLocal ? Icons.bookmark : Icons.bookmark_border,
                                      color: _savedLocal
                                          ? Colors.red
                                          : (systemDark ? Colors.white : const Color(0xFF0F172A)),
                                      size: 20,
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                    tooltip: _savedLocal ? 'Hapus dari tersimpan' : 'Simpan berita',
                                    onPressed: () {
                                      setState(() => _savedLocal = !_savedLocal);
                                      widget.onToggleSaved();
                                    },
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      Icons.share_outlined,
                                      color: systemDark ? Colors.white : const Color(0xFF0F172A),
                                      size: 19,
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                    tooltip: 'Bagikan',
                                    onPressed: _shareArticle,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: toolbarBg,
                                border: Border(bottom: BorderSide(color: dividerColor)),
                              ),
                              child: Row(
                                children: [
                                  _buildThemeDot(
                                    'Terang',
                                    _ArticleReadingTheme.light,
                                    activeTheme,
                                    Colors.white,
                                    const Color(0xFF0F172A),
                                  ),
                                  const SizedBox(width: 6),
                                  _buildThemeDot(
                                    'Sepia',
                                    _ArticleReadingTheme.sepia,
                                    activeTheme,
                                    const Color(0xFFF6EFE0),
                                    const Color(0xFF4A3723),
                                  ),
                                  const SizedBox(width: 6),
                                  _buildThemeDot(
                                    'Gelap',
                                    _ArticleReadingTheme.dark,
                                    activeTheme,
                                    const Color(0xFF0F172A),
                                    Colors.white,
                                  ),
                                  const Spacer(),
                                  InkWell(
                                    onTap: () => _setFontScale(_fontScale - 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.zoom_out_rounded, size: 16, color: textTitleColor),
                                          const SizedBox(width: 2),
                                          Text(
                                            'A-',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                              color: textTitleColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _setFontScale(1.0),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                      child: Text(
                                        '${(_fontScale * 100).round()}%',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: blueBrand,
                                        ),
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _setFontScale(_fontScale + 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'A+',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: textTitleColor,
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          Icon(Icons.zoom_in_rounded, size: 16, color: textTitleColor),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),

              // Konten Artikel Responsif (Zoom memengaruhi teks & gambar sekaligus)
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: scaledMaxWidth),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        18,
                        _isFullscreen ? 48 : 14,
                        18,
                        44,
                      ),
                      children: [
                        // Kategori, Tanggal & Estimasi Waktu Baca
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: blueBrand.withValues(
                                  alpha: activeTheme == _ArticleReadingTheme.dark ? 0.25 : 0.1,
                                ),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                category.toUpperCase(),
                                style: TextStyle(
                                  color: activeTheme == _ArticleReadingTheme.dark
                                      ? const Color(0xFF38BDF8)
                                      : blueBrand,
                                  fontSize: 10 * _fontScale,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.access_time, size: 13 * _fontScale, color: metaTextColor),
                                const SizedBox(width: 4),
                                Text(date, style: TextStyle(color: metaTextColor, fontSize: 11 * _fontScale)),
                                Text(' • ~$readMins mnt baca',
                                    style: TextStyle(color: metaTextColor, fontSize: 11 * _fontScale)),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Judul Berita
                        Text(
                          title,
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 21 * _fontScale,
                            fontWeight: FontWeight.w900,
                            color: textTitleColor,
                            height: 1.32,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Info Penulis
                        Row(
                          children: [
                            CircleAvatar(
                              radius: scaledAvatarRadius,
                              backgroundColor: activeTheme == _ArticleReadingTheme.dark
                                  ? const Color(0xFF38BDF8)
                                  : const Color(0xFF0F172A),
                              child: Icon(
                                Icons.person,
                                color: activeTheme == _ArticleReadingTheme.dark
                                    ? const Color(0xFF0F172A)
                                    : Colors.white,
                                size: scaledAvatarRadius * 1.12,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    author,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5 * _fontScale,
                                      color: textTitleColor,
                                    ),
                                  ),
                                  Text(
                                    '$authorRole • Magelang Ekspres',
                                    style: TextStyle(fontSize: 10.5 * _fontScale, color: metaTextColor),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Gambar Utama Berita (Ikut membesar/mengecil sesuai Zoom + ketuk untuk perbesar penuh)
                        if (coverUrl.isNotEmpty) ...[
                          GestureDetector(
                            onTap: () => _openImageLightbox(coverUrl, title),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              curve: Curves.easeOut,
                              width: double.infinity,
                              height: scaledImageHeight,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: CachedNetworkImage(
                                      imageUrl: coverUrl,
                                      width: double.infinity,
                                      height: scaledImageHeight,
                                      fit: BoxFit.cover,
                                      memCacheWidth: 1000,
                                      placeholder: (_, __) => Container(
                                        height: scaledImageHeight,
                                        color: excerptBg,
                                      ),
                                      errorWidget: (_, __, ___) => Container(
                                        height: scaledImageHeight,
                                        color: excerptBg,
                                        alignment: Alignment.center,
                                        child: Icon(Icons.image_outlined, size: 42, color: metaTextColor),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 10,
                                    bottom: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.55),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.zoom_out_map_rounded, size: 13, color: Colors.white),
                                          SizedBox(width: 4),
                                          Text(
                                            'Perbesar',
                                            style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Lead / Ringkasan (hanya tampil jika berbeda dari isi tubuh berita)
                        if (showExcerptBox)
                          Container(
                            padding: const EdgeInsets.all(14),
                            margin: const EdgeInsets.only(bottom: 16),
                            decoration: BoxDecoration(
                              color: excerptBg,
                              borderRadius: BorderRadius.circular(12),
                              border: const Border(
                                left: BorderSide(color: blueBrand, width: 4),
                              ),
                            ),
                            child: Text(
                              cleanExcerpt,
                              style: TextStyle(
                                fontSize: 14 * _fontScale,
                                fontWeight: FontWeight.w600,
                                color: textExcerptColor,
                                height: 1.65,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),

                        // Paragraf Tubuh Berita (bersih tanpa tag HTML mentah)
                        for (final para in paragraphs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Text(
                              para,
                              style: TextStyle(
                                fontSize: 15 * _fontScale,
                                color: textBodyColor,
                                height: 1.82,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),

                        const SizedBox(height: 18),
                        Divider(color: dividerColor),
                        const SizedBox(height: 12),

                        // Tagar
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            '#MagelangEkspres',
                            '#KeduRaya',
                            '#BeritaTerkini',
                            '#$category',
                          ]
                              .map(
                                (tag) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: tagBg,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: tagBorder),
                                  ),
                                  child: Text(
                                    tag,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: tagTextColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 20),

                        // Kartu Redaksi
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.verified, color: Color(0xFFF59E0B), size: 24),
                              SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Magelang Ekspres',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      'Akurat, Terpercaya, dan Menginspirasi',
                                      style: TextStyle(
                                        color: Color(0xFF94A3B8),
                                        fontSize: 10,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Tombol Keluar Mode Fokus Layar Penuh
          if (_isFullscreen)
            Positioned(
              top: 10,
              right: 12,
              child: Material(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => setState(() => _isFullscreen = false),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fullscreen_exit, color: Colors.white, size: 18),
                        SizedBox(width: 5),
                        Text(
                          'Keluar Fokus',
                          style: TextStyle(
                            color: Colors.white,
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

  Widget _buildThemeDot(
    String label,
    _ArticleReadingTheme mode,
    _ArticleReadingTheme active,
    Color bg,
    Color fg,
  ) {
    final isSelected = mode == active;
    return GestureDetector(
      onTap: () => _setReadingTheme(mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? const Color(0xFF0284C7) : Colors.grey.withValues(alpha: 0.4),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: fg,
          ),
        ),
      ),
    );
  }
}
