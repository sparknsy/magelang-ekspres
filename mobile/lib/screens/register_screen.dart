
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/api_config.dart';
import '../services/auth_session_service.dart';
import '../services/firebase_auth_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _loading = false;
  bool _showPassword = false;
  String? _inlineError;

  static const Color navy = Color(0xFF102A43);

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _required(String? value, String label) {
    if (value == null || value.trim().isEmpty) {
      return '$label wajib diisi.';
    }
    return null;
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    final fullName = _nameController.text.trim();
    final username = _usernameController.text.trim().toLowerCase();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      // 1. Daftarkan langsung ke Backend PHP terpadu agar langsung tercatat di Dashboard Admin
      await AuthSessionService.registerViaBackend(
        fullName: fullName,
        username: username,
        email: email,
        password: password,
      );

      // 2. Sinkronkan ke Supabase secara non-blocking
      Supabase.instance.client.auth
          .signUp(
            email: email,
            password: password,
            data: {'full_name': fullName, 'username': username},
          )
          .timeout(const Duration(seconds: 2))
          .catchError((_) => AuthResponse());

      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (backendErr) {
      // Fallback jika backend lokal belum aktif -> coba daftar lewat Supabase
      try {
        final response = await Supabase.instance.client.auth
            .signUp(
              email: email,
              password: password,
              data: {'full_name': fullName, 'username': username},
            )
            .timeout(const Duration(seconds: 3));

        if (!mounted) return;
        if (response.user != null) {
          await AuthSessionService.setSession({
            'id': response.user!.id,
            'email': email,
            'full_name': fullName,
            'username': username,
            'role': 'reader',
            'provider': 'supabase',
          }, token: response.session?.accessToken);
        }
        if (!mounted) return;
        Navigator.of(context).pop();
      } catch (_) {
        if (!mounted) return;
        final msg = backendErr.toString().replaceFirst('Exception: ', '');
        setState(() => _inlineError = 'Registrasi gagal: $msg');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _registerWithGoogle() async {
    if (_loading) return;
    setState(() {
      _loading = true;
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

      // Sinkronkan ke local backend di background agar instan tanpa loading lama
      unawaited(
        http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/auth/google'),
              headers: {'Content-Type': 'application/json'},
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
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      if (!e.toString().contains('__google_cancelled__')) {
        setState(() => _inlineError = 'Gagal daftar dengan Google: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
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

  InputDecoration _decoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDCE4EC)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: navy, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 15,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: navy,
        elevation: 0,
        title: const Text(
          'Daftar Akun',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(
                    color: Color(0xFFE4EAF1),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.newspaper_rounded,
                          size: 48,
                          color: navy,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Magelang Ekspres',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Buat akun untuk menikmati koran digital.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.blueGrey,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 28),

                        TextFormField(
                          controller: _nameController,
                          decoration: _decoration('Nama lengkap'),
                          textCapitalization: TextCapitalization.words,
                          validator: (value) =>
                              _required(value, 'Nama lengkap'),
                        ),
                        const SizedBox(height: 16),

                        TextFormField(
                          controller: _usernameController,
                          decoration: _decoration('Username'),
                          autocorrect: false,
                          validator: (value) {
                            final error = _required(value, 'Username');
                            if (error != null) return error;

                            if (!RegExp(r'^[a-zA-Z0-9_.-]{3,30}$')
                                .hasMatch(value!.trim())) {
                              return 'Gunakan 3-30 karakter: huruf, angka, titik, _ atau -.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        TextFormField(
                          controller: _emailController,
                          decoration: _decoration('Email'),
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          validator: (value) {
                            final error = _required(value, 'Email');
                            if (error != null) return error;

                            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                .hasMatch(value!.trim())) {
                              return 'Format email tidak valid.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        TextFormField(
                          controller: _passwordController,
                          obscureText: !_showPassword,
                          decoration: _decoration('Kata sandi').copyWith(
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() {
                                  _showPassword = !_showPassword;
                                });
                              },
                              icon: Icon(
                                _showPassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                              ),
                            ),
                          ),
                          validator: (value) {
                            final error = _required(value, 'Kata sandi');
                            if (error != null) return error;

                            if (value!.length < 8) {
                              return 'Kata sandi minimal 8 karakter.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        TextFormField(
                          controller: _confirmPasswordController,
                          obscureText: !_showPassword,
                          decoration: _decoration(
                            'Konfirmasi kata sandi',
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Konfirmasi kata sandi wajib diisi.';
                            }

                            if (value != _passwordController.text) {
                              return 'Konfirmasi kata sandi tidak cocok.';
                            }

                            return null;
                          },
                        ),
                        const SizedBox(height: 24),
                        if (_inlineError != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            margin: const EdgeInsets.only(bottom: 14),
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
                          height: 50,
                          child: FilledButton(
                            onPressed: _loading ? null : _register,
                            style: FilledButton.styleFrom(
                              backgroundColor: navy,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: _loading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Daftar Sekarang',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Row(
                          children: [
                            Expanded(child: Divider(color: Color(0xFFDCE4EC))),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Text(
                                'ATAU DAFTAR CEPAT',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF94A3B8),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Expanded(child: Divider(color: Color(0xFFDCE4EC))),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _registerWithGoogle,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF1E293B),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: _buildGoogleLogo(),
                            label: const Text(
                              'Daftar dengan Google',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        TextButton(
                          onPressed: _loading
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text(
                            'Sudah punya akun? Masuk',
                            style: TextStyle(
                              color: navy,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
