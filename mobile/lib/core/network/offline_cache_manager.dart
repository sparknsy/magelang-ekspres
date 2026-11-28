import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/article_service.dart';
import '../../services/epaper_service.dart';

class OfflineCacheManager {
  static final OfflineCacheManager _instance = OfflineCacheManager._internal();
  factory OfflineCacheManager() => _instance;
  OfflineCacheManager._internal();

  static const String _kArticlesCache = 'me_cache_articles';
  static const String _kPublicationsCache = 'me_cache_publications';
  static const String _kCategoriesCache = 'me_cache_categories';
  static const String _kUserSession = 'me_cache_user_session';
  static const String _kOfflineQueue = 'me_offline_action_queue';

  // Hot in-memory cache (0 ms read)
  List<Map<String, dynamic>>? _memArticles;
  List<Map<String, dynamic>>? _memPublications;

  Future<void> saveArticles(List<Map<String, dynamic>> articles) async {
    if (articles.isEmpty) return;
    _memArticles = List<Map<String, dynamic>>.from(articles);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kArticlesCache, jsonEncode(articles));
    } catch (e) {
      debugPrint('[OfflineCacheManager] Failed to cache articles: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getCachedArticles() async {
    if (_memArticles != null && _memArticles!.isNotEmpty) {
      return List<Map<String, dynamic>>.from(_memArticles!);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kArticlesCache);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
        final valid = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((e) => e['title'] != null && e['title'].toString().trim().isNotEmpty)
            .toList();
        if (valid.isNotEmpty) {
          _memArticles = valid;
          return List<Map<String, dynamic>>.from(valid);
        }
      }
    } catch (e) {
      debugPrint('[OfflineCacheManager] Error reading cached articles: $e');
    }
    return ArticleService.fallbackArticles.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> savePublications(List<Map<String, dynamic>> publications) async {
    if (publications.isEmpty) return;
    _memPublications = List<Map<String, dynamic>>.from(publications);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPublicationsCache, jsonEncode(publications));
    } catch (e) {
      debugPrint('[OfflineCacheManager] Failed to cache publications: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getCachedPublications() async {
    if (_memPublications != null && _memPublications!.isNotEmpty) {
      return List<Map<String, dynamic>>.from(_memPublications!);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kPublicationsCache);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
        final valid = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((e) => e['title'] != null && e['title'].toString().trim().isNotEmpty)
            .toList();
        if (valid.isNotEmpty) {
          _memPublications = valid;
          return List<Map<String, dynamic>>.from(valid);
        }
      }
    } catch (e) {
      debugPrint('[OfflineCacheManager] Error reading cached publications: $e');
    }
    return EpaperService.fallbackPublications.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> saveCategories(List<Map<String, dynamic>> categories) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCategoriesCache, jsonEncode(categories));
    } catch (e) {
      debugPrint('[OfflineCacheManager] Failed to cache categories: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getCachedCategories() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCategoriesCache);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      debugPrint('[OfflineCacheManager] Error reading cached categories: $e');
    }
    return [];
  }

  Future<void> saveUserSession(Map<String, dynamic> userMap) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kUserSession, jsonEncode(userMap));
    } catch (e) {
      debugPrint('[OfflineCacheManager] Failed to cache user session: $e');
    }
  }

  Future<Map<String, dynamic>?> getCachedUserSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kUserSession);
      if (raw != null && raw.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(raw) as Map);
      }
    } catch (e) {
      debugPrint('[OfflineCacheManager] Error reading cached user session: $e');
    }
    return null;
  }

  Future<void> clearUserSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kUserSession);
    } catch (_) {}
  }

  Future<void> enqueueOfflineAction(String type, Map<String, dynamic> payload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_kOfflineQueue) ?? [];
      list.add(jsonEncode({
        'type': type,
        'payload': payload,
        'queued_at': DateTime.now().toIso8601String(),
      }));
      await prefs.setStringList(_kOfflineQueue, list);
      debugPrint('[OfflineCacheManager] Enqueued offline action: $type');
    } catch (e) {
      debugPrint('[OfflineCacheManager] Error enqueueing action: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getAndClearOfflineQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_kOfflineQueue) ?? [];
      if (list.isEmpty) return [];
      await prefs.remove(_kOfflineQueue);
      return list
          .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
          .toList();
    } catch (e) {
      debugPrint('[OfflineCacheManager] Error reading offline queue: $e');
      return [];
    }
  }
}
