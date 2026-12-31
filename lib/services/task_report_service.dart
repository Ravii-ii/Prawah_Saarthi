import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/task_dashboard_data.dart';
import '../models/task_report.dart';

abstract interface class TaskReportService {
  Stream<List<TaskReport>> watchMyReports(String userId);

  Future<TaskReport> loadMyReport({
    required String userId,
    required String reportId,
  });

  Future<TaskReport> submitReport({
    required String userId,
    required String title,
    required String description,
    required String location,
    required String priority,
    Uint8List? photoBytes,
  });

  Future<List<TaskReport>> loadSupervisorReports();

  Future<TaskReport> rejectReport({
    required String reportId,
    required String reason,
  });

  Future<TaskRecord> acceptReport({
    required String reportId,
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

  Future<String> createPhotoSignedUrl(String storagePath);
}

class SupabaseTaskReportService implements TaskReportService {
  SupabaseTaskReportService(this._client);

  static const _functionName = 'login-with-municipal-id';
  static const _photoBucket = 'task-reports';

  final SupabaseClient _client;

  @override
  Stream<List<TaskReport>> watchMyReports(String userId) {
    return _client
        .from('task_reports')
        .stream(primaryKey: ['report_id'])
        .eq('submitted_by', userId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(TaskReport.fromJson).toList(growable: false));
  }

  @override
  Future<TaskReport> loadMyReport({
    required String userId,
    required String reportId,
  }) async {
    final row = await _client
        .from('task_reports')
        .select()
        .eq('submitted_by', userId)
        .eq('report_id', reportId)
        .single();
    return TaskReport.fromJson(row);
  }

  @override
  Future<TaskReport> submitReport({
    required String userId,
    required String title,
    required String description,
    required String location,
    required String priority,
    Uint8List? photoBytes,
  }) async {
    String? photoPath;
    if (photoBytes != null) {
      if (userId.isEmpty) {
        throw StateError('The signed-in employee profile is unavailable.');
      }
      final uniqueName =
          '${DateTime.now().toUtc().microsecondsSinceEpoch}_'
          '${Random.secure().nextInt(0x7fffffff).toRadixString(16)}.jpg';
      photoPath = '$userId/$uniqueName';
      await _client.storage
          .from(_photoBucket)
          .uploadBinary(
            photoPath,
            photoBytes,
            fileOptions: const FileOptions(
              cacheControl: '3600',
              contentType: 'image/jpeg',
              upsert: false,
            ),
          );
    }

    try {
      final response = await _client.functions.invoke(
        _functionName,
        body: {
          'action': 'submit_task_report',
          'title': title,
          'description': description,
          'location': location,
          'priority': priority,
          'photo_storage_path': photoPath,
        },
      );
      final data = response.data;
      if (data is! Map || data['report'] is! Map) {
        throw const FormatException('Task report response is invalid.');
      }
      return TaskReport.fromJson(
        Map<String, dynamic>.from(data['report'] as Map),
      );
    } on Exception {
      if (photoPath != null) {
        try {
          await _client.storage.from(_photoBucket).remove([photoPath]);
        } on Exception catch (error, stackTrace) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'task report photo cleanup',
            ),
          );
        }
      }
      rethrow;
    }
  }

  @override
  Future<List<TaskReport>> loadSupervisorReports() async {
    final response = await _client.functions.invoke(
      _functionName,
      body: const {'action': 'supervisor_task_reports'},
    );
    final data = response.data;
    if (data is! Map || data['reports'] is! List) {
      throw const FormatException('Task report response is invalid.');
    }
    return (data['reports'] as List)
        .whereType<Map>()
        .map((row) => TaskReport.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  @override
  Future<TaskReport> rejectReport({
    required String reportId,
    required String reason,
  }) async {
    final response = await _client.functions.invoke(
      _functionName,
      body: {
        'action': 'supervisor_review_task_report',
        'report_id': reportId,
        'decision': 'rejected',
        'rejection_reason': reason,
      },
    );
    return _reportFromReviewResponse(response.data);
  }

  @override
  Future<TaskRecord> acceptReport({
    required String reportId,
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
        'action': 'supervisor_review_task_report',
        'report_id': reportId,
        'decision': 'accepted',
        'title': title,
        'department': department,
        'task_type': taskType,
        'address': address,
        'description': description,
        'priority': priority,
        'start_date': startDate,
        'due_date': dueDate,
        'instructions': instructions,
      },
    );
    final data = response.data;
    if (data is! Map || data['task'] is! Map) {
      throw const FormatException('Accepted report task response is invalid.');
    }
    return TaskRecord.fromJson(Map<String, dynamic>.from(data['task'] as Map));
  }

  @override
  Future<String> createPhotoSignedUrl(String storagePath) {
    return _client.storage
        .from(_photoBucket)
        .createSignedUrl(storagePath, 3600);
  }

  TaskReport _reportFromReviewResponse(Object? value) {
    if (value is! Map || value['report'] is! Map) {
      throw const FormatException('Reviewed task report response is invalid.');
    }
    return TaskReport.fromJson(
      Map<String, dynamic>.from(value['report'] as Map),
    );
  }
}
