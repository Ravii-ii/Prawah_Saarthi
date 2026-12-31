import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/task_dashboard_data.dart';
import '../models/user_role.dart';

abstract interface class TaskDashboardService {
  Future<EmployeeProfile> loadEmployeeProfile();

  Future<List<EmployeeTask>> loadAssignedTasks(EmployeeProfile profile);

  Future<TaskRecord> loadTaskDetails(String taskId);
}

class SupabaseTaskDashboardService implements TaskDashboardService {
  SupabaseTaskDashboardService(this._client);

  static const _municipalLoginFunction = 'login-with-municipal-id';
  static const _taskColumns =
      'task_id,title,description,case_id,department,service_type,task_type,'
      'address,latitude,longitude,asset_id,priority,due_at,start_date,due_date,status,'
      'created_by,'
      'assigned_crew_leader_id,assigned_inspector_id,instructions,'
      'task_template_id,template_version,rejection_reason,cancellation_reason,'
      'created_at,updated_at,version,submitted_at,submitted_by,'
      'blocked_reason,blocked_notes,expected_update_date,task_feedback,'
      'inspection_remarks';
  static const _evidenceBucket = 'task-evidence';

  final SupabaseClient _client;

  @override
  Future<EmployeeProfile> loadEmployeeProfile() async {
    final response = await _client.functions.invoke(
      _municipalLoginFunction,
      body: {'action': 'profile'},
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException('Employee profile response is invalid.');
    }

    final profileUserId = _stringValue(data['profile_id']);
    if (profileUserId == null) {
      throw const FormatException('Employee profile response is missing id.');
    }

    final role = UserRole.fromTrustedClaim(_stringValue(data['role']));
    if (role == null) {
      throw const FormatException('Employee profile has no supported role.');
    }

    return EmployeeProfile(
      userId: profileUserId,
      role: role,
      firstName: _stringValue(data['first_name']),
      lastName: _stringValue(data['last_name']),
      municipalId: _stringValue(data['municipal_id']),
      phone: _stringValue(data['phone']),
    );
  }

  @override
  Future<List<EmployeeTask>> loadAssignedTasks(EmployeeProfile profile) async {
    final role = profile.role;
    final assignments = await _client
        .from('task_assignments')
        .select('task_id')
        .eq('user_id', profile.userId)
        .eq('assignment_role', role.assignmentRole);
    final taskIds = assignments
        .map((assignment) => _stringValue(assignment['task_id']))
        .whereType<String>()
        .toSet()
        .toList();

    final taskRecords = taskIds.isEmpty
        ? const <TaskRecord>[]
        : (await _client
                  .from('tasks')
                  .select(_taskColumns)
                  .inFilter('task_id', taskIds)
                  .order('due_date', ascending: true))
              .map(TaskRecord.fromJson)
              .toList();

    final teamDetails = taskRecords.isEmpty
        ? const <String, _TaskTeamDetails>{}
        : await _loadTaskTeamDetails(taskRecords);

    final employeeTasks = [
      for (final task in taskRecords)
        EmployeeTask(
          task: task,
          crewLeaderAssigned:
              teamDetails[task.taskId]?.crewLeaderAssigned ?? false,
          crewLeaderName: teamDetails[task.taskId]?.crewLeaderName,
          inspectorId: teamDetails[task.taskId]?.inspectorId,
          workerNames: teamDetails[task.taskId]?.workerNames ?? const [],
          workerContacts: teamDetails[task.taskId]?.workerContacts ?? const [],
          crewLeaderContact: teamDetails[task.taskId]?.crewLeaderContact,
        ),
    ];

    return employeeTasks;
  }

  Future<Map<String, _TaskTeamDetails>> _loadTaskTeamDetails(
    List<TaskRecord> tasks,
  ) async {
    final response = await _client.functions.invoke(
      _municipalLoginFunction,
      body: {
        'action': 'task_team',
        'task_ids': tasks.map((task) => task.taskId).toList(),
      },
    );
    final data = response.data;
    if (data is! Map || data['teams'] is! List) {
      throw const FormatException('Task team response is invalid.');
    }

    final detailsByTask = <String, _TaskTeamDetails>{};
    for (final item in data['teams'] as List) {
      if (item is! Map) continue;
      final taskId = _stringValue(item['task_id']);
      if (taskId == null) continue;
      final rawWorkerNames = item['worker_names'];
      final rawWorkers = item['workers'];
      final crewLeader = item['crew_leader'];
      detailsByTask[taskId] = _TaskTeamDetails(
        crewLeaderAssigned: item['crew_leader_assigned'] == true,
        crewLeaderName: _stringValue(item['crew_leader_name']),
        inspectorId: _stringValue(item['inspector_id']),
        workerNames: rawWorkerNames is List
            ? rawWorkerNames.whereType<String>().toList()
            : const [],
        workerContacts: rawWorkers is List
            ? rawWorkers
                  .whereType<Map>()
                  .map(
                    (worker) => EmployeeContact(
                      name: _stringValue(worker['name']) ?? 'Field worker',
                      phone: _stringValue(worker['phone']),
                      municipalId: _stringValue(worker['municipal_id']),
                    ),
                  )
                  .toList()
            : const [],
        crewLeaderContact: crewLeader is Map
            ? EmployeeContact(
                name: _stringValue(crewLeader['name']) ?? 'Crew Leader',
                phone: _stringValue(crewLeader['phone']),
                municipalId: _stringValue(crewLeader['municipal_id']),
              )
            : null,
      );
    }
    return detailsByTask;
  }

