import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import '../core/network/offline_cache_manager.dart';

class ArticleService {
  static final List<Map<String, String>> _fallbackArticles = [
    {
      'id': '1',
      'title': 'KDM Dicari Prabowo, Ternyata Lagi Sibuk Padamkan Kebakaran Gunung Ciremai',
      'slug': 'kdm-dicari-prabowo-ternyata-lagi-sibuk-padamkan-kebakaran-gunung-ciremai',
      'category': 'Nasional',
      'date': '2026-11-05',
      'published_at': '2026-11-05 08:30:00',
      'excerpt': 'Presiden Prabowo mencari Gubernur Jabar Dedi Mulyadi saat Rakornas TPAKD 2026 di Jakarta. Ternyata KDM sedang memimpin langsung penanganan tanggap darurat di lereng Gunung Ciremai.',
      'body': 'Presiden RI Prabowo Subianto secara langsung mencari keberadaan Gubernur Jawa Barat Dedi Mulyadi (KDM) dalam agenda Rakornas TPAKD 2026 di Jakarta Convention Center.\n\nSetelah dikonfirmasi kepada jajaran Pemprov Jawa Barat, KDM ternyata sedang memimpin langsung penanganan tanggap darurat pemadaman titik api kebakaran hutan di lereng Gunung Ciremai bersama tim gabungan relawan, BPBD, TNI, dan Polri.',
      'content': 'Presiden RI Prabowo Subianto secara langsung mencari keberadaan Gubernur Jawa Barat Dedi Mulyadi (KDM) dalam agenda Rakornas TPAKD 2026 di Jakarta Convention Center.\n\nSetelah dikonfirmasi kepada jajaran Pemprov Jawa Barat, KDM ternyata sedang memimpin langsung penanganan tanggap darurat pemadaman titik api kebakaran hutan di lereng Gunung Ciremai bersama tim gabungan relawan, BPBD, TNI, dan Polri.',
      'cover_url': 'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?w=800',
      'author_name': 'Wiwid Arif',
      'author_role': 'Admin/Wartawan',
    },
    {
      'id': '2',
      'title': 'Pemkot Magelang Akselerasi Revitalisasi Kawasan Alun-Alun dan Jalur Heritage Menoreh',
      'slug': 'pemkot-magelang-akselerasi-revitalisasi-kawasan-alun-alun',
      'category': 'Kota Magelang',
      'date': '2026-11-05',
      'published_at': '2026-11-05 07:15:00',
      'excerpt': 'Proyek penataan pedestrian ramah pejalan kaki dan penerangan tematik bersejarah mulai dikerjakan untuk memperkuat daya tarik wisata kota pusaka.',
      'body': 'Penataan kawasan pusaka kota Magelang terus dikebut. Pemerintah Kota Magelang menggelontorkan alokasi anggaran penataan kawasan pedestrian alun-alun agar lebih ramah bagi pejalan kaki, lansia, dan penyandang disabilitas.\n\nWali Kota Magelang menegaskan bahwa penataan ini tetap mempertahankan nilai historis Menara Air peninggalan kolonial Belanda sebagai ikon kebanggaan masyarakat Kedu.',
      'content': 'Penataan kawasan pusaka kota Magelang terus dikebut. Pemerintah Kota Magelang menggelontorkan alokasi anggaran penataan kawasan pedestrian alun-alun agar lebih ramah bagi pejalan kaki, lansia, dan penyandang disabilitas.\n\nWali Kota Magelang menegaskan bahwa penataan ini tetap mempertahankan nilai historis Menara Air peninggalan kolonial Belanda sebagai ikon kebanggaan masyarakat Kedu.',
      'cover_url': 'https://images.unsplash.com/photo-1497215728101-856f4ea42174?w=800',
      'author_name': 'Heni Agusningtyas',
      'author_role': 'Wartawan',
    },
    {
      'id': '9',
      'title': 'Universitas Tidar Magelang Resmikan Pusat Kajian Ketahanan Pangan dan Agroforestri Tropis',
      'slug': 'universitas-tidar-magelang-resmikan-pusat-kajian-ketahanan-pangan',
      'category': 'Pendidikan',
      'date': '2026-11-02',
      'published_at': '2026-11-02 09:30:00',
      'excerpt': 'Laboratorium riset terpadu dibangun untuk mendampingi petani lereng Merbabu dan Sumbing meningkatkan produktivitas komoditas hortikultura.',
      'body': 'Universitas Tidar (Untidar) Magelang resmi meluncurkan Pusat Unggulan Riset Agroforestri Berkelanjutan di Kampus Sidotopo. Fasilitas ini dilengkapi rumah kaca pintar berteknologi sensor kelembapan otomatis serta laboratorium kultur jaringan bibit unggul.\n\nRektor Untidar menyatakan keberadaan pusat riset ini akan menjadi jembatan hilirisasi inovasi kampus langsung kepada masyarakat agraris di Kabupaten Magelang dan Temanggung.',
      'content': 'Universitas Tidar (Untidar) Magelang resmi meluncurkan Pusat Unggulan Riset Agroforestri Berkelanjutan di Kampus Sidotopo. Fasilitas ini dilengkapi rumah kaca pintar berteknologi sensor kelembapan otomatis serta laboratorium kultur jaringan bibit unggul.\n\nRektor Untidar menyatakan keberadaan pusat riset ini akan menjadi jembatan hilirisasi inovasi kampus langsung kepada masyarakat agraris di Kabupaten Magelang dan Temanggung.',
      'cover_url': 'https://images.unsplash.com/photo-1523240795612-9a054b0db644?w=800',
      'author_name': 'Gatot Setia Budi',
      'author_role': 'Redaktur Pelaksana',
    },
    {
      'id': '10',
      'title': 'Kesiapan Koni Magelang Menuju Porprov 2026: Cabor Panahan dan Atletik Bidik Sapu Bersih Medali',
      'slug': 'kesiapan-koni-magelang-menuju-porprov-2026',
      'category': 'Olahraga',
      'date': '2026-11-01',
      'published_at': '2026-11-01 16:45:00',
      'excerpt': 'Pemusatan latihan intensif atlet muda Bumi Tidar digelar di Stadion Moch Soebroto dengan target masuk peringkat lima besar perolehan medali Jawa Tengah.',
      'body': 'Komite Olahraga Nasional Indonesia (KONI) Kota Magelang menggenjot pemusatan latihan daerah menghadapi ajang Porprov Jateng 2026. Dua cabang olahraga unggulan, panahan dan lari jarak menengah, ditargetkan menjadi lumbung medali emas.',
      'content': 'Komite Olahraga Nasional Indonesia (KONI) Kota Magelang menggenjot pemusatan latihan daerah menghadapi ajang Porprov Jateng 2026. Dua cabang olahraga unggulan, panahan dan lari jarak menengah, ditargetkan menjadi lumbung medali emas.',
      'cover_url': 'https://images.unsplash.com/photo-1461896836934-ffe607ba8211?w=800',
      'author_name': 'Adi Prabowo',
      'author_role': 'Wartawan',
    },
  ];

