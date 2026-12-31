class TaskReport {
  const TaskReport({
    required this.reportId,
    required this.submittedBy,
    required this.title,
    required this.description,
    required this.location,
    required this.priority,
    required this.status,
    required this.createdAt,
    this.photoStoragePath,
    this.reviewedAt,
    this.rejectionReason,
    this.submitterName,
    this.submitterMunicipalId,
    this.submitterRole,
  });

  final String reportId;
  final String submittedBy;
  final String title;
  final String description;
  final String location;
  final String priority;
  final String status;
  final DateTime createdAt;
  final String? photoStoragePath;
  final DateTime? reviewedAt;
  final String? rejectionReason;
  final String? submitterName;
  final String? submitterMunicipalId;
  final String? submitterRole;

  factory TaskReport.fromJson(Map<String, dynamic> row) {
    final submitter = row['submitter'];
    final submitterRow = submitter is Map
        ? Map<String, dynamic>.from(submitter)
        : const <String, dynamic>{};
    final firstName = _stringValue(submitterRow['first_name']);
    final lastName = _stringValue(submitterRow['last_name']);
    final name = [?firstName, ?lastName].join(' ');

    return TaskReport(
      reportId: _requiredString(row, 'report_id'),
      submittedBy: _requiredString(row, 'submitted_by'),
      title: _requiredString(row, 'title'),
      description: _requiredString(row, 'description'),
      location: _requiredString(row, 'location'),
      priority: _requiredString(row, 'priority').toLowerCase(),
      status: _requiredString(row, 'status').toLowerCase(),
      createdAt: _dateValue(row, 'created_at').toLocal(),
      photoStoragePath: _stringValue(row['photo_storage_path']),
      reviewedAt: _optionalDateValue(row['reviewed_at'])?.toLocal(),
      rejectionReason: _stringValue(row['rejection_reason']),
      submitterName: name.isEmpty ? null : name,
      submitterMunicipalId: _stringValue(submitterRow['municipal_id']),
      submitterRole: _stringValue(submitterRow['role']),
    );
  }
}

String _requiredString(Map<String, dynamic> row, String key) {
  final value = _stringValue(row[key]);
  if (value == null) {
    throw FormatException('Task report is missing $key.');
  }
  return value;
}

DateTime _dateValue(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! String) {
    throw FormatException('Task report has an invalid $key.');
  }
  return DateTime.parse(value);
}

DateTime? _optionalDateValue(Object? value) {
  if (value is! String) return null;
  return DateTime.parse(value);
}

String? _stringValue(Object? value) {
  if (value == null) return null;
  final stringValue = value.toString().trim();
  return stringValue.isEmpty ? null : stringValue;
}
