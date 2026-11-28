import 'package:flutter/material.dart';
import '../core/network/connection_state_manager.dart';

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ConnectionStateManager().isOnlineNotifier,
      builder: (context, isOnline, child) {
        if (isOnline) return const SizedBox.shrink();

        return Container(
          width: double.infinity,
          color: const Color(0xFFD97706), // Amber warning
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Text(
                'Mode Offline Aktif — Menampilkan data cache lokal. Perubahan akan disinkronkan otomatis saat koneksi pulih.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );
  }
}
