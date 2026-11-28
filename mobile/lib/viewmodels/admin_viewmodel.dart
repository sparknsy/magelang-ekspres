import 'package:flutter/foundation.dart';
import '../models/article_model.dart';
import '../models/payment_model.dart';
import '../models/publication_model.dart';
import '../services/supabase_realtime_service.dart';

class AdminViewModel extends ChangeNotifier {
  final SupabaseRealtimeService _realtimeService = SupabaseRealtimeService();

  List<ArticleModel> get articles => _realtimeService.articlesNotifier.value;
  List<PublicationModel> get publications => _realtimeService.publicationsNotifier.value;
  List<PaymentModel> get payments => _realtimeService.paymentsNotifier.value;

  bool _isProcessing = false;
  bool get isProcessing => _isProcessing;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  AdminViewModel() {
    _realtimeService.articlesNotifier.addListener(_onDataChanged);
    _realtimeService.publicationsNotifier.addListener(_onDataChanged);
    _realtimeService.paymentsNotifier.addListener(_onDataChanged);
  }

  void _onDataChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _realtimeService.articlesNotifier.removeListener(_onDataChanged);
    _realtimeService.publicationsNotifier.removeListener(_onDataChanged);
    _realtimeService.paymentsNotifier.removeListener(_onDataChanged);
    super.dispose();
  }

  int get totalArticlesCount => articles.length;
  int get totalPublicationsCount => publications.length;
  int get pendingPaymentsCount => payments.where((p) => p.isPending).length;

  Future<bool> publishArticle({
    required String title,
    required String category,
    required String content,
    String excerpt = '',
    String coverUrl = '',
    String author = 'Redaksi Magelang Ekspres',
    bool isPremium = false,
  }) async {
    _isProcessing = true;
    _statusMessage = null;
    notifyListeners();

    try {
      final slug = title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');

      final article = ArticleModel(
        id: '',
        title: title,
        slug: '$slug-${DateTime.now().millisecondsSinceEpoch}',
        excerpt: excerpt.isNotEmpty ? excerpt : (content.length > 120 ? '${content.substring(0, 120)}...' : content),
        content: content,
        coverUrl: coverUrl,
        categoryName: category,
        categorySlug: category.toLowerCase().replaceAll(' ', '-'),
        authorName: author,
        isPremium: isPremium,
        status: 'published',
        publishedAt: DateTime.now(),
        createdAt: DateTime.now(),
      );

      await _realtimeService.createArticle(article);
      _statusMessage = 'Artikel berhasil diterbitkan secara realtime!';
      _isProcessing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Gagal menerbitkan artikel: $e';
      _isProcessing = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteArticle(String id) async {
    _isProcessing = true;
    notifyListeners();
    try {
      await _realtimeService.deleteArticle(id);
      _statusMessage = 'Artikel berhasil dihapus.';
      _isProcessing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Gagal menghapus artikel: $e';
      _isProcessing = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> publishPublication({
    required String title,
    required String dateLabel,
    String coverUrl = '',
    String pdfUrl = '',
    bool isPremium = true,
    int totalPages = 8,
  }) async {
    _isProcessing = true;
    _statusMessage = null;
    notifyListeners();

    try {
      final pub = PublicationModel(
        id: '',
        title: title,
        publicationDate: dateLabel,
        coverUrl: coverUrl,
        pdfUrl: pdfUrl,
        isPremium: isPremium,
        totalPages: totalPages,
        createdAt: DateTime.now(),
      );

      await _realtimeService.createPublication(pub);
      _statusMessage = 'Edisi E-Paper berhasil diunggah!';
      _isProcessing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Gagal mengunggah E-Paper: $e';
      _isProcessing = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deletePublication(String id) async {
    _isProcessing = true;
    notifyListeners();
    try {
      await _realtimeService.deletePublication(id);
      _statusMessage = 'Edisi E-Paper berhasil dihapus.';
      _isProcessing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Gagal menghapus E-Paper: $e';
      _isProcessing = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> confirmUserPayment(PaymentModel payment) async {
    _isProcessing = true;
    notifyListeners();
    try {
      await _realtimeService.confirmPayment(payment.id, payment.userId);
      _statusMessage = 'Pembayaran ${payment.invoiceNo} telah disetujui! Pengguna kini berstatus Premium.';
      _isProcessing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Gagal mengonfirmasi pembayaran: $e';
      _isProcessing = false;
      notifyListeners();
      return false;
    }
  }
}
