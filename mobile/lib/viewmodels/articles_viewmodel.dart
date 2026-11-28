import 'package:flutter/foundation.dart';
import '../models/article_model.dart';
import '../services/supabase_realtime_service.dart';
import '../core/network/connection_state_manager.dart';

class ArticlesViewModel extends ChangeNotifier {
  final SupabaseRealtimeService _realtimeService = SupabaseRealtimeService();
  final ConnectionStateManager _network = ConnectionStateManager();

  List<ArticleModel> _allArticles = [];
  String _selectedCategory = 'Semua';
  String _searchQuery = '';
  bool _isLoading = false;
  double _fontSizeScale = 1.0;
  bool _isTextReadingMode = false;

  final List<String> categories = [
    'Semua',
    'Kota Magelang',
    'Kabupaten Magelang',
    'Kedu Raya',
    'Pendidikan',
    'Bisnis & Ekonomi',
    'Wisata & Budaya',
    'Olahraga',
  ];

  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;
  bool get isLoading => _isLoading;
  bool get isOnline => _network.isOnline;
  double get fontSizeScale => _fontSizeScale;
  bool get isTextReadingMode => _isTextReadingMode;

  List<ArticleModel> get filteredArticles {
    final sel = _selectedCategory.toLowerCase().trim();
    return _allArticles.where((article) {
      final cat = article.categoryName.toLowerCase().trim();
      final slug = article.categorySlug.toLowerCase().replaceAll('-', ' ').trim();
      final matchesCategory = _selectedCategory == 'Semua' ||
          cat == sel ||
          (cat.isNotEmpty && (cat.contains(sel) || sel.contains(cat))) ||
          slug == sel ||
          (slug.isNotEmpty && (slug.contains(sel) || sel.contains(slug)));

      final matchesSearch = _searchQuery.isEmpty ||
          article.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          article.excerpt.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          article.content.toLowerCase().contains(_searchQuery.toLowerCase());

      return matchesCategory && matchesSearch;
    }).toList();
  }

  ArticlesViewModel() {
    _realtimeService.articlesNotifier.addListener(_onArticlesChanged);
    _network.isOnlineNotifier.addListener(_onNetworkChanged);
    _allArticles = _realtimeService.articlesNotifier.value;
  }

  void _onArticlesChanged() {
    _allArticles = _realtimeService.articlesNotifier.value;
    notifyListeners();
  }

  void _onNetworkChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _realtimeService.articlesNotifier.removeListener(_onArticlesChanged);
    _network.isOnlineNotifier.removeListener(_onNetworkChanged);
    super.dispose();
  }

  void setCategory(String category) {
    _selectedCategory = category;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void toggleTextReadingMode() {
    _isTextReadingMode = !_isTextReadingMode;
    notifyListeners();
  }

  void increaseFontSize() {
    if (_fontSizeScale < 1.4) {
      _fontSizeScale += 0.1;
      notifyListeners();
    }
  }

  void decreaseFontSize() {
    if (_fontSizeScale > 0.8) {
      _fontSizeScale -= 0.1;
      notifyListeners();
    }
  }

  void resetFontSize() {
    _fontSizeScale = 1.0;
    notifyListeners();
  }

  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _realtimeService.fetchArticles();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
