import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/api_config.dart';
import '../core/config/supabase_config.dart';
import '../core/network/connection_state_manager.dart';
import '../core/network/offline_cache_manager.dart';
import '../models/article_model.dart';
import '../models/payment_model.dart';
import '../models/publication_model.dart';
import '../models/user_model.dart';
import 'article_service.dart';
import 'epaper_service.dart';

class SupabaseRealtimeService {
  static final SupabaseRealtimeService _instance = SupabaseRealtimeService._internal();
  factory SupabaseRealtimeService() => _instance;
  SupabaseRealtimeService._internal();

  final OfflineCacheManager _cache = OfflineCacheManager();
  final ConnectionStateManager _network = ConnectionStateManager();

  SupabaseClient? _client;
  SupabaseClient get client => _client ?? Supabase.instance.client;

  // Realtime Notifiers
  final ValueNotifier<List<ArticleModel>> articlesNotifier = ValueNotifier<List<ArticleModel>>([]);
  final ValueNotifier<List<PublicationModel>> publicationsNotifier = ValueNotifier<List<PublicationModel>>([]);
  final ValueNotifier<List<PaymentModel>> paymentsNotifier = ValueNotifier<List<PaymentModel>>([]);
  final ValueNotifier<List<UserModel>> usersNotifier = ValueNotifier<List<UserModel>>([]);

  // Realtime Channel subscriptions
  RealtimeChannel? _articlesChannel;
  RealtimeChannel? _publicationsChannel;
  RealtimeChannel? _paymentsChannel;
  Timer? _realtimeSyncTimer;

  RealtimeChannel? get articlesChannel => _articlesChannel;
  RealtimeChannel? get publicationsChannel => _publicationsChannel;
  RealtimeChannel? get paymentsChannel => _paymentsChannel;

  void dispose() {
    _realtimeSyncTimer?.cancel();
    _articlesChannel?.unsubscribe();
    _publicationsChannel?.unsubscribe();
    _paymentsChannel?.unsubscribe();
  }

  bool _initialized = false;

