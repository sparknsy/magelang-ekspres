import 'package:flutter/foundation.dart';
import '../models/publication_model.dart';
import '../models/user_model.dart';
import '../services/supabase_realtime_service.dart';

class EpaperViewModel extends ChangeNotifier {
  final SupabaseRealtimeService _realtimeService = SupabaseRealtimeService();

  List<PublicationModel> _publications = [];
  PublicationModel? _selectedPublication;
  int _currentPage = 1;
  double _zoomLevel = 0.8; // 80% default as in user's screenshot
  bool _isTextMode = false;
  bool _isLoading = false;

  List<PublicationModel> get publications => _publications;
  PublicationModel? get selectedPublication => _selectedPublication;
  int get currentPage => _currentPage;
  double get zoomLevel => _zoomLevel;
  bool get isTextMode => _isTextMode;
  bool get isLoading => _isLoading;

  EpaperViewModel() {
    _realtimeService.publicationsNotifier.addListener(_onPubsChanged);
    _publications = _realtimeService.publicationsNotifier.value;
    if (_publications.isNotEmpty) {
      _selectedPublication = _publications.first;
    }
  }

  void _onPubsChanged() {
    _publications = _realtimeService.publicationsNotifier.value;
    if (_selectedPublication == null && _publications.isNotEmpty) {
      _selectedPublication = _publications.first;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _realtimeService.publicationsNotifier.removeListener(_onPubsChanged);
    super.dispose();
  }

  void selectPublication(PublicationModel pub) {
    _selectedPublication = pub;
    _currentPage = 1;
    notifyListeners();
  }

  void setPage(int page) {
    if (_selectedPublication != null && page >= 1 && page <= _selectedPublication!.totalPages) {
      _currentPage = page;
      notifyListeners();
    }
  }

  void zoomIn() {
    if (_zoomLevel < 2.0) {
      _zoomLevel = (_zoomLevel + 0.1).clamp(0.5, 2.0);
      notifyListeners();
    }
  }

  void zoomOut() {
    if (_zoomLevel > 0.5) {
      _zoomLevel = (_zoomLevel - 0.1).clamp(0.5, 2.0);
      notifyListeners();
    }
  }

  void toggleTextMode() {
    _isTextMode = !_isTextMode;
    notifyListeners();
  }

  bool canUserReadIssue(UserModel? user, PublicationModel issue) {
    // Jika edisi tidak premium (Free / Bebas Akses), siapapun yang terdaftar/login dapat membaca!
    if (!issue.isPremium) return true;

    // Jika edisi premium, pengguna harus VIP/berlangganan/admin
    if (user == null) return false;
    return user.hasVipAccess;
  }

  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _realtimeService.fetchPublications();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
