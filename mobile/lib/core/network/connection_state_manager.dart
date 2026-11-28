import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../config/supabase_config.dart';

/// Pemantau koneksi super ringan (paralel <= 1.2 detik, hemat baterai & CPU HP)
class ConnectionStateManager {
  static final ConnectionStateManager _instance = ConnectionStateManager._internal();
  factory ConnectionStateManager() => _instance;
  ConnectionStateManager._internal();

  final ValueNotifier<bool> isOnlineNotifier = ValueNotifier<bool>(true);
  bool get isOnline => isOnlineNotifier.value;

  Timer? _pollingTimer;
  bool _checking = false;
  final List<VoidCallback> _onReconnectCallbacks = [];

  void addReconnectListener(VoidCallback callback) {
    if (!_onReconnectCallbacks.contains(callback)) {
      _onReconnectCallbacks.add(callback);
    }
  }

  void removeReconnectListener(VoidCallback callback) {
    _onReconnectCallbacks.remove(callback);
  }

  void startMonitoring({Duration interval = const Duration(seconds: 30)}) {
    _pollingTimer?.cancel();
    unawaited(checkConnection());
    _pollingTimer = Timer.periodic(interval, (_) => checkConnection());
  }

  void stopMonitoring() {
    _pollingTimer?.cancel();
  }

  Future<bool> checkConnection() async {
    if (_checking) return isOnlineNotifier.value;
    _checking = true;
    try {
      final endpoints = <String>{
        '${ApiConfig.baseUrl}/health',
        SupabaseConfig.url,
      }.toList();

      final completer = Completer<bool>();
      int remaining = endpoints.length;

      for (final endpoint in endpoints) {
        http
            .get(Uri.parse(endpoint))
            .timeout(const Duration(milliseconds: 1200))
            .then((res) {
          if (res.statusCode >= 200 && res.statusCode < 500 && !completer.isCompleted) {
            completer.complete(true);
          }
        }).catchError((_) {}).whenComplete(() {
          remaining--;
          if (remaining == 0 && !completer.isCompleted) {
            completer.complete(false);
          }
        });
      }

      final hasConnection = await completer.future;
      final previousState = isOnlineNotifier.value;
      isOnlineNotifier.value = hasConnection;

      if (!previousState && hasConnection) {
        debugPrint('[ConnectionStateManager] Koneksi pulih, sinkronisasi otomatis...');
        for (final callback in List<VoidCallback>.from(_onReconnectCallbacks)) {
          try {
            callback();
          } catch (e) {
            debugPrint('[ConnectionStateManager] Reconnect callback error: $e');
          }
        }
      }
      return hasConnection;
    } finally {
      _checking = false;
    }
  }
}
