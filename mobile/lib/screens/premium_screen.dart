import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';
import '../core/config/api_config.dart';
import '../services/auth_session_service.dart';
import '../services/subscription_service.dart';
import '../widgets/app_brand_header.dart';

class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  static const Color navyColor = Color(0xFF0F172A);
  static const Color blueBrand = Color(0xFF135CA8);
  static const Color amberBrand = Color(0xFFF59E0B);

  final List<Map<String, dynamic>> _plans = [
    {
      'id': 'plan_annual',
      'name': 'Paket 1 Tahun Penuh',
      'duration': '365 Hari',
      'price': 129000,
      'price_formatted': 'Rp 129.000',
      'original_price': 'Rp 360.000',
      'badge': 'HARGA TERBAIK • HEMAT 64%',
      'description': 'Akses penuh seluruh edisi koran digital + arsip berita eksklusif 1 tahun penuh.',
      'popular': true,
    },
    {
      'id': 'plan_3months',
      'name': 'Paket 3 Bulan',
      'duration': '90 Hari',
      'price': 65000,
      'price_formatted': 'Rp 65.000',
      'original_price': null,
      'badge': null,
      'description': 'Akses edisi koran digital 3 bulan tanpa batas untuk pengguna aktif.',
      'popular': false,
    },
    {
      'id': 'plan_1month',
      'name': 'Paket 1 Bulan',
      'duration': '30 Hari',
      'price': 25000,
      'price_formatted': 'Rp 25.000',
      'original_price': null,
      'badge': null,
      'description': 'Langganan bulanan fleksibel edisi koran & portal berita digital.',
      'popular': false,
    },
    {
      'id': 'plan_retail',
      'name': 'Beli Eceran 1 Edisi',
      'duration': '1 Edisi',
      'price': 5000,
      'price_formatted': 'Rp 5.000',
      'original_price': null,
      'badge': null,
      'description': 'Akses penuh 8-16 halaman edisi pilihan hari ini tanpa berlangganan rutin.',
      'popular': false,
    },
  ];

  Map<String, dynamic>? _selectedPlan;
  bool _isCheckingOut = false;
  bool _isSubmitting = false;
  String? _checkoutError;
  String _dynamicQrisData = '';
  String? _pendingInvoiceNo;
  String _pendingStatus = ''; // 'pending' | 'paid' | 'rejected'
  Timer? _paymentPollTimer;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  // Timer QRIS 10 menit
  Timer? _countdownTimer;
  int _secondsRemaining = 600;

  static String _crc16Ccitt(String str) {
    int crc = 0xFFFF;
    for (int i = 0; i < str.length; i++) {
      crc ^= (str.codeUnitAt(i) << 8);
      for (int j = 0; j < 8; j++) {
        crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
        crc &= 0xFFFF;
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  static String _buildLocalQrisPayload(int amount) {
    const account = '185-00-0396800-2';
    const merchantName = 'PT WAHANA SEMESTA MAGELAN';
    final amtStr = amount.toString();
    final accInner =
        '0014ID.CO.MANDIRI01${account.length.toString().padLeft(2, '0')}${account}0215ID10200219830490303UMI';
    const sub51 = '0014ID.LINKAJA.WWW01189360091800219830490215ID10200219830490303UMI';
    final payload = '000201010212'
        '26${accInner.length.toString().padLeft(2, '0')}$accInner'
        '51${sub51.length.toString().padLeft(2, '0')}$sub51'
        '520454115303360'
        '54${amtStr.length.toString().padLeft(2, '0')}$amtStr'
        '5802ID'
        '59${merchantName.length.toString().padLeft(2, '0')}$merchantName'
        '6008MAGELANG61055915562110107KORAN256304';
    return '$payload${_crc16Ccitt(payload)}';
  }

  @override
  void initState() {
    super.initState();
    _selectedPlan = _plans.first;
    _dynamicQrisData = _buildLocalQrisPayload((_selectedPlan?['price'] as int?) ?? 129000);
    final user = AuthSessionService.currentUser;
    if (user != null) {
      _nameController.text = user['full_name']?.toString() ?? '';
      _emailController.text = user['email']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _paymentPollTimer?.cancel();
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _fetchDynamicQris(int amount) async {
    setState(() => _dynamicQrisData = _buildLocalQrisPayload(amount));
    try {
      final res = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/qris/generate?amount=$amount&track=1'))
          .timeout(const Duration(seconds: 3));
      if (res.statusCode == 200 && mounted) {
        final json = jsonDecode(res.body);
        final qStr = json['data']?['qris_string']?.toString();
        if (qStr != null && qStr.isNotEmpty) {
          setState(() => _dynamicQrisData = qStr);
        }
      }
    } catch (_) {}
  }

  void _openCheckout(Map<String, dynamic> plan) {
    _paymentPollTimer?.cancel();
    final price = (plan['price'] as int?) ?? 25000;
    setState(() {
      _selectedPlan = plan;
      _isCheckingOut = true;
      _pendingInvoiceNo = null;
      _pendingStatus = '';
      _checkoutError = null;
    });
    _startTimer();
    unawaited(_fetchDynamicQris(price));
  }

  void _startPaymentStatusPolling(String invoiceNo, String email) {
    _paymentPollTimer?.cancel();
    _paymentPollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_checkPendingPaymentStatus(invoiceNo, email));
    });
  }

  Future<void> _checkPendingPaymentStatus(String invoiceNo, String email) async {
    try {
      final res = await http
          .get(
            Uri.parse(
              '${ApiConfig.baseUrl}/payments/status?invoice_no=${Uri.encodeComponent(invoiceNo)}&email=${Uri.encodeComponent(email)}',
            ),
            headers: ApiConfig.headers,
          )
          .timeout(const Duration(seconds: 3));
      if (res.statusCode != 200 || !mounted) return;
      final json = jsonDecode(res.body);
      final d = json['data'] as Map<String, dynamic>? ?? {};
      final status = (d['status'] ?? 'pending').toString();
      final isPaid = d['is_paid'] == true || status == 'paid' || d['is_subscribed'] == true;

      if (isPaid) {
        _paymentPollTimer?.cancel();
        _countdownTimer?.cancel();
        final expStr = d['expires_at']?.toString();
        await SubscriptionService.setVip(
          true,
          expiryDate: expStr != null ? DateTime.tryParse(expStr) : null,
        );
        unawaited(AuthSessionService.syncStatusWithBackend(email));
        if (!mounted) return;
        setState(() => _pendingStatus = 'paid');
      } else if (status == 'rejected') {
        _paymentPollTimer?.cancel();
        if (!mounted) return;
        setState(() => _pendingStatus = 'rejected');
      }
    } catch (_) {}
  }

  void _startTimer() {
    _countdownTimer?.cancel();
    _secondsRemaining = 600;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        timer.cancel();
      }
    });
  }

  String get _formattedTimer {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _processPayment() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();

    if (name.isEmpty || email.isEmpty || !email.contains('@')) {
      setState(() => _checkoutError = 'Harap masukkan nama lengkap dan alamat email yang valid.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _checkoutError = null;
    });

    try {
      final planId = _selectedPlan?['id']?.toString() ?? 'plan_1month';
      final planType = planId == 'plan_annual'
          ? 'annual'
          : (planId == 'plan_3months'
              ? '3month'
              : (planId == 'plan_retail' ? 'retail' : 'monthly'));

      final uri = Uri.parse('${ApiConfig.baseUrl}/subscriptions');
      final response = await http
          .post(
            uri,
            headers: {
              ...ApiConfig.headers,
              if (AuthSessionService.authToken != null)
                'Authorization': 'Bearer ${AuthSessionService.authToken}',
            },
            body: jsonEncode({
              'full_name': name,
              'email': email,
              'plan_id': planId,
              'plan_type': planType,
              'plan_name': _selectedPlan?['name'],
              'amount': _selectedPlan?['price'],
              'account_name': 'PT Wahana Semesta Magelang Digital',
              'bank_name': 'Mandiri Magelang',
              'bank_account': '185-00-0396800-2',
              'payment_method': 'QRIS Mandiri Magelang',
            }),
          )
          .timeout(const Duration(milliseconds: 3500));

      if (!mounted) return;
      final result = jsonDecode(response.body);
      final isRecorded = (response.statusCode == 200 || response.statusCode == 201) &&
          result is Map &&
          result['success'] == true;

      if (!isRecorded) {
        setState(() {
          _isSubmitting = false;
          _checkoutError = (result is Map ? result['message'] : null)?.toString() ??
              'Pengajuan pembayaran gagal dicatat.';
        });
        return;
      }

      final data = result['data'] as Map<String, dynamic>? ?? {};
      final invoiceNo = data['invoice_no']?.toString() ?? 'INV-ME-${DateTime.now().millisecondsSinceEpoch}';
      final isVerifiedNow = data['status'] == 'paid' && data['is_subscribed'] == true;

      if (isVerifiedNow) {
        await SubscriptionService.setVip(true);
        unawaited(AuthSessionService.syncStatusWithBackend(email));
      } else {
        _startPaymentStatusPolling(invoiceNo, email);
      }

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _pendingInvoiceNo = invoiceNo;
        _pendingStatus = isVerifiedNow ? 'paid' : 'pending';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _checkoutError = 'Koneksi pembayaran gagal: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const AppBrandHeader(
        showBackButton: true,
      ),
      body: _pendingInvoiceNo != null
          ? _buildPendingVerificationView()
          : (_isCheckingOut ? _buildCheckoutView() : _buildPlansView()),
    );
  }

  Widget _buildPlansView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Hero Header
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [
              BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4)),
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
                      color: amberBrand,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.workspace_premium, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pilihan Paket Berlangganan',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Akses tanpa batas e-paper dan berita eksklusif',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 16),
                  SizedBox(width: 6),
                  Text('Baca E-Paper Koran Digital & PDF setiap edisi', style: TextStyle(color: Colors.white, fontSize: 11)),
                ],
              ),
              const SizedBox(height: 6),
              const Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 16),
                  SizedBox(width: 6),
                  Text('Bebas akses artikel investigasi & eksklusif Kedu Raya', style: TextStyle(color: Colors.white, fontSize: 11)),
                ],
              ),
              const SizedBox(height: 6),
              const Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 16),
                  SizedBox(width: 6),
                  Text('Maksimal hingga 3 perangkat secara bersamaan', style: TextStyle(color: Colors.white, fontSize: 11)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Daftar Paket
        ..._plans.map((plan) => _buildPlanCard(plan)),
      ],
    );
  }

  Widget _buildPlanCard(Map<String, dynamic> plan) {
    final isPopular = plan['popular'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPopular ? amberBrand : const Color(0xFFE2E8F0),
          width: isPopular ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (plan['badge'] != null) const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      plan['name'],
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: navyColor),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isPopular ? const Color(0xFFFEF3C7) : const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        plan['duration'],
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isPopular ? const Color(0xFFB45309) : blueBrand,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  plan['description'],
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.3),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (plan['original_price'] != null)
                          Text(
                            plan['original_price'],
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        Text(
                          plan['price_formatted'],
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: blueBrand,
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isPopular ? amberBrand : navyColor,
                        foregroundColor: isPopular ? Colors.black : Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                      onPressed: () => _openCheckout(plan),
                      child: Text(
                        isPopular ? 'Pilih Premium' : 'Pilih Paket',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (plan['badge'] != null)
            Positioned(
              top: -10,
              right: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFD97706)]),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1))],
                ),
                child: Text(
                  plan['badge'],
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCheckoutView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Ringkasan Pembayaran
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedPlan?['name'] ?? '',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: navyColor),
                      ),
                      Text(
                        'Masa aktif ${_selectedPlan?['duration']}',
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                  Text(
                    _selectedPlan?['price_formatted'] ?? '',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: blueBrand),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Metode Pembayaran', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('QRIS & Mandiri', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: blueBrand)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // QRIS Box dengan Countdown Timer
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.timer_outlined, color: Colors.red, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    'Selesaikan Pembayaran Dalam: $_formattedTimer',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.red),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: QrImageView(
                    data: _dynamicQrisData.isNotEmpty
                        ? _dynamicQrisData
                        : _buildLocalQrisPayload((_selectedPlan?['price'] as int?) ?? 25000),
                    version: QrVersions.auto,
                    size: 190,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'PT Wahana Semesta Magelang Digital',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: navyColor),
              ),
              const SizedBox(height: 2),
              const Text(
                '185-00-0396800-2 • Mandiri Magelang',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: blueBrand),
              ),
              const SizedBox(height: 4),
              const Text(
                'Dana wajib masuk terlebih dahulu • Premium otomatis terbuka realtime setelah terverifikasi',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Transfer Manual Mandiri Info
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Alternatif Transfer Bank Mandiri:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: navyColor)),
              SizedBox(height: 4),
              Text('No. Rekening: 185-00-0396800-2', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              Text('Atas Nama: PT Wahana Semesta Magelang Digital', style: TextStyle(fontSize: 11, color: Color(0xFF475569))),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Form Nama & Email
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Data Konfirmasi Pelanggan', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: navyColor)),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Nama Lengkap',
                  hintText: 'Contoh: Ahmad Fauzi',
                  prefixIcon: const Icon(Icons.person_outline, size: 20),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Alamat Email',
                  hintText: 'Contoh: ahmad@gmail.com',
                  prefixIcon: const Icon(Icons.email_outlined, size: 20),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_checkoutError != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Text(
              _checkoutError!,
              style: const TextStyle(
                color: Color(0xFFB91C1C),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],

        // Tombol Submit
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: navyColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _isSubmitting ? null : _processPayment,
            child: _isSubmitting
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text('Saya Sudah Bayar • Konfirmasi Premium', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: () {
              _countdownTimer?.cancel();
              setState(() => _isCheckingOut = false);
            },
            child: const Text('Kembali ke Pilihan Paket', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildPendingVerificationView() {
    final isPaid = _pendingStatus == 'paid';
    final isRejected = _pendingStatus == 'rejected';
    final email = _emailController.text.trim();
    final invoiceNo = _pendingInvoiceNo ?? '-';

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: isPaid
                      ? const Color(0xFFDCFCE7)
                      : (isRejected ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7)),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isPaid
                      ? Icons.check_circle_rounded
                      : (isRejected ? Icons.cancel_rounded : Icons.hourglass_top_rounded),
                  size: 38,
                  color: isPaid
                      ? const Color(0xFF16A34A)
                      : (isRejected ? const Color(0xFFDC2626) : const Color(0xFFD97706)),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isPaid
                    ? 'Pembayaran Terverifikasi • Premium Aktif!'
                    : (isRejected ? 'Dana Belum Masuk / Ditolak' : 'Menunggu Verifikasi Dana Masuk'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: navyColor),
              ),
              const SizedBox(height: 8),
              Text(
                isPaid
                    ? 'Dana telah masuk ke PT Wahana Semesta Magelang Digital (185-00-0396800-2 Mandiri Magelang). Seluruh E-Paper & Berita Premium kini terbuka realtime.'
                    : (isRejected
                        ? 'Dana belum ditemukan pada mutasi rekening 185-00-0396800-2 Mandiri Magelang. Akses Premium tetap terkunci.'
                        : 'Sistem mengecek mutasi dana masuk ke PT Wahana Semesta Magelang Digital (185-00-0396800-2 Mandiri Magelang) secara realtime. Begitu dana diterima, akses Premium otomatis terbuka.'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.45),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No. Tagihan: $invoiceNo', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: navyColor)),
                    const SizedBox(height: 4),
                    const Text('Penerima: PT Wahana Semesta Magelang Digital', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    const Text('Rekening: 185-00-0396800-2 (Mandiri Magelang)', style: TextStyle(fontSize: 11.5, color: blueBrand, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('Paket: ${_selectedPlan?['name'] ?? '-'} • ${_selectedPlan?['price_formatted'] ?? '-'}', style: const TextStyle(fontSize: 11.5)),
                    Text('Email: $email', style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569))),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (!isPaid && !isRejected)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: blueBrand,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => _checkPendingPaymentStatus(invoiceNo, email),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Cek Status Dana Sekarang', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: navyColor,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    _paymentPollTimer?.cancel();
                    if (isPaid) {
                      Navigator.of(context).pop(true);
                    } else {
                      setState(() {
                        _pendingInvoiceNo = null;
                        _isCheckingOut = false;
                      });
                    }
                  },
                  child: Text(
                    isPaid ? 'Buka E-Paper Premium Sekarang' : 'Kembali',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
