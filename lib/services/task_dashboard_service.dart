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
      'address,latitude,longitude,asset_id,priority,due_at,due_date,status,'
      'created_by,'
      'assigned_crew_leader_id,assigned_inspector_id,instructions,'
      'task_template_id,template_version,rejection_reason,cancellation_reason,'
      'created_at,updated_at,version';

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
          workerNames: teamDetails[task.taskId]?.workerNames ?? const [],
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
      detailsByTask[taskId] = _TaskTeamDetails(
        crewLeaderAssigned: item['crew_leader_assigned'] == true,
        crewLeaderName: _stringValue(item['crew_leader_name']),
        workerNames: rawWorkerNames is List
            ? rawWorkerNames.whereType<String>().toList()
            : const [],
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
}

class _TaskTeamDetails {
  const _TaskTeamDetails({
    this.crewLeaderAssigned = false,
    this.crewLeaderName,
    this.workerNames = const [],
  });

  final bool crewLeaderAssigned;
  final String? crewLeaderName;
  final List<String> workerNames;
}

String? _stringValue(Object? value) {
  if (value == null) return null;
  final stringValue = value.toString().trim();
  return stringValue.isEmpty ? null : stringValue;
}
