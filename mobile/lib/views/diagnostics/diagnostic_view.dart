import 'package:flutter/material.dart';
import '../../services/diagnostic_service.dart';
import '../../viewmodels/diagnostic_viewmodel.dart';

class DiagnosticView extends StatefulWidget {
  const DiagnosticView({super.key});

  @override
  State<DiagnosticView> createState() => _DiagnosticViewState();
}

class _DiagnosticViewState extends State<DiagnosticView> {
  final DiagnosticViewModel _diagnosticVM = DiagnosticViewModel();

  @override
  void initState() {
    super.initState();
    _diagnosticVM.addListener(_onVMUpdate);
    if (_diagnosticVM.report == null) {
      _diagnosticVM.runDiagnostics();
    }
  }

  void _onVMUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _diagnosticVM.removeListener(_onVMUpdate);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final report = _diagnosticVM.report;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: const Text('Diagnostik & Cek Kesehatan Sistem'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
          IconButton(
            tooltip: 'Uji Ulang Sekarang',
            icon: _diagnosticVM.isRunning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            onPressed: _diagnosticVM.isRunning ? null : () => _diagnosticVM.runDiagnostics(),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Status Header Card
                  Card(
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    color: report != null && report.isOverallHealthy
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFFFBEB),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(
                            report != null && report.isOverallHealthy
                                ? Icons.verified_user_rounded
                                : Icons.warning_amber_rounded,
                            color: report != null && report.isOverallHealthy
                                ? Colors.green.shade700
                                : Colors.amber.shade800,
                            size: 40,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  report != null && report.isOverallHealthy
                                      ? 'Semua Layanan Berfungsi Normal'
                                      : 'Pemeriksaan Diagnostik Diperlukan',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: report != null && report.isOverallHealthy
                                        ? Colors.green.shade900
                                        : Colors.amber.shade900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  report != null
                                      ? 'Total latensi sistem: ${report.totalLatencyMs}ms | Terakhir diperbarui: ${report.timestamp.toLocal().toString().substring(11, 19)}'
                                      : 'Sedang memeriksa konektivitas...',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Diagnostic Items List
                  if (_diagnosticVM.isRunning && report == null)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (report != null) ...[
                    ...report.items.map((item) => _buildItemCard(item)),
                  ],

                  const SizedBox(height: 20),

                  // Manual Retry Button
                  ElevatedButton.icon(
                    onPressed: _diagnosticVM.isRunning ? null : () => _diagnosticVM.runDiagnostics(),
                    icon: const Icon(Icons.bolt_rounded, size: 20),
                    label: Text(
                      _diagnosticVM.isRunning ? 'Sedang Memeriksa...' : 'Jalankan Pengujian Ulang (Superkilat)',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F172A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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

  Widget _buildItemCard(DiagnosticItem item) {
    return Card(
      elevation: 0.5,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: item.isSuccess ? Colors.green.shade200 : Colors.amber.shade300,
        ),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  item.isSuccess ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: item.isSuccess ? Colors.green : Colors.amber.shade700,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: item.isSuccess ? Colors.green.shade50 : Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: item.isSuccess ? Colors.green.shade200 : Colors.amber.shade200,
                    ),
                  ),
                  child: Text(
                    '${item.latencyMs} ms',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: item.isSuccess ? Colors.green.shade800 : Colors.amber.shade800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              item.description,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                item.details,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFF334155),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
