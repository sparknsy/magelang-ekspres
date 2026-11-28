class PaymentModel {
  final String id;
  final String invoiceNo;
  final String userId;
  final String userEmail;
  final String userName;
  final int amountIdr;
  final String planName;
  final String paymentMethod;
  final String status;
  final DateTime? paidAt;
  final DateTime? createdAt;

  const PaymentModel({
    required this.id,
    required this.invoiceNo,
    required this.userId,
    required this.userEmail,
    required this.userName,
    this.amountIdr = 25000,
    this.planName = 'Paket 1 Bulan',
    this.paymentMethod = 'QRIS Mandiri Standar Nasional',
    this.status = 'pending',
    this.paidAt,
    this.createdAt,
  });

  bool get isConfirmed => status == 'confirmed' || status == 'paid';
  bool get isPending => status == 'pending';

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      if (val is DateTime) return val;
      return DateTime.tryParse(val.toString());
    }

    return PaymentModel(
      id: (json['id'] ?? '').toString(),
      invoiceNo: (json['invoice_no'] ?? json['invoiceNo'] ?? '').toString(),
      userId: (json['user_id'] ?? json['userId'] ?? '').toString(),
      userEmail: (json['user_email'] ?? json['userEmail'] ?? '').toString(),
      userName: (json['user_name'] ?? json['userName'] ?? '').toString(),
      amountIdr: json['amount_idr'] is num
          ? (json['amount_idr'] as num).toInt()
          : (json['amount'] is num ? (json['amount'] as num).toInt() : 25000),
      planName: (json['plan_name'] ?? json['plan'] ?? 'Paket 1 Bulan').toString(),
      paymentMethod: (json['payment_method'] ?? 'QRIS Mandiri Standar Nasional').toString(),
      status: (json['status'] ?? 'pending').toString(),
      paidAt: parseDate(json['paid_at']),
      createdAt: parseDate(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'invoice_no': invoiceNo,
      'user_id': userId,
      'user_email': userEmail,
      'user_name': userName,
      'amount_idr': amountIdr,
      'plan_name': planName,
      'payment_method': paymentMethod,
      'status': status,
      'paid_at': paidAt?.toIso8601String(),
      'created_at': createdAt?.toIso8601String(),
    };
  }
}