  static const List<String> defaultCategories = [
    'Semua',
    'Kota Magelang',
    'Kabupaten Magelang',
    'Magelang Raya',
    'Kedu',
    'Pendidikan',
    'Bisnis & Ekonomi',
    'Wisata & Budaya',
    'Olahraga',
    'Cek Fakta',
  ];

  /// Notifier reaktif: UI selalu tampil instan (0 ms) dan otomatis update saat data baru masuk
  static final ValueNotifier<List<Map<String, String>>> articlesNotifier =
      ValueNotifier<List<Map<String, String>>>(List<Map<String, String>>.from(_fallbackArticles));

  static final ValueNotifier<List<String>> categoriesNotifier =
      ValueNotifier<List<String>>(List<String>.from(defaultCategories));

  static Future<List<Map<String, String>>>? _inflightAllFetch;
  static DateTime? _lastSuccessFetch;

  static List<Map<String, String>> get fallbackArticles => _fallbackArticles;

  /// Menghapus tag HTML mentah menjadi paragraf bersih yang nyaman dibaca di HP
  static String stripHtmlToReadableText(String raw) {
    if (raw.isEmpty) return '';
    if (!raw.contains('<')) return raw.trim();
    var text = raw
        .replaceAll(RegExp(r'</(p|div|h[1-6]|li|blockquote)>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&bull;', '•')
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–');
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    return text;
  }

  static Map<String, String> normalizeArticleMap(Map<String, dynamic> a) {
    final publishedAt = (a['published_at'] ?? a['created_at'] ?? '').toString();
    final date = publishedAt.length >= 10
        ? publishedAt.substring(0, 10)
        : (a['date']?.toString() ?? '');
    final rawContent = (a['content'] ?? a['body'] ?? a['summary'] ?? a['excerpt'] ?? '').toString();
    final cleanContent = stripHtmlToReadableText(rawContent);
    final rawExcerpt = (a['summary'] ?? a['excerpt'] ?? '').toString();
    final cleanExcerpt = stripHtmlToReadableText(rawExcerpt);
    final rawCover = (a['cover_url'] ?? a['cover_image'] ?? '').toString();

    return <String, String>{
      'id': (a['id'] ?? '').toString(),
      'title': (a['title'] ?? 'Tanpa judul').toString(),
      'slug': (a['slug'] ?? '').toString(),
      'category': (a['category'] ?? a['category_name'] ?? 'Berita').toString(),
      'category_name': (a['category_name'] ?? a['category'] ?? 'Berita').toString(),
      'category_slug': (a['category_slug'] ?? '').toString(),
      'date': date,
      'published_at': publishedAt,
      'excerpt': cleanExcerpt,
      'body': cleanContent,
      'content': cleanContent,
      'raw_html': rawContent,
      'cover_url': ApiConfig.resolveImageUrl(rawCover),
      'author_name': (a['author_name'] ?? 'Redaksi Magelang Ekspres').toString(),
      'author_role': (a['author_role'] ?? 'Wartawan').toString(),
      'author_avatar': (a['author_avatar'] ?? '').toString(),
      'views': (a['views'] ?? a['views_count'] ?? '0').toString(),
      'pdf_url': ApiConfig.resolvePdfUrl(a['pdf_url']?.toString(), id: a['id']?.toString()),
    };
  }

  /// Muat cache lokal secara instan saat startup lalu refresh background
  static Future<void> warmCacheAndRefresh() async {
    try {
      final cached = await OfflineCacheManager().getCachedArticles();
      if (cached.isNotEmpty) {
        final normalized = cached.map(normalizeArticleMap).toList();
        if (normalized.isNotEmpty) {
          articlesNotifier.value = normalized;
        }
      }
    } catch (_) {}

    unawaited(fetchArticles(forceRefresh: true));
    unawaited(fetchCategories());
  }

  /// Mengambil daftar artikel (stale-while-revalidate + deduplikasi request)
  static Future<List<Map<String, String>>> fetchArticles({
    String? category,
    String? query,
    int page = 1,
    int perPage = 50,
    bool forceRefresh = false,
  }) async {
    final isFullListQuery = (category == null ||
            category.isEmpty ||
            category == 'Semua' ||
            category == 'Baru Diupload') &&
        (query == null || query.trim().isEmpty) &&
        page == 1;

    // Jika cache segar (< 15 detik) dan bukan forceRefresh, kembalikan seketika (0 ms)
    if (!forceRefresh &&
        isFullListQuery &&
        _lastSuccessFetch != null &&
        DateTime.now().difference(_lastSuccessFetch!).inSeconds < 15 &&
        articlesNotifier.value.isNotEmpty) {
      return articlesNotifier.value;
    }

    if (isFullListQuery && _inflightAllFetch != null) {
      return _inflightAllFetch!;
    }

    Future<List<Map<String, String>>> execute() async {
      final base = ApiConfig.baseUrl;
      final uriBuilder = StringBuffer('$base/articles?page=$page&per_page=$perPage&limit=$perPage');

      if (category != null &&
          category.isNotEmpty &&
          category != 'Semua' &&
          category != 'Baru Diupload') {
        uriBuilder.write('&category=${Uri.encodeComponent(category)}');
      }
      if (query != null && query.trim().isNotEmpty) {
        uriBuilder.write('&q=${Uri.encodeComponent(query.trim())}');
      }

      final targetUri = Uri.parse(uriBuilder.toString());

      try {
        final response = await http
            .get(targetUri, headers: ApiConfig.headers)
            .timeout(const Duration(milliseconds: 2200));

        if (response.statusCode == 200) {
          final result = jsonDecode(response.body);
          if (result is Map && result['success'] == true && result['data'] is List) {
            final items = result['data'] as List<dynamic>;
            if (items.isNotEmpty) {
              final normalized = items
                  .whereType<Map>()
                  .map((item) => normalizeArticleMap(Map<String, dynamic>.from(item)))
                  .toList();

              if (isFullListQuery) {
                articlesNotifier.value = normalized;
                _lastSuccessFetch = DateTime.now();
                unawaited(OfflineCacheManager().saveArticles(normalized));
              }
              return normalized;
            }
          }
        }
      } catch (e) {
        debugPrint('[ArticleService] Fetch warning ($targetUri): $e');
      }

      // Fallback instan dari cache memori/lokal
      var list = List<Map<String, String>>.from(articlesNotifier.value);
      if (category != null &&
          category.isNotEmpty &&
          category != 'Semua' &&
          category != 'Baru Diupload') {
        final catLower = category.toLowerCase();
        list = list.where((a) {
          final c = (a['category'] ?? '').toLowerCase();
          return c == catLower || c.contains(catLower);
        }).toList();
      }
      if (query != null && query.trim().isNotEmpty) {
        final qLower = query.toLowerCase();
        list = list
            .where((a) =>
                (a['title'] ?? '').toLowerCase().contains(qLower) ||
                (a['excerpt'] ?? '').toLowerCase().contains(qLower))
            .toList();
      }
      return list;
    }

    if (isFullListQuery) {
      _inflightAllFetch = execute().whenComplete(() {
        _inflightAllFetch = null;
      });
      return _inflightAllFetch!;
    }

    return execute();
  }

  /// Update notifier dari Realtime Supabase tanpa perlu HTTP ulang
  static void syncFromModels(List<Map<String, dynamic>> rawList) {
    if (rawList.isEmpty) return;
    final normalized = rawList.map(normalizeArticleMap).toList();
    articlesNotifier.value = normalized;
    _lastSuccessFetch = DateTime.now();
  }

  /// Mengambil detail satu artikel berdasarkan ID
  static Future<Map<String, String>?> fetchArticleById(String id) async {
    final base = ApiConfig.baseUrl;
    try {
      final response = await http
          .get(Uri.parse('$base/articles/$id'), headers: ApiConfig.headers)
          .timeout(const Duration(milliseconds: 2200));

      if (response.statusCode == 200) {
        final result = jsonDecode(response.body);
        if (result is Map && result['success'] == true && result['data'] is Map) {
          return normalizeArticleMap(Map<String, dynamic>.from(result['data'] as Map));
        }
      }
    } catch (e) {
      debugPrint('[ArticleService] Detail fetch error: $e');
    }

    return articlesNotifier.value.firstWhere(
      (a) => a['id'] == id,
      orElse: () => _fallbackArticles.first,
    );
  }

  /// Mengambil daftar kategori berita dinamis dari backend
  static Future<List<String>> fetchCategories() async {
    try {
      final base = ApiConfig.baseUrl;
      final response = await http
          .get(Uri.parse('$base/categories'), headers: ApiConfig.headers)
          .timeout(const Duration(milliseconds: 2000));

      if (response.statusCode == 200) {
        final result = jsonDecode(response.body);
        if (result is Map && result['success'] == true && result['data'] is List) {
          final cats = (result['data'] as List)
              .map((c) => (c['name'] ?? '').toString().trim())
              .where((name) => name.isNotEmpty)
              .toList();

          if (cats.isNotEmpty) {
            final merged = <String>['Semua', ...cats];
            categoriesNotifier.value = merged;
            return merged;
          }
        }
      }
    } catch (_) {}

    return categoriesNotifier.value;
  }
}
