import 'package:flutter/material.dart';
import '../../models/user_model.dart';
import '../../services/firebase_auth_service.dart';
import '../client/client_shell.dart';
import 'login_view.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final FirebaseAuthService _authService = FirebaseAuthService();
  bool _isInitializing = true;

  @override
  void initState() {
    super.initState();
    _authService.currentUserNotifier.addListener(_onAuthChanged);
    _initAuth();
  }

  void _initAuth() async {
    await _authService.initialize();
    if (mounted) {
      setState(() => _isInitializing = false);
    }
  }

  void _onAuthChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _authService.currentUserNotifier.removeListener(_onAuthChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitializing) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F172A),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'MAGELANG EKSPRES',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              SizedBox(height: 16),
              CircularProgressIndicator(color: Color(0xFF0284C7)),
            ],
          ),
        ),
      );
    }

    final UserModel? user = _authService.currentUser;

    // Strict Gate: Tanpa autentikasi, pengguna selalu diarahkan ke LoginView
    if (user == null) {
      return const LoginView();
    }

    // Pengguna terautentikasi: Masuk ke Portal Klien
    return ClientShell(user: user);
  }
}
