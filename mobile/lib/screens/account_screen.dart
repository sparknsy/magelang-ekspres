import 'dart:async';
import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/api_config.dart';
import '../services/article_service.dart';
import '../services/auth_session_service.dart';
import '../services/epaper_service.dart';
import '../services/firebase_auth_service.dart';
import '../services/profile_service.dart';
import '../services/subscription_service.dart';
import 'register_screen.dart';
import 'premium_screen.dart';
import 'login_screen.dart';
import '../widgets/app_brand_header.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  SupabaseClient? get _supabase {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  User? _user;
  Map<String, dynamic>? _localSession;
  Map<String, dynamic>? _profile;
  bool _isLoading = false;
  bool _isUpdatingAvatar = false;
  String? _avatarError;
  StreamSubscription<AuthState>? _authSubscription;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _localSession = AuthSessionService.currentUser;
    _user = _supabase?.auth.currentUser;
    AuthSessionService.currentUserNotifier.addListener(_onSessionChanged);
    AuthSessionService.avatarBytesNotifier.addListener(_onVipChanged);
    SubscriptionService.isVipNotifier.addListener(_onVipChanged);
    ApiConfig.baseUrlNotifier.addListener(_onVipChanged);
    unawaited(AuthSessionService.loadLocalAvatar());
    _loadProfile();

    final sp = _supabase;
    if (sp != null) {
      _authSubscription = sp.auth.onAuthStateChange.listen((data) {
        if (!mounted) return;
        setState(() {
          _user = data.session?.user ?? sp.auth.currentUser;
        });
        _loadProfile();
      });
    }
  }

  void _onSessionChanged() {
    if (!mounted) return;
    setState(() {
      _localSession = AuthSessionService.currentUser;
    });
  }

  void _onVipChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AuthSessionService.currentUserNotifier.removeListener(_onSessionChanged);
    AuthSessionService.avatarBytesNotifier.removeListener(_onVipChanged);
    SubscriptionService.isVipNotifier.removeListener(_onVipChanged);
    ApiConfig.baseUrlNotifier.removeListener(_onVipChanged);
    _authSubscription?.cancel();
    super.dispose();
  }

  String get _remotePhotoUrl {
    final p1 = _localSession?['photo_url']?.toString().trim() ?? '';
    if (p1.isNotEmpty) return ApiConfig.resolveImageUrl(p1);
    final p2 = _profile?['photo_url']?.toString().trim() ?? '';
    if (p2.isNotEmpty) return ApiConfig.resolveImageUrl(p2);
    final p3 = _user?.userMetadata?['avatar_url']?.toString().trim() ?? '';
    if (p3.isNotEmpty) return ApiConfig.resolveImageUrl(p3);
    return '';
  }

  bool get _hasCustomAvatar =>
      AuthSessionService.avatarBytes != null || _remotePhotoUrl.isNotEmpty;

  Future<void> _pickProfilePhoto() async {
    if (_isUpdatingAvatar) return;
    setState(() {
      _isUpdatingAvatar = true;
      _avatarError = null;
    });
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final err = await AuthSessionService.saveProfileAvatar(bytes);
      if (!mounted) return;
      if (err != null) {
        setState(() => _avatarError = err);
      } else {
        setState(() {
          _avatarError = null;
          _localSession = AuthSessionService.currentUser;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _avatarError = 'Tidak dapat membaca foto dari perangkat.');
    } finally {
      if (mounted) {
        setState(() => _isUpdatingAvatar = false);
      }
    }
  }

  Future<void> _confirmDeleteProfilePhoto() async {
    if (!_hasCustomAvatar || _isUpdatingAvatar) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus Foto Profil?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: const Text(
          'Foto profil akan dihapus dari perangkat dan akun Anda, lalu kembali ke ikon standar.',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Foto'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isUpdatingAvatar = true;
      _avatarError = null;
    });
    try {
      await AuthSessionService.deleteProfileAvatar();
      if (!mounted) return;
      setState(() {
        _localSession = AuthSessionService.currentUser;
        if (_profile != null) {
          _profile = Map<String, dynamic>.from(_profile!)..['photo_url'] = '';
        }
      });
    } finally {
      if (mounted) setState(() => _isUpdatingAvatar = false);
    }
  }

  void _showAvatarOptionsSheet(bool isDark) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Foto Profil Akun',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pilih gambar JPG, PNG, atau WebP dari perangkat Anda (maks. 1.5 MB)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                tileColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF0F9FF),
                leading: const Icon(Icons.photo_library_rounded, color: Color(0xFF0284C7)),
                title: Text(
                  _hasCustomAvatar ? 'Ganti Foto dari Perangkat' : 'Tambah Foto dari Perangkat',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickProfilePhoto();
                },
              ),
              if (_hasCustomAvatar) ...[
                const SizedBox(height: 10),
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  tileColor: isDark ? const Color(0xFF2D161A) : const Color(0xFFFEF2F2),
                  leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626)),
                  title: const Text(
                    'Hapus Foto Profil',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmDeleteProfilePhoto();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInteractiveProfileAvatar(bool isDark, {double size = 68}) {
    final localBytes = AuthSessionService.avatarBytes;
    final remoteUrl = _remotePhotoUrl;

    Widget imageChild;
    if (localBytes != null) {
      imageChild = Image.memory(
        localBytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    } else if (remoteUrl.isNotEmpty) {
      imageChild = CachedNetworkImage(
        imageUrl: remoteUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorWidget: (_, __, ___) => Icon(
          Icons.person_outline_rounded,
          size: size * 0.52,
          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0F172A),
        ),
      );
    } else {
      imageChild = Icon(
        Icons.person_outline_rounded,
        size: size * 0.52,
        color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0F172A),
      );
    }

    return GestureDetector(
      onTap: () => _showAvatarOptionsSheet(isDark),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                width: 2,
              ),
            ),
            child: ClipOval(
              child: _isUpdatingAvatar
                  ? const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0284C7)),
                      ),
                    )
                  : Center(child: imageChild),
            ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: const Color(0xFF0284C7),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  width: 2,
                ),
              ),
              child: const Icon(Icons.camera_alt_rounded, size: 12, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  bool get _isSignedIn => _user != null || _localSession != null;

  Future<void> _loadProfile() async {
    final spUser = _supabase?.auth.currentUser;
    final localUser = AuthSessionService.currentUser;
    if (spUser == null && localUser == null) {
      if (!mounted) return;
      setState(() {
        _profile = null;
        _localSession = null;
        _isLoading = false;
      });
      return;
    }

    if (localUser != null && spUser == null) {
      if (!mounted) return;
      setState(() {
        _localSession = localUser;
        _profile = localUser;
        _isLoading = false;
      });
      final email = localUser['email']?.toString() ?? '';
      if (email.isNotEmpty) {
        unawaited(AuthSessionService.syncStatusWithBackend(email));
      }
      return;
    }

    try {
      final profile = await ProfileService.fetchProfile().timeout(const Duration(milliseconds: 2200));
      if (!mounted) return;
      setState(() {
        _profile = profile ?? localUser;
        _user = _supabase?.auth.currentUser;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _profile = localUser;
        _isLoading = false;
      });
    }
  }

  String get _displayName {
    final fullName = _profile?['full_name']?.toString().trim();
    if (fullName != null && fullName.isNotEmpty) return fullName;

    final localName = _localSession?['full_name']?.toString().trim();
    if (localName != null && localName.isNotEmpty) return localName;

    final username = _profile?['username']?.toString().trim();
    if (username != null && username.isNotEmpty) return username;

    final metadata = _user?.userMetadata;
    final metadataName = metadata?['full_name']?.toString().trim();
    if (metadataName != null && metadataName.isNotEmpty) {
      return metadataName;
    }

    final email = _email;
    if (email.contains('@')) {
      return email.split('@').first;
    }

    return 'Tamu';
  }

  String get _email {
    final localEmail = _localSession?['email']?.toString().trim();
    if (localEmail != null && localEmail.isNotEmpty) return localEmail;
    return _user?.email ?? '-';
  }

  String get _phone {
    final profilePhone = _profile?['phone']?.toString().trim();
    if (profilePhone != null && profilePhone.isNotEmpty) {
      return profilePhone;
    }
    final authPhone = _user?.phone;
    if (authPhone != null && authPhone.isNotEmpty) {
      return authPhone;
    }
    return 'Belum ditambahkan';
  }

  Future<void> _openLogin() async {
    if (_isSignedIn) return;

    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const LoginScreen(),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      await _loadProfile();
    }
  }

  Future<void> _openRegister() async {
    if (_isSignedIn) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const RegisterScreen(),
      ),
    );

    if (!mounted) return;
    _user = _supabase?.auth.currentUser;
    _localSession = AuthSessionService.currentUser;
    await _loadProfile();
  }

  Future<void> _loginWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final userModel = await FirebaseAuthService().signInWithGoogle();

      // Simpan sesi lokal instan terlebih dahulu agar langsung masuk tanpa tunggu jaringan
      await AuthSessionService.setSession({
        'id': userModel.id,
        'email': userModel.email,
        'full_name': userModel.fullName,
        'photo_url': userModel.photoUrl,
        'role': userModel.role,
        'is_subscribed': userModel.isSubscribed || userModel.isVip,
        'provider': 'google',
      });

      // Sinkronkan ke backend PHP secara non-blocking di background
      unawaited(
        http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/auth/google'),
              headers: ApiConfig.headers,
              body: jsonEncode({
                'email': userModel.email,
                'full_name': userModel.fullName,
                'photo_url': userModel.photoUrl,
                'uid': userModel.id,
              }),
            )
            .timeout(const Duration(seconds: 2))
            .then((res) async {
              if (res.statusCode == 200) {
                final json = jsonDecode(res.body);
                final tok = (json['data']?['access_token'] ?? json['data']?['token'])?.toString();
                final backendUser = json['data']?['user'] as Map?;
                if (tok != null && tok.isNotEmpty) {
                  await AuthSessionService.setSession({
                    'id': userModel.id,
                    'email': userModel.email,
                    'full_name': userModel.fullName,
                    'photo_url': userModel.photoUrl,
                    'role': backendUser?['role'] ?? userModel.role,
                    'is_subscribed': backendUser?['is_subscribed'] == true,
                    'provider': 'google',
                  }, token: tok);
                }
              }
            })
            .catchError((_) {}),
      );

      if (!mounted) return;
      await _loadProfile();
    } catch (e) {
      if (!e.toString().contains('__google_cancelled__')) {
        debugPrint('[AccountScreen] Google sign-in notice: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _editProfile() async {
    if (!_isSignedIn) return;

    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _EditProfileDialog(
        fullName: _profile?['full_name']?.toString() ?? _displayName,
        username: _profile?['username']?.toString() ?? '',
        phone: _profile?['phone']?.toString() ?? '',
      ),
    );

    if (!mounted || result != true) return;
    await _loadProfile();
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Keluar dari akun?', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'Kamu perlu masuk kembali untuk mengakses akun pembaca dan langganan e-paper.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await AuthSessionService.signOut();
      if (!mounted) return;
      setState(() {
        _user = null;
        _localSession = null;
        _profile = null;
      });
    } catch (e) {
      debugPrint('[AccountScreen] Sign-out notice: $e');
    }
  }

  void _openPremium() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const PremiumScreen(),
      ),
    );
  }

  Widget _buildGoogleIcon() {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
      ),
      child: const Text(
        'G',
        style: TextStyle(
          fontFamily: 'serif',
          fontSize: 15,
          fontWeight: FontWeight.w900,
          color: Color(0xFF4285F4),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF090D16) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Column(
          children: [
            // Identitas Resmi Magelang Ekspres (Sama Persis Beranda)
            const AppBrandHeader(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF0284C7)))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      children: [
                        // 1. KARTU PROFIL UTAMA (SESUAI DENGAN WEBSITE)
                        _buildWebStyleAccountCard(isDark, cardBg, borderColor, textPrimary, textSecondary),
                const SizedBox(height: 18),

                // 2. KARTU PAKET LANGGANAN VIP
                _buildSubscriptionCard(isDark, cardBg, borderColor, textPrimary, textSecondary),
                const SizedBox(height: 18),

                // 3. KARTU INFORMASI REKENING RESMI & PEMBAYARAN (PERSIS WEB)
                _buildBankTransferCard(isDark, cardBg, borderColor, textPrimary, textSecondary),
                const SizedBox(height: 18),

                // 4. KARTU INFORMASI AKUN
                if (_isSignedIn) ...[
                  _buildAccountInfoCard(isDark, cardBg, borderColor, textPrimary, textSecondary),
                  const SizedBox(height: 18),
                ],

                // 5. KARTU KANTOR REDAKSI MAGELANG EKSPRES
                _buildRedaksiCard(),
                const SizedBox(height: 18),

                // 6. SERVER API HOST CONFIGURATION
                _buildServerConfigCard(isDark, cardBg, borderColor, textPrimary, textSecondary),
                const SizedBox(height: 24),

                // FOOTER BRAND
                Center(
                  child: Column(
                    children: [
                      Text(
                        'PT Wahana Semesta Magelang Digital • Disway Network',
                        style: TextStyle(
                          color: textSecondary,
                          fontWeight: FontWeight.bold,
                          fontSize: 10.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Akurat, Terpercaya, dan Menginspirasi',
                        style: TextStyle(
                          color: Color(0xFFDC2626),
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.bold,
                          fontSize: 9.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

  /// Tampilan Akun Pembaca Persis Web (Guest State vs Logged-In State)
  Widget _buildWebStyleAccountCard(bool isDark, Color cardBg, Color borderColor, Color textPrimary, Color textSecondary) {
    if (!_isSignedIn) {
      // GUEST STATE (PERSIS DENGAN MODAL & TOPBAR WEBSITE)
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            // Foto Profil Interaktif (Bisa Tambah dari Perangkat & Hapus Foto)
            _buildInteractiveProfileAvatar(isDark, size: 72),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _isUpdatingAvatar ? null : _pickProfilePhoto,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFF0284C7),
                  ),
                  icon: const Icon(Icons.add_a_photo_outlined, size: 14),
                  label: Text(
                    _hasCustomAvatar ? 'Ganti Foto' : 'Tambah Foto Profil',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
                if (_hasCustomAvatar)
                  TextButton.icon(
                    onPressed: _isUpdatingAvatar ? null : _confirmDeleteProfilePhoto,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: const Color(0xFFDC2626),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 14),
                    label: const Text(
                      'Hapus Foto',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
            if (_avatarError != null) ...[
              const SizedBox(height: 4),
              Text(
                _avatarError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'MAGELANG EKSPRES',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: textPrimary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Akurat, Terpercaya, dan Menginspirasi',
              style: TextStyle(
                fontSize: 9.5,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.bold,
                color: Color(0xFFDC2626),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Mohon maaf, silakan mendaftar akun terlebih dahulu untuk masuk sebagai pembaca atau pelanggan, atau masuk langsung menggunakan Google.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),

            // Tombol Masuk Akun & Daftar Baru (Row)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _openLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Masuk Akun', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _openRegister,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: borderColor, width: 1.2),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Daftar Baru', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Divider Pemisah "ATAU MASUK CEPAT"
            Row(
              children: [
                Expanded(child: Divider(color: borderColor)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'ATAU MASUK CEPAT',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: textSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: borderColor)),
              ],
            ),
            const SizedBox(height: 14),

            // Tombol Masuk dengan Google Resmi
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _loginWithGoogle,
                style: OutlinedButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                  foregroundColor: textPrimary,
                  side: BorderSide(color: borderColor),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _buildGoogleIcon(),
                label: const Text(
                  'Masuk dengan Google',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // LOGGED-IN STATE (PERSIS DENGAN TOPBAR USER STATE WEBSITE DENGAN WAVE EMOJI)
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          // Baris Greeting + Foto Profil Interaktif dari Perangkat
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isDark ? const Color(0xFF1E3A8A) : const Color(0xFFBAE6FD)),
            ),
            child: Row(
              children: [
                _buildInteractiveProfileAvatar(isDark, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Selamat datang,',
                        style: TextStyle(
                          fontSize: 11,
                          color: textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _displayName,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        _email,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF38BDF8),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                // Badge Status Langganan Aktual (Premium vs Reguler)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: SubscriptionService.isVip
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF0284C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    SubscriptionService.isVip ? 'PREMIUM AKTIF' : 'REGULER',
                    style: TextStyle(
                      color: SubscriptionService.isVip ? Colors.black : Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Kontrol Tambah/Ganti & Hapus Foto Profil
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isUpdatingAvatar ? null : _pickProfilePhoto,
                  icon: const Icon(Icons.add_a_photo_outlined, size: 15),
                  label: Text(
                    _hasCustomAvatar ? 'Ganti Foto Profil' : 'Tambah Foto Profil',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0284C7),
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                  ),
                ),
              ),
              if (_hasCustomAvatar) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _isUpdatingAvatar ? null : _confirmDeleteProfilePhoto,
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text(
                    'Hapus Foto',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  ),
                ),
              ],
            ],
          ),
          if (_avatarError != null) ...[
            const SizedBox(height: 6),
            Text(
              _avatarError!,
              style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 10),

          // Tombol Aksi Profil & Logout
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _editProfile,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit Profil'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textPrimary,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: const Text('Keluar Akun'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Kartu Paket Langganan VIP
  Widget _buildSubscriptionCard(bool isDark, Color cardBg, Color borderColor, Color textPrimary, Color textSecondary) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFFF59E0B),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Paket Langganan Premium E-Paper',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      'Akses penuh koran cetak digital tanpa iklan',
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openPremium,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
              icon: const Icon(Icons.star_rounded, size: 16),
              label: const Text('Pilih / Perpanjang Paket Premium', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu Rekening Bank Mandiri Resmi (Persis Web)
  Widget _buildBankTransferCard(bool isDark, Color cardBg, Color borderColor, Color textPrimary, Color textSecondary) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: isDark ? const Color(0xFF1E3A8A) : const Color(0xFFBAE6FD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Bank Mandiri (KCP Magelang)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                ),
              ),
              const Text(
                'MANDIRI',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0284C7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '185-00-0396800-2',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
              color: textPrimary,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Atas Nama: PT Wahana Semesta Magelang Digital',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu Informasi Akun
  Widget _buildAccountInfoCard(bool isDark, Color cardBg, Color borderColor, Color textPrimary, Color textSecondary) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Informasi Akun',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textPrimary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.email_outlined, size: 16, color: textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Alamat Email', style: TextStyle(fontSize: 10, color: textSecondary)),
                    Text(_email, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textPrimary)),
                  ],
                ),
              ),
            ],
          ),
          Divider(height: 20, color: borderColor),
          Row(
            children: [
              Icon(Icons.phone_outlined, size: 16, color: textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nomor Telepon', style: TextStyle(fontSize: 10, color: textSecondary)),
                    Text(_phone, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textPrimary)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Kartu Informasi Kantor Redaksi
  Widget _buildRedaksiCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1E2E), // Slate dark elegan
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E3A8A).withValues(alpha: 0.4)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Baris 1: Ikon Gedung + Kantor Redaksi Magelang Ekspres + Tombol Lihat Profil ↗
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Text('🏢', style: TextStyle(fontSize: 15)),
                  SizedBox(width: 8),
                  Text(
                    'Kantor Redaksi Magelang Ekspres',
                    style: TextStyle(
                      color: Color(0xFFFBBF24), // Kuning emas
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => _showKantorRedaksiModal(context),
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Lihat Profil',
                        style: TextStyle(
                          color: Color(0xFF38BDF8), // Biru langit
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(Icons.arrow_outward, color: Color(0xFF38BDF8), size: 12),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Baris 2: Ikon Pin Lokasi + Alamat Lengkap
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('📍', style: TextStyle(fontSize: 13)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Harian Umum Magelang Ekspres • PT. Wahana Semesta Magelang (Grup Jawa Pos) • Jl. A. Yani No. 348 Kedungsari Kota Magelang • NPWP: 02.840.142.0-524.000',
                  style: TextStyle(
                    color: Color(0xFFF8FAFC),
                    fontSize: 10.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),

          // Baris 3: Ikon Telepon & Jam Operasional
          const Row(
            children: [
              Text('📞', style: TextStyle(fontSize: 12)),
              SizedBox(width: 5),
              Text(
                'Telepon: ',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
              ),
              Text(
                '(0293) 310846',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(width: 12),
              Text('🕒', style: TextStyle(fontSize: 12)),
              SizedBox(width: 5),
              Expanded(
                child: Text(
                  'Senin – Jumat 09.00 – 16.00 WIB',
                  style: TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontSize: 10,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Menampilkan modal profil kantor redaksi
  void _showKantorRedaksiModal(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F1E2E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text('🏢', style: TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kantor Redaksi Magelang Ekspres',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Kantor Redaksi & Penerbitan Digital Resmi',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF135CA8),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: isDark ? const Color(0xFF334155) : Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              'Alamat & Kontak:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF0F172A)),
            ),
            const SizedBox(height: 8),
            Text(
              'Jl. Ahmad Yani No.348, Kedungsari, Kec. Magelang Utara, Kota Magelang, Jawa Tengah 59155\nTelepon: (0293) 310846\nJam Operasional: Senin – Jumat 09.00 – 16.00 WIB',
              style: TextStyle(fontSize: 11.5, height: 1.5, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Kartu Konfigurasi Server API
  Widget _buildServerConfigCard(bool isDark, Color cardBg, Color borderColor, Color textPrimary, Color textSecondary) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.dns_outlined, color: Color(0xFF0284C7)),
        title: Text('Endpoint Server API', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textPrimary)),
        subtitle: Text(ApiConfig.baseUrl, style: TextStyle(fontSize: 11, color: textSecondary)),
        trailing: Icon(Icons.edit_outlined, size: 18, color: textSecondary),
        onTap: () => _editApiHostDialog(context),
      ),
    );
  }

  void _editApiHostDialog(BuildContext context) {
    final controller = TextEditingController(text: ApiConfig.baseUrl);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ubah Host Server API', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan URL Server Backend (contoh:\nhttp://127.0.0.1:8080/api atau http://10.0.2.2:8080/api):',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: 'http://...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await ApiConfig.resetToDefault();
              unawaited(ArticleService.fetchArticles(forceRefresh: true));
              unawaited(EpaperService.fetchPublished(forceRefresh: true));
              if (mounted) setState(() {});
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Reset Default'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newHost = controller.text.trim();
              if (newHost.isNotEmpty) {
                await ApiConfig.setCustomHost(newHost);
                unawaited(ArticleService.fetchArticles(forceRefresh: true));
                unawaited(EpaperService.fetchPublished(forceRefresh: true));
                if (mounted) setState(() {});
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({
    required this.fullName,
    required this.username,
    required this.phone,
  });

  final String fullName;
  final String username;
  final String phone;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullNameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _phoneController;

  bool _isLoading = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _fullNameController = TextEditingController(text: widget.fullName);
    _usernameController = TextEditingController(text: widget.username);
    _phoneController = TextEditingController(text: widget.phone);
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      await ProfileService.updateProfile(
        fullName: _fullNameController.text,
        username: _usernameController.text,
        phone: _phoneController.text,
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = 'Gagal memperbarui profil: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Edit Profil', style: TextStyle(fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_errorText != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
                  ),
                ),
              TextFormField(
                controller: _fullNameController,
                decoration: InputDecoration(
                  labelText: 'Nama Lengkap',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Nama lengkap wajib diisi.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _usernameController,
                decoration: InputDecoration(
                  labelText: 'Username',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Username wajib diisi.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Nomor Telepon',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0284C7),
            foregroundColor: Colors.white,
          ),
          onPressed: _isLoading ? null : _submit,
          child: _isLoading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Simpan'),
        ),
      ],
    );
  }
}
