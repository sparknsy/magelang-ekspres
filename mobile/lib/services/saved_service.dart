import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config/api_config.dart';

class SavedService {
  static const String _prefSavedKey = 'me_saved_article_ids';
  static final ValueNotifier<Set<String>> savedIdsNotifier = ValueNotifier<Set<String>>({});

  /// Inisialisasi dan memuat ID bookmark dari SharedPreferences & server jika login
  static Future<void> initialize({String? userEmail}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localList = prefs.getStringList(_prefSavedKey) ?? [];
      final currentSet = Set<String>.from(localList);

      if (userEmail != null && userEmail.isNotEmpty) {
        try {
          final uri = Uri.parse('${ApiConfig.baseUrl}/saved-articles?email=${Uri.encodeComponent(userEmail)}');
          final response = await http.get(uri, headers: ApiConfig.headers).timeout(const Duration(milliseconds: 2500));
          if (response.statusCode == 200) {
            final json = jsonDecode(response.body);
            if (json is Map && json['saved_ids'] is List) {
              final serverIds = (json['saved_ids'] as List).map((e) => e.toString()).toList();
              currentSet.addAll(serverIds);
              await prefs.setStringList(_prefSavedKey, currentSet.toList());
            }
          }
        } catch (_) {}
      }

      savedIdsNotifier.value = currentSet;
    } catch (e) {
      debugPrint('[SavedService] Gagal memuat bookmark: $e');
    }
  }

  /// Toggle simpan / hapus bookmark (tersimpan di lokal dan disinkronkan ke server)
  static Future<bool> toggleSaved(String articleId, {String? userEmail}) async {
    if (articleId.isEmpty) return false;

    final current = Set<String>.from(savedIdsNotifier.value);
    final isAdding = !current.contains(articleId);

    if (isAdding) {
      current.add(articleId);
    } else {
      current.remove(articleId);
    }
    savedIdsNotifier.value = current;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefSavedKey, current.toList());
    } catch (_) {}

    // Sinkronkan ke server jika email pengguna tersedia
    if (userEmail != null && userEmail.isNotEmpty) {
      try {
        final uri = Uri.parse('${ApiConfig.baseUrl}/saved-articles/toggle');
        await http.post(
          uri,
          headers: ApiConfig.headers,
          body: jsonEncode({
            'email': userEmail,
            'article_id': articleId,
          }),
        ).timeout(const Duration(milliseconds: 2000));
      } catch (e) {
        debugPrint('[SavedService] Gagal sync ke server: $e');
      }
    }

    return isAdding;
  }

  /// Cek apakah ID tersimpan
  static bool isSaved(String articleId) {
    return savedIdsNotifier.value.contains(articleId);
  }

  /// Hapus semua bookmark
  static Future<void> clearAll() async {
    savedIdsNotifier.value = {};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefSavedKey);
    } catch (_) {}
  }
}
