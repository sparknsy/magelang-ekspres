import 'package:flutter/foundation.dart';
import '../services/diagnostic_service.dart';

class DiagnosticViewModel extends ChangeNotifier {
  final DiagnosticService _diagnosticService = DiagnosticService();

  DiagnosticReport? get report => _diagnosticService.latestReportNotifier.value;

  bool _isRunning = false;
  bool get isRunning => _isRunning;

  DiagnosticViewModel() {
    _diagnosticService.latestReportNotifier.addListener(_onReportChanged);
  }

  void _onReportChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _diagnosticService.latestReportNotifier.removeListener(_onReportChanged);
    super.dispose();
  }

  Future<void> runDiagnostics() async {
    _isRunning = true;
    notifyListeners();
    try {
      await _diagnosticService.runFullDiagnostic();
    } finally {
      _isRunning = false;
      notifyListeners();
    }
  }
}
