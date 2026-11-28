import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/api_config.dart';
import '../services/auth_session_service.dart';
import '../services/firebase_auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _inlineError;

  static const Color _navy = Color(0xFF102A43);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      // 1. Utamakan login superkilat melalui Backend PHP API terpadu (/api/auth/login)
      try {
        await AuthSessionService.loginViaBackend(email: email, password: password);
        if (!mounted) return;
        Navigator.of(context).pop(true);
        return;
      } catch (backendErr) {
        // 2. Fallback ke Supabase Auth jika akun hanya terdaftar di Supabase
        try {
          final authRes = await Supabase.instance.client.auth
              .signInWithPassword(email: email, password: password)
              .timeout(const Duration(seconds: 3));
          final spUser = authRes.user;
          if (spUser != null) {
            await AuthSessionService.setSession({
              'id': spUser.id,
              'email': spUser.email ?? email,
              'full_name': spUser.userMetadata?['full_name'] ?? email.split('@').first,
              'role': 'reader',
              'provider': 'supabase',
            }, token: authRes.session?.accessToken);
            if (!mounted) return;
            Navigator.of(context).pop(true);
            return;
          }
        } catch (_) {}

        if (!mounted) return;
        final msg = backendErr.toString().replaceFirst('Exception: ', '');
        _showMessage(msg.isNotEmpty ? msg : 'Gagal masuk. Periksa email, kata sandi, atau koneksi.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loginWithGoogle() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    try {
      final userModel = await FirebaseAuthService().signInWithGoogle();

      await AuthSessionService.setSession({
        'id': userModel.id,
        'email': userModel.email,
        'full_name': userModel.fullName,
        'photo_url': userModel.photoUrl,
        'role': userModel.role,
        'is_subscribed': userModel.isSubscribed || userModel.isVip,
        'provider': 'google',
      });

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
            .catchError((_) => http.Response('', 500)),
      );

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      if (!e.toString().contains('__google_cancelled__')) {
        _showMessage('Gagal masuk dengan Google: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildGoogleLogo() {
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

  Future<void> _showForgotPasswordDialog() async {
    final resetEmailCtrl = TextEditingController(
      text: _emailController.text.trim(),
    );
    bool isSending = false;
    String? sentConfirmation;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(Icons.mark_email_read_outlined, color: _navy),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Lupa Kata Sandi',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Masukkan alamat Email / Gmail akun pembaca, pengguna, atau pelanggan Anda. Instruksi pemulihan kata sandi akan dikirim ke kotak masuk email Anda.',
                    style: TextStyle(fontSize: 13, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: resetEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: _inputDecoration(
                      label: 'Email / Gmail Anda',
                      icon: Icons.email_outlined,
                    ),
                  ),
                  if (sentConfirmation != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Text(
                        sentConfirmation!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF065F46),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Tutup'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: isSending
                      ? null
                      : () async {
                          final targetEmail = resetEmailCtrl.text.trim();
                          if (targetEmail.isEmpty ||
                              !targetEmail.contains('@')) {
                            _showMessage(
                              'Masukkan alamat Email / Gmail yang valid.',
                            );
                            return;
                          }
                          setDialogState(() => isSending = true);
                          try {
                            await http
                                .post(
                                  Uri.parse(
                                    '${ApiConfig.baseUrl}/auth/forgot-password',
                                  ),
                                  headers: {'Content-Type': 'application/json'},
                                  body: jsonEncode({'email': targetEmail}),
                                )
                                .timeout(const Duration(seconds: 2));
                          } catch (_) {}
                          try {
                            await Supabase.instance.client.auth
                                .resetPasswordForEmail(targetEmail)
                                .timeout(const Duration(seconds: 2));
                          } catch (_) {}
                          setDialogState(() {
                            isSending = false;
                            sentConfirmation =
                                'Tautan pemulihan kata sandi telah dikirim ke $targetEmail. Silakan periksa Inbox atau folder Spam Gmail Anda.';
                          });
                        },
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: Text(isSending ? 'Mengirim...' : 'Kirim ke Email'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    setState(() => _inlineError = message);
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final colors = Theme.of(context).colorScheme;

    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: colors.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 17,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: _navy,
          width: 1.8,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: colors.error,
          width: 1.8,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? colors.surface : const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: isDark ? colors.surface : const Color(0xFFF5F7FA),
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          onPressed: () => Navigator.of(context).pop(false),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(
                      Icons.newspaper_rounded,
                      color: Colors.white,
                      size: 42,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Magelang Ekspres',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: isDark ? colors.onSurface : _navy,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Masuk ke akunmu dan lanjutkan membaca berita '
                    'serta e-paper favorit.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Card(
                    elevation: isDark ? 0 : 1,
                    color: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: colors.outlineVariant.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Masuk Akun Pembaca',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Mohon maaf, bagi Anda yang belum memiliki akun silakan mendaftar terlebih dahulu atau masuk menggunakan Google.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [
                                AutofillHints.email,
                              ],
                              decoration: _inputDecoration(
                                label: 'Email / Gmail',
                                icon: Icons.email_outlined,
                              ),
                              validator: (value) {
                                final email = value?.trim() ?? '';
                                if (email.isEmpty) {
                                  return 'Email wajib diisi.';
                                }
                                if (!email.contains('@') ||
                                    !email.contains('.')) {
                                  return 'Masukkan email yang valid.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 18),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [
                                AutofillHints.password,
                              ],
                              onFieldSubmitted: (_) => _login(),
                              decoration: _inputDecoration(
                                label: 'Kata sandi',
                                icon: Icons.lock_outline_rounded,
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword
                                      ? 'Lihat kata sandi'
                                      : 'Sembunyikan kata sandi',
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Kata sandi wajib diisi.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 16,
                                  ),
                                  label: Text(
                                    _obscurePassword
                                        ? 'Lihat kata sandi'
                                        : 'Sembunyikan sandi',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _showForgotPasswordDialog,
                                  child: const Text(
                                    'Lupa kata sandi?',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFBA2525),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            if (_inlineError != null) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF2F2),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFFECACA)),
                                ),
                                child: Text(
                                  _inlineError!,
                                  style: const TextStyle(
                                    color: Color(0xFFB91C1C),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                            SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: _isLoading ? null : _login,
                                style: FilledButton.styleFrom(
                                  backgroundColor: _navy,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text(
                                        'Masuk Sekarang',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                Expanded(child: Divider(color: colors.outlineVariant.withValues(alpha: 0.5))),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  child: Text(
                                    'ATAU MASUK CEPAT',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: colors.onSurfaceVariant,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                                Expanded(child: Divider(color: colors.outlineVariant.withValues(alpha: 0.5))),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              height: 48,
                              child: OutlinedButton.icon(
                                onPressed: _isLoading ? null : _loginWithGoogle,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: isDark ? Colors.white : const Color(0xFF1E293B),
                                  backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                                  side: BorderSide(color: colors.outlineVariant),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: _buildGoogleLogo(),
                                label: const Text(
                                  'Masuk dengan Google',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: Text(
                      'Dengan masuk, kamu dapat menikmati '
                      'pengalaman membaca yang lebih personal.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
