import 'user_role.dart';

class EmployeeProfile {
  const EmployeeProfile({
    required this.userId,
    required this.role,
    required this.firstName,
    required this.lastName,
  });

  final String userId;
  final UserRole role;
  final String? firstName;
  final String? lastName;

  String? get displayName {
    final name = [firstName, lastName]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join(' ');
    return name.isEmpty ? null : name;
  }
}

class TaskRecord {
  const TaskRecord({
    required this.taskId,
    this.title,
    this.description,
    this.caseId,
    this.department,
    this.serviceType,
    this.taskType,
    this.address,
    this.latitude,
    this.longitude,
    this.assetId,
    this.priority,
    this.dueAt,
    this.dueDate,
    this.status,
    this.createdBy,
    this.assignedCrewLeaderId,
    this.assignedInspectorId,
    this.instructions,
    this.taskTemplateId,
    this.templateVersion,
    this.rejectionReason,
    this.cancellationReason,
    this.createdAt,
    this.updatedAt,
    this.version,
  });

  final String taskId;
  final String? title;
  final String? description;
  final String? caseId;
  final String? department;
  final String? serviceType;
  final String? taskType;
  final String? address;
  final String? latitude;
  final String? longitude;
  final String? assetId;
  final String? priority;
  final String? dueAt;
  final String? dueDate;
  final String? status;
  final String? createdBy;
  final String? assignedCrewLeaderId;
  final String? assignedInspectorId;
  final String? instructions;
  final String? taskTemplateId;
  final String? templateVersion;
  final String? rejectionReason;
  final String? cancellationReason;
  final String? createdAt;
  final String? updatedAt;
  final String? version;

  factory TaskRecord.fromJson(Map<String, dynamic> row) {
    final taskId = _stringValue(row['task_id']);
    if (taskId == null) {
      throw const FormatException('Task record is missing task_id.');
    }

    return TaskRecord(
      taskId: taskId,
      title: _stringValue(row['title']),
      description: _stringValue(row['description']),
      caseId: _stringValue(row['case_id']),
      department: _stringValue(row['department']),
      serviceType: _stringValue(row['service_type']),
      taskType: _stringValue(row['task_type']),
      address: _stringValue(row['address']),
      latitude: _stringValue(row['latitude']),
      longitude: _stringValue(row['longitude']),
      assetId: _stringValue(row['asset_id']),
      priority: _stringValue(row['priority']),
      dueAt: _stringValue(row['due_at']),
      dueDate: _stringValue(row['due_date']),
      status: _stringValue(row['status']),
      createdBy: _stringValue(row['created_by']),
      assignedCrewLeaderId: _stringValue(row['assigned_crew_leader_id']),
      assignedInspectorId: _stringValue(row['assigned_inspector_id']),
      instructions: _stringValue(row['instructions']),
      taskTemplateId: _stringValue(row['task_template_id']),
      templateVersion: _stringValue(row['template_version']),
      rejectionReason: _stringValue(row['rejection_reason']),
      cancellationReason: _stringValue(row['cancellation_reason']),
      createdAt: _stringValue(row['created_at']),
      updatedAt: _stringValue(row['updated_at']),
      version: _stringValue(row['version']),
    );
  }
}

class EmployeeTask {
  const EmployeeTask({
    required this.task,
    required this.crewLeaderName,
    required this.crewLeaderAssigned,
    required this.workerNames,
  });

  final TaskRecord task;
  final String? crewLeaderName;
  final bool crewLeaderAssigned;
  final List<String> workerNames;
}

class EmployeeDashboardData {
  const EmployeeDashboardData({
    required this.role,
    required this.firstName,
    required this.lastName,
    required this.tasks,
  });

  final UserRole role;
  final String? firstName;
  final String? lastName;
  final List<EmployeeTask> tasks;

  String? get displayName {
    final name = [firstName, lastName]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join(' ');
    return name.isEmpty ? null : name;
  }

  int get assignedCount => tasks.length;

  int get completedCount =>
      tasks.where((entry) => _isCompleted(entry.task.status)).length;

  int get pendingCount => tasks
      .where((entry) => !_isCompleted(entry.task.status))
      .where((entry) => !_isCancelled(entry.task.status))
      .length;

  static bool _isCompleted(String? status) {
    final normalized = _normalizeStatus(status);
    return normalized == 'completed' || normalized == 'verified';
  }

  static bool _isCancelled(String? status) =>
      _normalizeStatus(status) == 'cancelled';

  static String _normalizeStatus(String? status) =>
      (status ?? '').trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
}

String? _stringValue(Object? value) {
  if (value == null) return null;
  final stringValue = value.toString().trim();
  return stringValue.isEmpty ? null : stringValue;
}
