import 'task_dashboard_data.dart';
import 'user_role.dart';

class SupervisorPerson {
  const SupervisorPerson({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.municipalId,
    required this.role,
    required this.access,
    this.phone,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String municipalId;
  final UserRole role;
  final bool access;
  final String? phone;

  String get displayName => [
    firstName,
    lastName,
  ].where((part) => part.trim().isNotEmpty).join(' ').trim();

  factory SupervisorPerson.fromJson(Map<String, dynamic> row) {
    final id = _stringValue(row['id']);
    final role = UserRole.fromTrustedClaim(_stringValue(row['role']));
    if (id == null || role == null) {
      throw const FormatException('Workforce record is invalid.');
    }
    return SupervisorPerson(
      id: id,
      firstName: _stringValue(row['first_name']) ?? '',
      lastName: _stringValue(row['last_name']) ?? '',
      municipalId: _stringValue(row['municipal_id']) ?? '',
      role: role,
      access: row['access'] == true,
      phone: _stringValue(row['phone']),
    );
  }
}

class SupervisorAssignment {
  const SupervisorAssignment({
    required this.taskId,
    required this.userId,
    required this.role,
    this.assignedAt,
  });

  final String taskId;
  final String userId;
  final String role;
  final String? assignedAt;

  factory SupervisorAssignment.fromJson(Map<String, dynamic> row) {
    final taskId = _stringValue(row['task_id']);
    final userId = _stringValue(row['user_id']);
    final role = _stringValue(row['assignment_role']);
    if (taskId == null || userId == null || role == null) {
      throw const FormatException('Task assignment record is invalid.');
    }
    return SupervisorAssignment(
      taskId: taskId,
      userId: userId,
      role: role,
      assignedAt: _stringValue(row['assigned_at']),
    );
  }
}

class SupervisorAssignmentHistory {
  const SupervisorAssignmentHistory({
    required this.historyId,
    required this.assignmentRole,
    this.previousUserId,
    this.newUserId,
    this.changedBy,
    this.changedAt,
  });

  final String historyId;
  final String assignmentRole;
  final String? previousUserId;
  final String? newUserId;
  final String? changedBy;
  final String? changedAt;

  factory SupervisorAssignmentHistory.fromJson(Map<String, dynamic> row) {
    final historyId = _stringValue(row['history_id']);
    final role = _stringValue(row['assignment_role']);
    if (historyId == null || role == null) {
      throw const FormatException('Assignment history record is invalid.');
    }
    return SupervisorAssignmentHistory(
      historyId: historyId,
      assignmentRole: role,
      previousUserId: _stringValue(row['previous_user_id']),
      newUserId: _stringValue(row['new_user_id']),
      changedBy: _stringValue(row['changed_by']),
      changedAt: _stringValue(row['changed_at']),
    );
  }
}

class SupervisorDashboardSnapshot {
  const SupervisorDashboardSnapshot({
    required this.tasks,
    required this.workforce,
    required this.assignments,
  });

  final List<TaskRecord> tasks;
  final List<SupervisorPerson> workforce;
  final List<SupervisorAssignment> assignments;

  Map<String, SupervisorPerson> get peopleById => {
    for (final person in workforce) person.id: person,
  };

  List<SupervisorPerson> peopleFor(String taskId, String role) {
    final ids = assignments
        .where(
          (assignment) =>
              assignment.taskId == taskId && assignment.role == role,
        )
        .map((assignment) => assignment.userId)
        .toSet();
    final people = peopleById;
    return [for (final id in ids) ?people[id]];
  }

  int activeTaskCountFor(String userId) {
    final activeTaskIds = tasks
        .where((task) => !_isFinalStatus(task.status))
        .map((task) => task.taskId)
        .toSet();
    return assignments
        .where(
          (assignment) =>
              assignment.userId == userId &&
              activeTaskIds.contains(assignment.taskId),
        )
        .map((assignment) => assignment.taskId)
        .toSet()
        .length;
  }

  factory SupervisorDashboardSnapshot.fromJson(Map<String, dynamic> json) {
    final rawTasks = json['tasks'];
    final rawWorkforce = json['workforce'];
    final rawAssignments = json['assignments'];
    if (rawTasks is! List || rawWorkforce is! List || rawAssignments is! List) {
      throw const FormatException('Supervisor dashboard response is invalid.');
    }
    return SupervisorDashboardSnapshot(
      tasks: rawTasks
          .whereType<Map>()
          .map((row) => TaskRecord.fromJson(Map<String, dynamic>.from(row)))
          .toList(),
      workforce: rawWorkforce
          .whereType<Map>()
          .map(
            (row) => SupervisorPerson.fromJson(Map<String, dynamic>.from(row)),
          )
          .toList(),
      assignments: rawAssignments
          .whereType<Map>()
          .map(
            (row) =>
                SupervisorAssignment.fromJson(Map<String, dynamic>.from(row)),
          )
          .toList(),
    );
  }
}

class SupervisorTaskDetails {
  const SupervisorTaskDetails({
    required this.task,
    required this.assignments,
    required this.assignmentHistory,
    required this.statusHistory,
    required this.evidence,
    required this.people,
  });

  final TaskRecord task;
  final List<SupervisorAssignment> assignments;
  final List<SupervisorAssignmentHistory> assignmentHistory;
  final List<TaskStatusHistory> statusHistory;
  final List<TaskEvidence> evidence;
  final List<SupervisorPerson> people;

  factory SupervisorTaskDetails.fromJson(Map<String, dynamic> json) {
    final task = json['task'];
    if (task is! Map) {
      throw const FormatException('Supervisor task response is invalid.');
    }
    return SupervisorTaskDetails(
      task: TaskRecord.fromJson(Map<String, dynamic>.from(task)),
      assignments: _parseRows(
        json['assignments'],
        SupervisorAssignment.fromJson,
      ),
      assignmentHistory: _parseRows(
        json['assignment_history'],
        SupervisorAssignmentHistory.fromJson,
      ),
      statusHistory: _parseRows(
        json['status_history'],
        TaskStatusHistory.fromJson,
      ),
      evidence: _parseRows(json['evidence'], TaskEvidence.fromJson),
      people: _parseRows(json['people'], SupervisorPerson.fromJson),
    );
  }
}

List<T> _parseRows<T>(Object? value, T Function(Map<String, dynamic>) parse) {
  if (value is! List) {
    throw const FormatException('Supervisor task data is invalid.');
  }
  return value
      .whereType<Map>()
      .map((row) => parse(Map<String, dynamic>.from(row)))
      .toList();
}

bool _isFinalStatus(String? status) => const {
  'completed',
  'verified',
  'closed',
  'cancelled',
}.contains(_normalize(status));

String _normalize(String? value) =>
    (value ?? '').trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

String? _stringValue(Object? value) {
  if (value == null) return null;
  final stringValue = value.toString().trim();
  return stringValue.isEmpty ? null : stringValue;
}