  @override
  Future<TaskRecord> loadTaskDetails(String taskId) async {
    final task = await _client
        .from('tasks')
        .select(_taskColumns)
        .eq('task_id', taskId)
        .maybeSingle();
    if (task == null) {
      throw StateError('The task is unavailable to the signed-in user.');
    }
    return TaskRecord.fromJson(task);
  }

  Stream<TaskRecord> subscribeToTask(String taskId) {
    return _client
        .from('tasks')
        .stream(primaryKey: ['task_id'])
        .eq('task_id', taskId)
        .map(
          (rows) => rows
              .map(TaskRecord.fromJson)
              .where((task) => task.taskId == taskId)
              .first,
        );
  }

  Future<List<TaskEvidence>> loadTaskEvidence(String taskId) async {
    try {
      final rows = await _client
          .from('task_evidence')
          .select(
            'evidence_id,task_id,image_storage_path,latitude,longitude,captured_at,captured_address,uploaded_by',
          )
          .eq('task_id', taskId)
          .order('captured_at', ascending: true);
      return rows.map(TaskEvidence.fromJson).toList();
    } on PostgrestException {
      return const [];
    }
  }

  Future<List<TaskStatusHistory>> loadTaskStatusHistory(String taskId) async {
    try {
      final rows = await _client
          .from('task_status_history')
          .select(
            'history_id,task_id,previous_status,new_status,changed_by,changed_at,reason,notes',
          )
          .eq('task_id', taskId)
          .order('changed_at', ascending: true);
      return rows.map(TaskStatusHistory.fromJson).toList();
    } on PostgrestException {
      return const [];
    }
  }

  Future<String> getEvidenceSignedUrl(String storagePath) async {
    return _client.storage
        .from(_evidenceBucket)
        .createSignedUrl(storagePath, 3600);
  }

  Future<TaskRecord> transitionTask({
    required String taskId,
    required String action,
    Map<String, Object?>? details,
  }) async {
    final body = <String, Object?>{
      'action': 'task_transition',
      'task_id': taskId,
      'transition': action,
    };
    if (details != null) body['details'] = details;
    final response = await _client.functions.invoke(
      _municipalLoginFunction,
      body: body,
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException('Task transition response is invalid.');
    }
    if (data['task'] is Map) {
      return TaskRecord.fromJson(
        Map<String, dynamic>.from(data['task'] as Map),
      );
    }
    return loadTaskDetails(taskId);
  }

  Future<void> submitTaskWithEvidence({
    required String taskId,
    required List<TaskEvidenceUpload> evidence,
    String? feedback,
  }) async {
    if (evidence.isEmpty || evidence.length > 3) {
      throw ArgumentError('Task completion requires 1 to 3 images.');
    }

    final uploadedEvidence = await _uploadEvidence(taskId, evidence);
    final details = <String, Object?>{'evidence': uploadedEvidence};
    if (feedback != null) details['feedback'] = feedback;
    await transitionTask(taskId: taskId, action: 'submitted', details: details);
  }

  Future<TaskRecord> reviewTaskWithEvidence({
    required String taskId,
    required String action,
    required List<TaskEvidenceUpload> evidence,
    required String remarks,
  }) async {
    if (action != 'rework' && action != 'verified') {
      throw ArgumentError.value(action, 'action', 'Unsupported review action.');
    }
    if (evidence.length > 3) {
      throw ArgumentError('A maximum of 3 inspection images is allowed.');
    }

    return transitionTask(
      taskId: taskId,
      action: action,
      details: {
        'evidence': await _uploadEvidence(taskId, evidence),
        'remarks': remarks.trim(),
      },
    );
  }

  Future<List<Map<String, Object?>>> _uploadEvidence(
    String taskId,
    List<TaskEvidenceUpload> evidence,
  ) async {
    final uploadedEvidence = <Map<String, Object?>>[];
    for (var index = 0; index < evidence.length; index++) {
      final item = evidence[index];
      final safeName = item.fileName.replaceAll(
        RegExp(r'[^A-Za-z0-9_.-]'),
        '_',
      );
      final storagePath =
          '$taskId/${DateTime.now().toUtc().microsecondsSinceEpoch}_${index + 1}_$safeName';
      await _client.storage
          .from(_evidenceBucket)
          .uploadBinary(
            storagePath,
            item.bytes,
            fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
          );
      uploadedEvidence.add({
        'image_storage_path': storagePath,
        'latitude': item.latitude,
        'longitude': item.longitude,
        'captured_at': item.capturedAt,
        'captured_address': item.capturedAddress,
      });
    }

    return uploadedEvidence;
  }
}

class _TaskTeamDetails {
  const _TaskTeamDetails({
    this.crewLeaderAssigned = false,
    this.crewLeaderName,
    this.inspectorId,
    this.workerNames = const [],
    this.workerContacts = const [],
    this.crewLeaderContact,
  });

  final bool crewLeaderAssigned;
  final String? crewLeaderName;
  final String? inspectorId;
  final List<String> workerNames;
  final List<EmployeeContact> workerContacts;
  final EmployeeContact? crewLeaderContact;
}

String? _stringValue(Object? value) {
  if (value == null) return null;
  final stringValue = value.toString().trim();
  return stringValue.isEmpty ? null : stringValue;
}