  void startRealtimeBackgroundSync() {
    _realtimeSyncTimer?.cancel();
    // Sinkronisasi background hemat daya & anti-lemot setiap 30 detik (Realtime WebSocket tetap instan 0ms)
    _realtimeSyncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(ArticleService.fetchArticles(forceRefresh: true));
      unawaited(EpaperService.fetchPublished(forceRefresh: true));
    });
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      _client = Supabase.instance.client;
    } catch (_) {
      // Supabase not yet initialized in main, wait for it
    }

    // Pasang listener kembalinya koneksi internet
    _network.addReconnectListener(() {
      debugPrint('[SupabaseRealtimeService] 🔄 Sinkronisasi offline queue setelah koneksi pulih...');
      syncOfflineQueue();
      fetchArticles();
      fetchPublications();
    });

    // Mulai dengarkan Realtime channel dua arah
    _setupRealtimeSubscriptions();

    // Muat data awal (HANYA muat Cache instan 0ms, background sync terpisah)
    await loadInitialData();
  }

  /// Pasang Realtime Channel Supabase untuk sinkronisasi instan
  void _setupRealtimeSubscriptions() {
    try {
      final sp = client;

      // 1. Channel Articles: Mendengarkan INSERT, UPDATE, DELETE dua arah
      _articlesChannel = sp.channel('public:articles')
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'articles',
          callback: (payload) {
            debugPrint('[Realtime Articles Event] ${payload.eventType}: ${payload.newRecord}');
            _handleArticleRealtimeEvent(payload);
          },
        )
        ..subscribe((status, error) {
          debugPrint('[Realtime Articles Status] $status (Error: $error)');
        });

      // 2. Channel Publications: Mendengarkan perubahan E-paper
      _publicationsChannel = sp.channel('public:publications')
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'publications',
          callback: (payload) {
            debugPrint('[Realtime Publications Event] ${payload.eventType}: ${payload.newRecord}');
            _handlePublicationRealtimeEvent(payload);
          },
        )
        ..subscribe((status, error) {
          debugPrint('[Realtime Publications Status] $status');
        });

      // 3. Channel Payments: Mendengarkan konfirmasi pembayaran VIP
      _paymentsChannel = sp.channel('public:payments')
        ..onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'payments',
          callback: (payload) {
            debugPrint('[Realtime Payments Event] ${payload.eventType}: ${payload.newRecord}');
            _handlePaymentRealtimeEvent(payload);
          },
        )
        ..subscribe((status, error) {
          debugPrint('[Realtime Payments Status] $status');
        });
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] Gagal inisialisasi Realtime subscriptions: $e');
    }
  }

  void _handleArticleRealtimeEvent(PostgresChangePayload payload) {
    final currentList = List<ArticleModel>.from(articlesNotifier.value);
    final event = payload.eventType;

    if (event == PostgresChangeEvent.insert) {
      final newArticle = ArticleModel.fromJson(payload.newRecord);
      currentList.removeWhere((a) => a.id == newArticle.id);
      currentList.insert(0, newArticle);
    } else if (event == PostgresChangeEvent.update) {
      final updatedArticle = ArticleModel.fromJson(payload.newRecord);
      final index = currentList.indexWhere((a) => a.id == updatedArticle.id);
      if (index != -1) {
        currentList[index] = updatedArticle;
      } else {
        currentList.insert(0, updatedArticle);
      }
    } else if (event == PostgresChangeEvent.delete) {
      final oldId = payload.oldRecord['id']?.toString();
      if (oldId != null) {
        currentList.removeWhere((a) => a.id == oldId);
      }
    }

    articlesNotifier.value = currentList;
    final jsonList = currentList.map((a) => a.toJson()).toList();
    ArticleService.syncFromModels(jsonList);
    _cache.saveArticles(jsonList);
  }

  void _handlePublicationRealtimeEvent(PostgresChangePayload payload) {
    final currentList = List<PublicationModel>.from(publicationsNotifier.value);
    final event = payload.eventType;

    if (event == PostgresChangeEvent.insert) {
      final newPub = PublicationModel.fromJson(payload.newRecord);
      currentList.removeWhere((p) => p.id == newPub.id);
      currentList.insert(0, newPub);
    } else if (event == PostgresChangeEvent.update) {
      final updatedPub = PublicationModel.fromJson(payload.newRecord);
      final index = currentList.indexWhere((p) => p.id == updatedPub.id);
      if (index != -1) {
        currentList[index] = updatedPub;
      } else {
        currentList.insert(0, updatedPub);
      }
    } else if (event == PostgresChangeEvent.delete) {
      final oldId = payload.oldRecord['id']?.toString();
      if (oldId != null) {
        currentList.removeWhere((p) => p.id == oldId);
      }
    }

    publicationsNotifier.value = currentList;
    final jsonList = currentList.map((p) => p.toJson()).toList();
    EpaperService.syncFromModels(jsonList);
    _cache.savePublications(jsonList);
  }

  void _handlePaymentRealtimeEvent(PostgresChangePayload payload) {
    final currentList = List<PaymentModel>.from(paymentsNotifier.value);
    final event = payload.eventType;

    if (event == PostgresChangeEvent.insert) {
      final newPay = PaymentModel.fromJson(payload.newRecord);
      currentList.removeWhere((p) => p.id == newPay.id);
      currentList.insert(0, newPay);
    } else if (event == PostgresChangeEvent.update) {
      final updatedPay = PaymentModel.fromJson(payload.newRecord);
      final index = currentList.indexWhere((p) => p.id == updatedPay.id);
      if (index != -1) {
        currentList[index] = updatedPay;
      } else {
        currentList.insert(0, updatedPay);
      }
    }

    paymentsNotifier.value = currentList;
  }

  /// Muat data awal dari cache secara instan (0 milidetik, tanpa tunggu jaringan)
  Future<void> loadInitialData() async {
    final cachedArticles = await _cache.getCachedArticles();
    if (cachedArticles.isNotEmpty) {
      articlesNotifier.value = cachedArticles.map((e) => ArticleModel.fromJson(e)).toList();
    }

    final cachedPubs = await _cache.getCachedPublications();
    if (cachedPubs.isNotEmpty) {
      publicationsNotifier.value = cachedPubs.map((e) => PublicationModel.fromJson(e)).toList();
    }
  }

  /// Gunakan host tercepat dari ApiConfig terpusat (tanpa probe berulang)
  Future<String> _resolveFastestHost() async {
    final base = await ApiConfig.probeFastestReachableHost();
    return base
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'/api$'), '');
  }

  // ==========================================
  // ARTIKEL CRUD (CLIENT & ADMIN)
  // ==========================================

  Future<List<ArticleModel>> fetchArticles() async {
    // 1. Coba dari Supabase Cloud (jika aktif) dengan timeout cepat 800ms
    try {
      final response = await client
          .from('articles')
          .select()
          .order('published_at', ascending: false)
          .limit(50)
          .timeout(const Duration(milliseconds: 800));

      final list = (response as List).map((e) => ArticleModel.fromJson(e)).toList();
      if (list.isNotEmpty) {
        articlesNotifier.value = list;
        _cache.saveArticles(list.map((a) => a.toJson()).toList());
        return list;
      }
    } catch (_) {}

    // 2. Ambil dari Backend API lokal superkilat (< 30ms)
    try {
      final host = await _resolveFastestHost();
      final res = await http
          .get(Uri.parse('http://$host/api/articles'))
          .timeout(const Duration(milliseconds: 1500));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final rawList = (data is Map && data['data'] != null)
            ? data['data'] as List
            : (data is List ? data : []);
        final list = rawList
            .map((e) => ArticleModel.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          articlesNotifier.value = list;
          _cache.saveArticles(list.map((a) => a.toJson()).toList());
          return list;
        }
      }
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] fetchArticles local API warning: $e');
    }

    return articlesNotifier.value;
  }

  Future<ArticleModel> createArticle(ArticleModel article) async {
    final payload = article.toJson();
    payload.remove('id'); // ID dihasilkan oleh database

    if (!_network.isOnline) {
      // Simpan di antrean offline
      await _cache.enqueueOfflineAction('create_article', payload);
      final offlineArticle = article.copyWith(id: 'offline_${DateTime.now().millisecondsSinceEpoch}');
      final current = List<ArticleModel>.from(articlesNotifier.value);
      current.insert(0, offlineArticle);
      articlesNotifier.value = current;
      return offlineArticle;
    }

    try {
      final res = await client.from('articles').insert(payload).select().single();
      final created = ArticleModel.fromJson(res);
      final current = List<ArticleModel>.from(articlesNotifier.value);
      current.removeWhere((a) => a.id == created.id);
      current.insert(0, created);
      articlesNotifier.value = current;
      await _cache.saveArticles(current.map((a) => a.toJson()).toList());
      return created;
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] Create article error: $e');
      rethrow;
    }
  }

  Future<ArticleModel> updateArticle(ArticleModel article) async {
    final payload = article.toJson();

    if (!_network.isOnline) {
      await _cache.enqueueOfflineAction('update_article', payload);
      final current = List<ArticleModel>.from(articlesNotifier.value);
      final index = current.indexWhere((a) => a.id == article.id);
      if (index != -1) current[index] = article;
      articlesNotifier.value = current;
      return article;
    }

    try {
      final res = await client
          .from('articles')
          .update(payload)
          .eq('id', article.id)
          .select()
          .single();

      final updated = ArticleModel.fromJson(res);
      final current = List<ArticleModel>.from(articlesNotifier.value);
      final index = current.indexWhere((a) => a.id == updated.id);
      if (index != -1) {
        current[index] = updated;
      } else {
        current.insert(0, updated);
      }
      articlesNotifier.value = current;
      await _cache.saveArticles(current.map((a) => a.toJson()).toList());
      return updated;
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] Update article error: $e');
      rethrow;
    }
  }

  Future<void> deleteArticle(String id) async {
    if (!_network.isOnline) {
      await _cache.enqueueOfflineAction('delete_article', {'id': id});
      final current = List<ArticleModel>.from(articlesNotifier.value);
      current.removeWhere((a) => a.id == id);
      articlesNotifier.value = current;
      return;
    }

    try {
      await client.from('articles').delete().eq('id', id);
      final current = List<ArticleModel>.from(articlesNotifier.value);
      current.removeWhere((a) => a.id == id);
      articlesNotifier.value = current;
      await _cache.saveArticles(current.map((a) => a.toJson()).toList());
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] Delete article error: $e');
      rethrow;
    }
  }

  // ==========================================
  // E-PAPER & PUBLICATIONS CRUD
  // ==========================================

  Future<List<PublicationModel>> fetchPublications() async {
    // 1. Coba dari Supabase Cloud (jika aktif) dengan timeout cepat 800ms
    try {
      final response = await client
          .from('publications')
          .select()
          .order('publication_date', ascending: false)
          .limit(30)
          .timeout(const Duration(milliseconds: 800));

      final list = (response as List).map((e) => PublicationModel.fromJson(e)).toList();
      if (list.isNotEmpty) {
        publicationsNotifier.value = list;
        _cache.savePublications(list.map((p) => p.toJson()).toList());
        return list;
      }
    } catch (_) {}

    // 2. Ambil dari Backend API lokal superkilat (< 30ms)
    try {
      final host = await _resolveFastestHost();
      final res = await http
          .get(Uri.parse('http://$host/api/publications'))
          .timeout(const Duration(milliseconds: 1500));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final rawList = (data is Map && data['data'] != null)
            ? data['data'] as List
            : (data is List ? data : []);
        final list = rawList
            .map((e) => PublicationModel.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          publicationsNotifier.value = list;
          _cache.savePublications(list.map((p) => p.toJson()).toList());
          return list;
        }
      }
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] fetchPublications local API warning: $e');
    }

    return publicationsNotifier.value;
  }

  Future<PublicationModel> createPublication(PublicationModel pub) async {
    final payload = pub.toJson();
    payload.remove('id');

    final res = await client.from('publications').insert(payload).select().single();
    final created = PublicationModel.fromJson(res);
    final current = List<PublicationModel>.from(publicationsNotifier.value);
    current.insert(0, created);
    publicationsNotifier.value = current;
    await _cache.savePublications(current.map((p) => p.toJson()).toList());
    return created;
  }

  Future<void> deletePublication(String id) async {
    await client.from('publications').delete().eq('id', id);
    final current = List<PublicationModel>.from(publicationsNotifier.value);
    current.removeWhere((p) => p.id == id);
    publicationsNotifier.value = current;
    await _cache.savePublications(current.map((p) => p.toJson()).toList());
  }

  // ==========================================
  // PEMBAYARAN QRIS & SUBSCRIPTION
  // ==========================================

  Future<PaymentModel> createPaymentOrder({
    required UserModel user,
    int amount = SupabaseConfig.subscriptionPrice,
    String planName = 'Paket 1 Bulan',
  }) async {
    final invoice = 'INV-${DateTime.now().millisecondsSinceEpoch}';
    final payload = {
      'invoice_no': invoice,
      'user_id': user.id,
      'user_email': user.email,
      'user_name': user.fullName,
      'amount_idr': amount,
      'plan_name': planName,
      'payment_method': 'QRIS Mandiri Standar Nasional',
      'status': 'pending',
    };

    try {
      final res = await client.from('payments').insert(payload).select().single();
      final payment = PaymentModel.fromJson(res);
      final current = List<PaymentModel>.from(paymentsNotifier.value);
      current.insert(0, payment);
      paymentsNotifier.value = current;
      return payment;
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] Create payment order fallback: $e');
      final localPayment = PaymentModel(
        id: 'pay_${DateTime.now().millisecondsSinceEpoch}',
        invoiceNo: invoice,
        userId: user.id,
        userEmail: user.email,
        userName: user.fullName,
        amountIdr: amount,
        planName: planName,
      );
      final current = List<PaymentModel>.from(paymentsNotifier.value);
      current.insert(0, localPayment);
      paymentsNotifier.value = current;
      return localPayment;
    }
  }

  Future<void> confirmPayment(String paymentId, String userId) async {
    try {
      // 1. Update status transaksi pembayaran
      await client.from('payments').update({
        'status': 'confirmed',
        'paid_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', paymentId);

      // 2. Langsung jadikan pengguna VIP & Berlangganan
      await client.from('users').update({
        'is_subscribed': true,
        'is_vip': true,
        'subscription_status': 'active',
        'subscription_expires_at': DateTime.now().add(const Duration(days: 30)).toUtc().toIso8601String(),
      }).eq('id', userId);

      debugPrint('[SupabaseRealtimeService] Pembayaran $paymentId berhasil dikonfirmasi untuk User $userId');
    } catch (e) {
      debugPrint('[SupabaseRealtimeService] Error confirming payment: $e');
      rethrow;
    }
  }

  // ==========================================
  // SINKRONISASI OFFLINE QUEUE KE SUPABASE
  // ==========================================

  Future<void> syncOfflineQueue() async {
    final queue = await _cache.getAndClearOfflineQueue();
    if (queue.isEmpty) return;

    debugPrint('[SupabaseRealtimeService] Memproses ${queue.length} antrean aksi offline...');

    for (final item in queue) {
      final type = item['type'] as String?;
      final payload = item['payload'] as Map<String, dynamic>? ?? {};

      try {
        if (type == 'create_article') {
          await client.from('articles').insert(payload);
        } else if (type == 'update_article') {
          final id = payload['id'];
          if (id != null) {
            await client.from('articles').update(payload).eq('id', id);
          }
        } else if (type == 'delete_article') {
          final id = payload['id'];
          if (id != null) {
            await client.from('articles').delete().eq('id', id);
          }
        }
      } catch (e) {
        debugPrint('[SupabaseRealtimeService] Gagal memproses aksi offline $type: $e');
      }
    }
  }
}
