import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/config/supabase_config.dart';
import '../../models/payment_model.dart';
import '../../models/user_model.dart';
import '../../services/supabase_realtime_service.dart';

class SubscriptionWidget extends StatefulWidget {
  final UserModel user;

  const SubscriptionWidget({super.key, required this.user});

  @override
  State<SubscriptionWidget> createState() => _SubscriptionWidgetState();
}

class _SubscriptionWidgetState extends State<SubscriptionWidget> {
  final SupabaseRealtimeService _realtimeService = SupabaseRealtimeService();
  PaymentModel? _activePayment;
  bool _isCreating = false;
  bool _isConfirming = false;

  void _createOrder() async {
    setState(() => _isCreating = true);
    try {
      final payment = await _realtimeService.createPaymentOrder(
        user: widget.user,
        amount: SupabaseConfig.subscriptionPrice,
        planName: 'Paket VIP 1 Bulan',
      );
      if (mounted) {
        setState(() => _activePayment = payment);
      }
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  void _confirmPayment() async {
    if (_activePayment == null) return;
    setState(() => _isConfirming = true);
    try {
      await _realtimeService.confirmPayment(_activePayment!.id, widget.user.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pembayaran berhasil dikonfirmasi! Akun Anda kini berstatus VIP Aktif.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isConfirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVip = widget.user.hasVipAccess;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status Aktif Banner
              if (isVip)
                Container(
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade300),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.verified_rounded, color: Colors.green, size: 28),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Status Langganan VIP Aktif',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.green),
                            ),
                            Text(
                              'Anda memiliki akses tanpa batas ke seluruh edisi koran digital dan artikel eksklusif.',
                              style: TextStyle(fontSize: 12, color: Color(0xFF065F46)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // Card Paket Langganan
              Card(
                elevation: 3,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Paket VIP 1 Bulan',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Paling Populer',
                              style: TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.bold, fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Rp25.000 / 30 Hari',
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 12),
                      _buildBenefitItem('Akses seluruh arsip edisi koran digital (E-Paper)'),
                      _buildBenefitItem('Bebas membaca seluruh liputan mendalam & investigasi'),
                      _buildBenefitItem('Dukungan baca offline tersinkronisasi realtime'),
                      _buildBenefitItem('Akses akun hingga 2 perangkat aktif bersamaan'),
                      const SizedBox(height: 24),

                      if (_activePayment == null) ...[
                        ElevatedButton(
                          onPressed: _isCreating ? null : _createOrder,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F172A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: _isCreating
                              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Buat Pesanan & Bayar QRIS', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ] else ...[
                        _buildQrSection(_activePayment!),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),
              // Merchant Info
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Informasi Rekening Resmi:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    SizedBox(height: 6),
                    Text('Merchant: ${SupabaseConfig.qrisMerchant}', style: TextStyle(fontSize: 12)),
                    Text('Bank: ${SupabaseConfig.qrisBankName} (${SupabaseConfig.qrisBankAccount})', style: TextStyle(fontSize: 12)),
                    Text('Layanan Pelanggan: ${SupabaseConfig.phone}', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBenefitItem(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFF334155)))),
        ],
      ),
    );
  }

  Widget _buildQrSection(PaymentModel payment) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            children: [
              Text(
                'Nomor Invoice: ${payment.invoiceNo}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 12),
              QrImageView(
                data: '00020101021226580016ID.CO.MANDIRI.WWW011893600018500039680025204581253033605802ID5929PT WAHANA SEMESTA MAGELANG6008MAGELANG61055915562070703A016304${payment.invoiceNo}',
                version: QrVersions.auto,
                size: 200,
              ),
              const SizedBox(height: 8),
              const Text(
                'Pindai QRIS di atas dengan aplikasi m-Banking atau e-Wallet apa pun (BCA, Mandiri, BRI, GoPay, OVO, Dana).',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _isConfirming ? null : _confirmPayment,
          icon: const Icon(Icons.check_rounded),
          label: Text(_isConfirming ? 'Memverifikasi...' : 'Saya Sudah Bayar (Konfirmasi Realtime)'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF16A34A),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }
}

