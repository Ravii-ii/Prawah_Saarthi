import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/supervisor_dashboard_data.dart';
import '../models/task_dashboard_data.dart';

abstract interface class SupervisorDashboardService {
  Future<SupervisorDashboardSnapshot> loadDashboard();

  Future<SupervisorTaskDetails> loadTaskDetails(String taskId);

  Future<TaskRecord> createTask({
    required String title,
    required String department,
    required String taskType,
    required String address,
    required String priority,
    required String startDate,
    required String dueDate,
    String? description,
    String? instructions,
  });

  Future<void> saveAssignments({
    required String taskId,
    required List<String> workerIds,
    required String? crewLeaderId,
    required String? inspectorId,
  });

  Future<String> createEvidenceSignedUrl(String storagePath);
}

class SupabaseSupervisorDashboardService implements SupervisorDashboardService {
  SupabaseSupervisorDashboardService(this._client);

  static const _functionName = 'login-with-municipal-id';
  static const _evidenceBucket = 'task-evidence';

  final SupabaseClient _client;

  @override
  Future<SupervisorDashboardSnapshot> loadDashboard() async {
    final response = await _client.functions.invoke(
      _functionName,
      body: const {'action': 'supervisor_dashboard'},
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException('Supervisor dashboard response is invalid.');
    }
    return SupervisorDashboardSnapshot.fromJson(
      Map<String, dynamic>.from(data),
    );
  }

  @override
  Future<SupervisorTaskDetails> loadTaskDetails(String taskId) async {
    final response = await _client.functions.invoke(
      _functionName,
      body: {'action': 'supervisor_task_details', 'task_id': taskId},
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException('Supervisor task response is invalid.');
    }
    return SupervisorTaskDetails.fromJson(Map<String, dynamic>.from(data));
  }

  @override
  Future<TaskRecord> createTask({
    required String title,
    required String department,
    required String taskType,
    required String address,
    required String priority,
    required String startDate,
    required String dueDate,
    String? description,
    String? instructions,
  }) async {
    final response = await _client.functions.invoke(
      _functionName,
      body: {
        'action': 'supervisor_create_task',
        'title': title,
        'department': department,
        'task_type': taskType,
        'address': address,
        'priority': priority,
        'description': description,
        'start_date': startDate,
        'due_date': dueDate,
        'instructions': instructions,
      },
    );
    final data = response.data;
    if (data is! Map || data['task'] is! Map) {
      throw const FormatException('Created task response is invalid.');
    }
    return TaskRecord.fromJson(Map<String, dynamic>.from(data['task'] as Map));
  }

  @override
  Future<void> saveAssignments({
    required String taskId,
    required List<String> workerIds,
    required String? crewLeaderId,
    required String? inspectorId,
  }) async {
    await _client.functions.invoke(
      _functionName,
      body: {
        'action': 'supervisor_save_assignments',
        'task_id': taskId,
        'worker_ids': workerIds,
        'crew_leader_id': crewLeaderId,
        'inspector_id': inspectorId,
      },
    );
  }

  @override
  Future<String> createEvidenceSignedUrl(String storagePath) {
    return _client.storage
        .from(_evidenceBucket)
        .createSignedUrl(storagePath, 3600);
  }
}
