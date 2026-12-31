import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/leave_request.dart';

abstract interface class LeaveRequestService {
  Stream<List<LeaveRequest>> watchMyRequests(String userId);

  Stream<void> watchSupervisorChanges();

  Future<LeaveRequest> submitRequest({
    required String userId,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
  });

  Future<LeaveRequest> loadMyRequest({
    required String userId,
    required String requestId,
  });

  Future<List<LeaveRequest>> loadSupervisorRequests();

  Future<void> reviewRequest({
    required String requestId,
    required String status,
    String? reviewRemark,
  });
}

class SupabaseLeaveRequestService implements LeaveRequestService {
  SupabaseLeaveRequestService(this._client);

  static const _functionName = 'login-with-municipal-id';

  final SupabaseClient _client;

  @override
  Stream<List<LeaveRequest>> watchMyRequests(String userId) {
    return _client
        .from('leave_requests')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(LeaveRequest.fromJson).toList(growable: false));
  }

  @override
  Stream<void> watchSupervisorChanges() {
    return _client
        .from('leave_requests')
        .stream(primaryKey: ['id'])
        .map((_) {});
  }

  @override
  Future<LeaveRequest> submitRequest({
    required String userId,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
  }) async {
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    final totalDays = end.difference(start).inDays + 1;
    final row = await _client
        .from('leave_requests')
        .insert({
          'user_id': userId,
          'start_date': _isoDate(start),
          'end_date': _isoDate(end),
          'total_days': totalDays,
          'reason': reason.trim(),
        })
        .select()
        .single();
    return LeaveRequest.fromJson(row);
  }

  @override
  Future<LeaveRequest> loadMyRequest({
    required String userId,
    required String requestId,
  }) async {
    final row = await _client
        .from('leave_requests')
        .select()
        .eq('user_id', userId)
        .eq('id', requestId)
        .single();
    return LeaveRequest.fromJson(row);
  }

  @override
  Future<List<LeaveRequest>> loadSupervisorRequests() async {
    final response = await _client.functions.invoke(
      _functionName,
      body: const {'action': 'supervisor_leave_requests'},
    );
    final data = response.data;
    if (data is! Map || data['requests'] is! List) {
      throw const FormatException('Leave request response is invalid.');
    }
    return (data['requests'] as List)
        .whereType<Map>()
        .map((row) => LeaveRequest.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  @override
  Future<void> reviewRequest({
    required String requestId,
    required String status,
    String? reviewRemark,
  }) async {
    await _client.functions.invoke(
      _functionName,
      body: {
        'action': 'supervisor_review_leave_request',
        'request_id': requestId,
        'status': status,
        'review_remark': reviewRemark,
      },
    );
  }
}

String _isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
