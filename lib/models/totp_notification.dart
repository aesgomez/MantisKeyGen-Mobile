class TOTPNotification {
  final int id;
  final int operatorId;
  final String workOrderNumber;
  final String totpCode;
  final int? deviceId;
  final DateTime expiresAt;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;

  TOTPNotification({
    required this.id,
    required this.operatorId,
    required this.workOrderNumber,
    required this.totpCode,
    this.deviceId,
    required this.expiresAt,
    required this.isRead,
    this.readAt,
    required this.createdAt,
  });

  factory TOTPNotification.fromJson(Map<String, dynamic> json) {
    return TOTPNotification(
      id: json['id'] as int,
      operatorId: json['operator_id'] as int,
      workOrderNumber: json['work_order_number'] as String,
      totpCode: json['totp_code'] as String,
      deviceId: json['device_id'] as int?,
      expiresAt: DateTime.parse(json['expires_at'] as String),
      isRead: json['is_read'] as bool? ?? false,
      readAt: json['read_at'] != null ? DateTime.parse(json['read_at'] as String) : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  // Para debugging
  @override
  String toString() {
    return 'TOTPNotification{id: $id, workOrder: $workOrderNumber, code: $totpCode, expiresAt: $expiresAt}';
  }
}