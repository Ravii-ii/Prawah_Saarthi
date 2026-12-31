import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_notification.dart';

abstract interface class NotificationService {
  Stream<List<AppNotification>> watchNotifications(String recipientId);

  Future<void> markAllRead(String recipientId);
}

class SupabaseNotificationService implements NotificationService {
  SupabaseNotificationService(this._client);

  final SupabaseClient _client;

  @override
  Stream<List<AppNotification>> watchNotifications(String recipientId) {
    return _client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', recipientId)
        .order('created_at', ascending: false)
        .map(
          (rows) => rows.map(AppNotification.fromJson).toList(growable: false),
        );
  }

  @override
  Future<void> markAllRead(String recipientId) async {
    await _client
        .from('notifications')
        .update({
          'is_read': true,
          'read_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('recipient_id', recipientId)
        .eq('is_read', false);
  }
}
