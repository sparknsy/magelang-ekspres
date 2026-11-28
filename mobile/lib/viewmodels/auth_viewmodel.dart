import 'package:flutter/foundation.dart';
import '../models/user_model.dart';
import '../services/firebase_auth_service.dart';

class AuthViewModel extends ChangeNotifier {
  final FirebaseAuthService _authService = FirebaseAuthService();

  UserModel? get currentUser => _authService.currentUser;
  bool get isAuthenticated => _authService.isAuthenticated;
  bool get isAdmin => currentUser?.isAdmin ?? false;
  bool get hasVipAccess => currentUser?.hasVipAccess ?? false;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _successMessage;
  String? get successMessage => _successMessage;

  AuthViewModel() {
    _authService.currentUserNotifier.addListener(_onUserChanged);
  }

  void _onUserChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _authService.currentUserNotifier.removeListener(_onUserChanged);
    super.dispose();
  }

  void clearMessages() {
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  /// 1-Click Google Sign-In
  Future<bool> signInWithGoogle() async {
    _setLoading(true);
    clearMessages();

    try {
      await _authService.signInWithGoogle();
      _successMessage = 'Berhasil masuk dengan akun Google!';
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  /// Login Email & Password
  Future<bool> signInWithEmailPassword(String email, String password) async {
    _setLoading(true);
    clearMessages();

    try {
      await _authService.signInWithEmailPassword(
        email: email,
        password: password,
      );
      _successMessage = 'Selamat datang kembali!';
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  /// Register Email & Password
  Future<bool> register(String email, String password, String fullName) async {
    _setLoading(true);
    clearMessages();

    try {
      await _authService.registerWithEmailPassword(
        email: email,
        password: password,
        fullName: fullName,
      );
      _successMessage = 'Pendaftaran berhasil! Akun Anda aktif.';
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  /// Lupa Kata Sandi via Gmail
  Future<bool> sendPasswordReset(String email) async {
    _setLoading(true);
    clearMessages();

    try {
      await _authService.sendPasswordReset(email);
      _successMessage = 'Tautan pemulihan kata sandi telah dikirim ke email Anda. Silakan periksa kotak masuk Gmail.';
      _setLoading(false);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  /// Logout
  Future<void> signOut() async {
    _setLoading(true);
    try {
      await _authService.signOut();
    } finally {
      _setLoading(false);
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
