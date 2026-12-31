import 'dart:typed_data';

import 'user_role.dart';

class EmployeeProfile {
  const EmployeeProfile({
    required this.userId,
    required this.role,
    required this.firstName,
    required this.lastName,
    this.municipalId,
    this.phone,
  });

  final String userId;
  final UserRole role;
  final String? firstName;
  final String? lastName;
  final String? municipalId;
  final String? phone;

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
    this.startDate,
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
    this.submittedAt,
    this.submittedBy,
    this.blockedReason,
    this.blockedNotes,
    this.expectedUpdateDate,
    this.taskFeedback,
    this.inspectionRemarks,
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
  final String? startDate;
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
  final String? submittedAt;
  final String? submittedBy;
  final String? blockedReason;
  final String? blockedNotes;
  final String? expectedUpdateDate;
  final String? taskFeedback;
  final String? inspectionRemarks;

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
      startDate: _stringValue(row['start_date']),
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
      submittedAt: _stringValue(row['submitted_at']),
      submittedBy: _stringValue(row['submitted_by']),
      blockedReason: _stringValue(row['blocked_reason']),
      blockedNotes: _stringValue(row['blocked_notes']),
      expectedUpdateDate: _stringValue(row['expected_update_date']),
      taskFeedback: _stringValue(row['task_feedback']),
      inspectionRemarks: _stringValue(row['inspection_remarks']),
    );
  }
}

class TaskEvidenceUpload {
  const TaskEvidenceUpload({
    required this.bytes,
    required this.fileName,
    required this.latitude,
    required this.longitude,
    required this.capturedAt,
    required this.capturedAddress,
  });

  final Uint8List bytes;
  final String fileName;
  final double latitude;
  final double longitude;
  final String capturedAt;
  final String capturedAddress;
}

class TaskEvidence {
  const TaskEvidence({
    required this.evidenceId,
    required this.taskId,
    required this.imageStoragePath,
    this.latitude,
    this.longitude,
    this.capturedAt,
    this.capturedAddress,
    this.uploadedBy,
  });

  final String evidenceId;
  final String taskId;
  final String imageStoragePath;
  final String? latitude;
  final String? longitude;
  final String? capturedAt;
  final String? capturedAddress;
  final String? uploadedBy;

  factory TaskEvidence.fromJson(Map<String, dynamic> row) {
    final evidenceId =
        _stringValue(row['evidence_id']) ??
        _stringValue(row['id']) ??
        _stringValue(row['image_storage_path']) ??
        '';
    final taskId = _stringValue(row['task_id']) ?? '';
    final imageStoragePath =
        _stringValue(row['image_storage_path']) ??
        _stringValue(row['storage_path']) ??
        '';
    if (taskId.isEmpty || imageStoragePath.isEmpty) {
      throw const FormatException('Task evidence row is incomplete.');
    }
    return TaskEvidence(
      evidenceId: evidenceId,
      taskId: taskId,
      imageStoragePath: imageStoragePath,
      latitude: _stringValue(row['latitude']),
      longitude: _stringValue(row['longitude']),
      capturedAt: _stringValue(row['captured_at']),
      capturedAddress: _stringValue(row['captured_address']),
      uploadedBy: _stringValue(row['uploaded_by']),
    );
  }
}

class TaskStatusHistory {
  const TaskStatusHistory({
    required this.historyId,
    required this.taskId,
    this.previousStatus,
    this.newStatus,
    this.changedBy,
    this.changedAt,
    this.reason,
    this.notes,
  });

  final String historyId;
  final String taskId;
  final String? previousStatus;
  final String? newStatus;
  final String? changedBy;
  final String? changedAt;
  final String? reason;
  final String? notes;

  factory TaskStatusHistory.fromJson(Map<String, dynamic> row) {
    final taskId = _stringValue(row['task_id']) ?? '';
    final historyId =
        _stringValue(row['history_id']) ?? _stringValue(row['id']) ?? '';
    return TaskStatusHistory(
      historyId: historyId,
      taskId: taskId,
      previousStatus: _stringValue(row['previous_status']),
      newStatus: _stringValue(row['new_status']) ?? _stringValue(row['status']),
      changedBy:
          _stringValue(row['changed_by']) ?? _stringValue(row['performed_by']),
      changedAt:
          _stringValue(row['changed_at']) ?? _stringValue(row['created_at']),
      reason: _stringValue(row['reason']),
      notes: _stringValue(row['notes']),
    );
  }
}

class EmployeeTask {
  const EmployeeTask({
    required this.task,
    required this.crewLeaderName,
    required this.crewLeaderAssigned,
    required this.workerNames,
    this.inspectorId,
    this.workerContacts = const [],
    this.crewLeaderContact,
  });

  final TaskRecord task;
  final String? crewLeaderName;
  final bool crewLeaderAssigned;
  final List<String> workerNames;
  final String? inspectorId;
  final List<EmployeeContact> workerContacts;
  final EmployeeContact? crewLeaderContact;
}

class EmployeeContact {
  const EmployeeContact({required this.name, this.phone, this.municipalId});

  final String name;
  final String? phone;
  final String? municipalId;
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
