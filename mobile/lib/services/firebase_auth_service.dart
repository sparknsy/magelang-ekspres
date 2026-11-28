import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sp;
import '../core/network/offline_cache_manager.dart';
import '../models/user_model.dart';

class FirebaseAuthService {
  static final FirebaseAuthService _instance = FirebaseAuthService._internal();
  factory FirebaseAuthService() => _instance;
  FirebaseAuthService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );

  final OfflineCacheManager _cacheManager = OfflineCacheManager();
  final ValueNotifier<UserModel?> currentUserNotifier = ValueNotifier<UserModel?>(null);

  UserModel? get currentUser => currentUserNotifier.value;
  bool get isAuthenticated => currentUserNotifier.value != null;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Inisialisasi Auth State listener
  Future<void> initialize() async {
    // 1. Muat dari cache lokal terlebih dahulu untuk kecepatan maksimal
    final cached = await _cacheManager.getCachedUserSession();
    if (cached != null) {
      currentUserNotifier.value = UserModel.fromJson(cached);
    }

    // 2. Dengarkan perubahan Firebase Auth
    _auth.authStateChanges().listen((User? user) async {
      if (user != null) {
        final profile = await syncUserWithSupabase(user);
        currentUserNotifier.value = profile;
      } else {
        // Jika Firebase sign out, cek jika cache lokal ada, atau null
        if (_auth.currentUser == null) {
          currentUserNotifier.value = null;
          await _cacheManager.clearUserSession();
        }
      }
    });
  }

  /// 1-Click Google Sign-In Resmi
  Future<UserModel> signInWithGoogle() async {
    try {
      debugPrint('[FirebaseAuthService] Memulai 1-Click Google Sign-In...');
      UserCredential userCredential;

      if (kIsWeb) {
        // Platform Web: Menggunakan GoogleAuthProvider Popup resmi
        final GoogleAuthProvider googleProvider = GoogleAuthProvider();
        googleProvider.addScope('email');
        googleProvider.addScope('profile');
        googleProvider.setCustomParameters({'prompt': 'select_account'});
        userCredential = await _auth.signInWithPopup(googleProvider);
      } else {
        // Platform Android, iOS, Windows, macOS
        final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
        if (googleUser == null) {
          throw '__google_cancelled__';
        }

        final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
        final AuthCredential credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        userCredential = await _auth.signInWithCredential(credential);
      }

      final User? firebaseUser = userCredential.user;
      if (firebaseUser == null) {
        throw 'Gagal mendapatkan data akun Google.';
      }

      // Bangun UserModel INSTAN (0 ms) agar login Google superkilat tanpa loading lama,
      // lalu sinkronkan Supabase & cache secara paralel di background
      final email = firebaseUser.email ?? '';
      final name = firebaseUser.displayName ??
          (email.isNotEmpty ? email.split('@').first : 'Pembaca ME');
      final fastModel = UserModel(
        id: firebaseUser.uid,
        email: email,
        fullName: name,
        photoUrl: firebaseUser.photoURL ?? '',
        role: 'reader',
        isSubscribed: false,
        isVip: false,
        subscriptionStatus: 'none',
      );
      currentUserNotifier.value = fastModel;
      unawaited(_cacheManager.saveUserSession(fastModel.toJson()));
      unawaited(
        syncUserWithSupabase(firebaseUser)
            .timeout(const Duration(seconds: 3))
            .then((synced) => currentUserNotifier.value = synced)
            .catchError((_) => fastModel),
      );
      return fastModel;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' || e.code == 'cancelled-popup-request') {
        throw '__google_cancelled__';
      }
      debugPrint('[FirebaseAuthService] Firebase Auth Error: ${e.code} - ${e.message}');
      throw _mapFirebaseError(e);
    } catch (e) {
      if (e.toString().contains('__google_cancelled__')) rethrow;
      debugPrint('[FirebaseAuthService] General Login Error: $e');
      rethrow;
    }
  }

  /// Login dengan Email & Password
  Future<UserModel> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        throw 'Gagal melakukan otentikasi pengguna.';
      }

      final userModel = await syncUserWithSupabase(user);
      currentUserNotifier.value = userModel;
      return userModel;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseError(e);
    }
  }

  /// Pendaftaran Akun Baru (Email & Password)
  Future<UserModel> registerWithEmailPassword({
    required String email,
    required String password,
    required String fullName,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;
      if (user == null) {
        throw 'Gagal mendaftarkan akun baru.';
      }

      // Perbarui display name di Firebase
      await user.updateDisplayName(fullName);

      final userModel = await syncUserWithSupabase(user, overrideName: fullName);
      currentUserNotifier.value = userModel;
      return userModel;
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseError(e);
    }
  }

  /// Lupa Kata Sandi (Kirim Tautan Verifikasi Resmi ke Gmail Pengguna)
  Future<void> sendPasswordReset(String email) async {
    try {
      final trimmed = email.trim();
      if (trimmed.isEmpty || !trimmed.contains('@')) {
        throw 'Masukkan alamat email yang valid.';
      }

      await _auth.sendPasswordResetEmail(email: trimmed);
      debugPrint('[FirebaseAuthService] Email pemulihan kata sandi telah dikirim ke: $trimmed');
    } on FirebaseAuthException catch (e) {
      throw _mapFirebaseError(e);
    }
  }

  /// Sinkronisasi UID & Profil ke Database Supabase (Tabel Users)
  Future<UserModel> syncUserWithSupabase(User user, {String? overrideName}) async {
    final uid = user.uid;
    final email = user.email ?? '';
    final name = overrideName ?? user.displayName ?? (email.isNotEmpty ? email.split('@').first : 'Pembaca ME');
    final photo = user.photoURL ?? '';

    // Cek peran khusus (admin default untuk kredensial admin)
    String role = 'reader';
    if (email.contains('admin') || email.contains('redaksi') || email == 'admin@magelangekspres.com') {
      role = 'super_admin';
    }

    final payload = {
      'id': uid,
      'email': email,
      'full_name': name,
      'photo_url': photo,
      'role': role,
      'auth_provider': user.providerData.isNotEmpty ? user.providerData.first.providerId : 'google',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    UserModel userModel;

    try {
      // 1. Ambil atau Buat di Supabase
      final spClient = sp.Supabase.instance.client;
      final existing = await spClient
          .from('users')
          .select()
          .eq('id', uid)
          .maybeSingle();

      if (existing != null) {
        // Update updated_at dan pertahankan data status langganan/vip yang ada
        final updated = await spClient
            .from('users')
            .update({
              'full_name': name,
              'photo_url': photo,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', uid)
            .select()
            .single();

        userModel = UserModel.fromJson(updated);
      } else {
        // Insert record baru
        final inserted = await spClient
            .from('users')
            .insert({
              ...payload,
              'created_at': DateTime.now().toUtc().toIso8601String(),
              'is_subscribed': role == 'super_admin',
              'is_vip': role == 'super_admin',
              'subscription_status': role == 'super_admin' ? 'active' : 'none',
            })
            .select()
            .single();

        userModel = UserModel.fromJson(inserted);
      }
    } catch (e) {
      debugPrint('[FirebaseAuthService] Peringatan sinkronisasi Supabase (Fallback offline): $e');
      // Jika koneksi Supabase terhambat atau offline, fallback ke UserModel dari Firebase
      userModel = UserModel(
        id: uid,
        email: email,
        fullName: name,
        photoUrl: photo,
        role: role,
        isSubscribed: role == 'super_admin',
        isVip: role == 'super_admin',
        subscriptionStatus: role == 'super_admin' ? 'active' : 'none',
      );
    }

    // Simpan ke cache lokal
    await _cacheManager.saveUserSession(userModel.toJson());
    return userModel;
  }

  /// Keluar / Logout
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await _auth.signOut();
    currentUserNotifier.value = null;
    await _cacheManager.clearUserSession();
    debugPrint('[FirebaseAuthService] Sesi pengguna berhasil diakhiri.');
  }

  /// Terjemahan error Firebase yang ramah pengguna
  String _mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
        return 'Alamat email belum terdaftar di sistem Magelang Ekspres.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Kata sandi atau kredensial yang Anda masukkan salah.';
      case 'email-already-in-use':
        return 'Email ini sudah terdaftar. Silakan login langsung menggunakan akun Anda.';
      case 'invalid-email':
        return 'Format alamat email tidak valid.';
      case 'weak-password':
        return 'Kata sandi terlalu pendek. Gunakan minimal 6 karakter.';
      case 'popup-closed-by-user':
        return 'Jendela popup Google ditutup sebelum proses login selesai.';
      case 'network-request-failed':
        return 'Koneksi internet bermasalah. Periksa jaringan Anda dan coba lagi.';
      default:
        return e.message ?? 'Terjadi kesalahan autentikasi (${e.code}).';
    }
  }
}
