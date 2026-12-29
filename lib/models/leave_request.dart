class LeaveRequest {
  const LeaveRequest({
    required this.id,
    required this.userId,
    required this.startDate,
    required this.endDate,
    required this.totalDays,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.reviewedBy,
    this.reviewedAt,
    this.reviewRemark,
    this.employeeName,
    this.employeeMunicipalId,
    this.employeeRole,
  });

  final String id;
  final String userId;
  final DateTime startDate;
  final DateTime endDate;
  final int totalDays;
  final String reason;
  final String status;
  final DateTime createdAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? reviewRemark;
  final String? employeeName;
  final String? employeeMunicipalId;
  final String? employeeRole;

  factory LeaveRequest.fromJson(Map<String, dynamic> row) {
    final employee = row['employee'];
    final employeeRow = employee is Map
        ? Map<String, dynamic>.from(employee)
        : const <String, dynamic>{};
    final firstName = _stringValue(employeeRow['first_name']);
    final lastName = _stringValue(employeeRow['last_name']);
    final employeeName = [?firstName, ?lastName].join(' ');

    return LeaveRequest(
      id: _requiredString(row, 'id'),
      userId: _requiredString(row, 'user_id'),
      startDate: _dateValue(row, 'start_date'),
      endDate: _dateValue(row, 'end_date'),
      totalDays: _intValue(row, 'total_days'),
      reason: _requiredString(row, 'reason'),
      status: _requiredString(row, 'status').toLowerCase(),
      createdAt: _dateValue(row, 'created_at').toLocal(),
      reviewedBy: _stringValue(row['reviewed_by']),
      reviewedAt: _optionalDateValue(row['reviewed_at'])?.toLocal(),
      reviewRemark: _stringValue(row['review_remark']),
      employeeName: employeeName.isEmpty ? null : employeeName,
      employeeMunicipalId: _stringValue(employeeRow['municipal_id']),
      employeeRole: _stringValue(employeeRow['role']),
    );
  }
}

String _requiredString(Map<String, dynamic> row, String key) {
  final value = _stringValue(row[key]);
  if (value == null) {
    throw FormatException('Leave request is missing $key.');
  }
  return value;
}

DateTime _dateValue(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! String) {
    throw FormatException('Leave request has an invalid $key.');
  }
  return DateTime.parse(value);
}

DateTime? _optionalDateValue(Object? value) {
  if (value is! String) return null;
  return DateTime.parse(value);
}

int _intValue(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  throw FormatException('Leave request has an invalid $key.');
}

String? _stringValue(Object? value) {
  if (value == null) return null;
  final stringValue = value.toString().trim();
  return stringValue.isEmpty ? null : stringValue;
}
