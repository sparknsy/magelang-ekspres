import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SubscriptionService {
  static const String _prefKeyIsVip = 'app_user_is_vip';
  static const String _prefKeyVipExpiry = 'app_user_vip_expiry';

  static final ValueNotifier<bool> isVipNotifier = ValueNotifier<bool>(false);

  /// Inisialisasi status VIP awal dari SharedPreferences (0 ms) lalu verifikasi Supabase bila aktif
  static Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localVip = prefs.getBool(_prefKeyIsVip) ?? false;
      final expiryStr = prefs.getString(_prefKeyVipExpiry);

      if (localVip && expiryStr != null) {
        final expiry = DateTime.tryParse(expiryStr);
        if (expiry != null && DateTime.now().isAfter(expiry)) {
          await setVip(false);
          return;
        }
      }

      isVipNotifier.value = localVip;

      // Cek Supabase dengan guard aman agar tidak pernah throw jika Supabase belum siap
      try {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          final profile = await Supabase.instance.client
              .from('profiles')
              .select('role')
              .eq('id', user.id)
              .maybeSingle()
              .timeout(const Duration(milliseconds: 1500));

          if (profile != null) {
            final role = profile['role']?.toString().toLowerCase();
            if (role == 'subscriber' || role == 'vip' || role == 'admin' || role == 'super_admin') {
              await setVip(true);
              return;
            }
          }
        }
      } catch (_) {}
    } catch (e) {
      debugPrint('[SubscriptionService] Error init: $e');
    }
  }

  static bool get isVip => isVipNotifier.value;

  static Future<void> setVip(bool status, {DateTime? expiryDate}) async {
    isVipNotifier.value = status;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKeyIsVip, status);
      if (expiryDate != null) {
        await prefs.setString(_prefKeyVipExpiry, expiryDate.toIso8601String());
      } else if (!status) {
        await prefs.remove(_prefKeyVipExpiry);
      }
    } catch (_) {}
  }

  /// Cek apakah edisi e-paper berstatus premium
  static bool isEditionPremium(Map<String, dynamic>? publication) {
    if (publication == null) return false;

    final id = publication['id']?.toString() ?? '';
    if (id == 'ed-perdana-2005' || id == 'ed-nov-04') {
      return false;
    }

    if (publication['is_free'] == true ||
        publication['is_free'] == 1 ||
        publication['is_free'] == '1') {
      return false;
    }

    final prem = publication['is_premium'];
    if (prem == false || prem == 0 || prem == '0' || prem == 'false') {
      return false;
    }
    if (prem == true || prem == 1 || prem == '1' || prem == 'true') {
      return true;
    }

    final priceRaw = publication['price'];
    if (priceRaw != null) {
      final priceNum = num.tryParse(priceRaw.toString()) ?? 0;
      if (priceNum > 0) return true;
    }

    return false;
  }
}
