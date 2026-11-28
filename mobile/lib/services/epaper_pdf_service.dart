import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';

class EpaperPdfService {
  static Future<String> getPdfUrl(String publicationId) async {
    final base = ApiConfig.baseUrl;
    try {
      final uri = Uri.parse('$base/publications/$publicationId/pdf');
      final response = await http
          .get(uri, headers: ApiConfig.headers)
          .timeout(const Duration(milliseconds: 2500));

      if (response.statusCode == 200) {
        final Map<String, dynamic> result =
            jsonDecode(response.body) as Map<String, dynamic>;
        final data = result['data'] as Map<String, dynamic>?;
        final rawUrl = (data?['signed_url'] ?? data?['pdf_url'] ?? result['url'] ?? '')
            .toString();
        if (rawUrl.isNotEmpty) {
          return ApiConfig.resolvePdfUrl(rawUrl, id: publicationId);
        }
      }
    } catch (_) {}

    return ApiConfig.resolvePdfUrl(null, id: publicationId);
  }
}
