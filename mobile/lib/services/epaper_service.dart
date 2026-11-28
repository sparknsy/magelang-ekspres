import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import '../core/network/offline_cache_manager.dart';

class EpaperService {
  static final List<Map<String, dynamic>> _fallbackPublications = [
    {
      'id': '5',
      'title': 'Magelang Ekspres - Edisi Terkini November 2026 (Akselerasi Ekonomi Digital)',
      'publication_date': '2026-11-17',
      'cover_url': 'https://images.unsplash.com/photo-1585829365295-ab7cd400c167?w=600',
      'category_name': 'Edisi Terkini (Bebas Akses)',
      'is_premium': false,
      'status': 'published',
      'total_pages': 16,
      'pages': 16,
      'headline': 'Transformasi Digital Magelang Jadi Inspirasi Kota Kreatif',
      'subline': 'Kolaborasi Ekosistem UMKM dan Smart City Akselerasi Pertumbuhan Daerah',
      'pdf_url': '../assets/sample_epaper.pdf',
      'articles': [
        {
          'id': 501,
          'title': 'Transformasi Digital Magelang Jadi Inspirasi Kota Kreatif',
          'page': 1,
          'category': 'Magelang Raya',
          'author_name': 'Gatot Setia Budi',
        },
        {
          'id': 502,
          'title': 'Pesona Destinasi Wisata Anyar Lembah Sumbing',
          'page': 3,
          'category': 'Wisata & Budaya',
          'author_name': 'Denisa Putri',
        },
      ],
    },
    {
      'id': '2',
      'title': 'Magelang Ekspres - Edisi Oktober 2026 (Edisi Khusus Sumpah Pemuda)',
      'publication_date': '2026-10-28',
      'cover_url': 'https://images.unsplash.com/photo-1504711434969-e33886168f5c?w=600',
      'category_name': 'Edisi Harian Pagi',
      'is_premium': true,
      'status': 'published',
      'total_pages': 16,
      'pages': 16,
      'headline': 'Generasi Muda Kedu Pelopor Gerakan Inovasi Digital Berkelanjutan',
      'subline': 'Pemuda Pelopor Bawa Kerajinan Batu Muntilan Rambah Pasar Ekspor',
      'pdf_url': '../assets/uploads/epaper/ed-nov-03.pdf',
    },
    {
      'id': '3',
      'title': 'Magelang Ekspres - Edisi September 2026 (Sorotan Ekonomi Daerah)',
      'publication_date': '2026-09-30',
      'cover_url': 'https://images.unsplash.com/photo-1546422904-90eab23c3d7e?w=600',
      'category_name': 'Edisi Harian Pagi',
      'is_premium': true,
      'status': 'published',
      'total_pages': 16,
      'pages': 16,
      'headline': 'Panen Raya Kopi Arabika Gunung Menoreh Catatkan Rekor Produktivitas',
      'subline': 'Kupat Tahu Legendaris Pojok Magelang Raih Rekor Kuliner Warisan',
      'pdf_url': '../assets/uploads/epaper/ed-nov-02.pdf',
    },
    {
      'id': '4',
      'title': 'Magelang Ekspres - Edisi Agustus 2026 (Semarak Kemerdekaan RI)',
      'publication_date': '2026-08-17',
      'cover_url': 'https://images.unsplash.com/photo-1495020689067-958852a7765e?w=600',
      'category_name': 'Edisi Khusus Kemerdekaan',
      'is_premium': true,
      'status': 'published',
      'total_pages': 16,
      'pages': 16,
      'headline': 'Kirab Merah Putih Raksasa Berkibar Gagah di Puncak Gunung Tidar',
      'subline': 'Pawai Budaya Magelang Memukau Ratusan Ribu Penonton di Jalan Pemuda',
      'pdf_url': '../assets/uploads/epaper/ed-nov-01.pdf',
    },
  ];

  /// Notifier reaktif agar seluruh halaman langsung menampilkan E-Paper dalam 0 ms
  static final ValueNotifier<List<Map<String, dynamic>>> publicationsNotifier =
      ValueNotifier<List<Map<String, dynamic>>>(
    _fallbackPublications.map((e) => Map<String, dynamic>.from(e)).toList(),
  );

  static Future<List<Map<String, dynamic>>>? _inflightFetch;
  static DateTime? _lastSuccessFetch;

  static List<Map<String, dynamic>> get fallbackPublications => _fallbackPublications;

  static Map<String, dynamic> _normalizePublication(Map<String, dynamic> item) {
    final map = Map<String, dynamic>.from(item);
    final pubId = (map['id'] ?? '').toString();
    final rawPdf = map['pdf_url']?.toString();
    final rawCover = (map['cover_url'] ?? map['cover_image'] ?? '').toString();

    map['id'] = pubId;
    map['cover_url'] = ApiConfig.resolveImageUrl(rawCover);
    map['pdf_url'] = ApiConfig.resolvePdfUrl(rawPdf, id: pubId);
    map['category_name'] ??=
        (map['is_premium'] == false ? 'Edisi Terkini (Bebas Akses)' : 'Edisi Harian Pagi');
    map['total_pages'] = map['total_pages'] ?? map['pages'] ?? 16;
    return map;
  }

  /// Muat cache lokal secara instan saat startup lalu segarkan di background
  static Future<void> warmCacheAndRefresh() async {
    try {
      final cached = await OfflineCacheManager().getCachedPublications();
      if (cached.isNotEmpty) {
        publicationsNotifier.value = cached.map(_normalizePublication).toList();
      }
    } catch (_) {}

    unawaited(fetchPublished(forceRefresh: true));
  }

  /// Update notifier dari Realtime Supabase
  static void syncFromModels(List<Map<String, dynamic>> rawList) {
    if (rawList.isEmpty) return;
    publicationsNotifier.value = rawList.map(_normalizePublication).toList();
    _lastSuccessFetch = DateTime.now();
  }

  /// Mengambil daftar e-paper dari API Backend (stale-while-revalidate + deduplikasi)
  static Future<List<Map<String, dynamic>>> fetchPublished({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _lastSuccessFetch != null &&
        DateTime.now().difference(_lastSuccessFetch!).inSeconds < 15 &&
        publicationsNotifier.value.isNotEmpty) {
      return publicationsNotifier.value;
    }

    if (_inflightFetch != null) {
      return _inflightFetch!;
    }

    _inflightFetch = _executeFetch().whenComplete(() {
      _inflightFetch = null;
    });
    return _inflightFetch!;
  }

  static Future<List<Map<String, dynamic>>> _executeFetch() async {
    final base = ApiConfig.baseUrl;
    try {
      final res = await http
          .get(Uri.parse('$base/publications'), headers: ApiConfig.headers)
          .timeout(const Duration(milliseconds: 2200));

      if (res.statusCode == 200) {
        final json = jsonDecode(res.body);
        if (json is Map && json['success'] == true && json['data'] is List) {
          final list = (json['data'] as List)
              .whereType<Map>()
              .map((item) => _normalizePublication(Map<String, dynamic>.from(item)))
              .toList();

          if (list.isNotEmpty) {
            publicationsNotifier.value = list;
            _lastSuccessFetch = DateTime.now();
            unawaited(OfflineCacheManager().savePublications(list));
            return list;
          }
        }
      }
    } catch (e) {
      debugPrint('[EpaperService] fetchPublished warning: $e');
    }

    return publicationsNotifier.value;
  }
}
