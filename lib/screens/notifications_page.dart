import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/leave_request.dart';
import '../services/notification_service.dart';
import '../widgets/prawah_navigation.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    required this.recipientId,
    required this.service,
    required this.accentColor,
    this.navigationDrawer,
  });

  final String recipientId;
  final NotificationService service;
  final Color accentColor;
  final Widget? navigationDrawer;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  StreamSubscription<List<AppNotification>>? _subscription;
  List<AppNotification> _notifications = const [];
  String? _errorMessage;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _subscription = widget.service
        .watchNotifications(widget.recipientId)
        .listen(
          (notifications) {
            if (!mounted) return;
            setState(() {
              _notifications = notifications;
              _isLoading = false;
              _errorMessage = null;
            });
          },
          onError: (Object error, StackTrace stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'notifications',
              ),
            );
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _errorMessage = 'Unable to load notifications.';
            });
          },
        );
    unawaited(_markAllRead());
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  Future<void> _markAllRead() async {
    try {
      await widget.service.markAllRead(widget.recipientId);
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'mark notifications read',
        ),
      );
      if (!mounted) return;
      setState(() => _errorMessage = 'Unable to update notifications.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        floating: true,
        onBackPressed: () => Navigator.of(context).maybePop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.navigationDrawer,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Notifications',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: const Color(0xFF173B4A),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  )
                : _notifications.isEmpty
                ? const Center(child: Text('No notifications yet'))
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _notifications.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final notification = _notifications[index];
                      return Card(
                        margin: EdgeInsets.zero,
                        color: Colors.white,
                        child: InkWell(
                          key: Key('notification-${notification.id}'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => Navigator.of(context).pop(notification),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  _notificationIcon(notification.type),
                                  color: widget.accentColor,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        notification.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(notification.message),
                                      const SizedBox(height: 8),
                                      Text(
                                        _formatCreatedAt(
                                          context,
                                          notification.createdAt,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: const Color(0xFF71808A),
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

IconData _notificationIcon(String type) => switch (type) {
  'task_assigned' => Icons.assignment_add,
  'task_overdue' => Icons.warning_amber_outlined,
  'leave_approved' || 'leave_rejected' => Icons.event_available_outlined,
  'report_accepted' || 'report_rejected' => Icons.feedback_outlined,
  _ => Icons.assignment_outlined,
};

String _formatCreatedAt(BuildContext context, DateTime dateTime) {
  final localizations = MaterialLocalizations.of(context);
  final time = localizations.formatTimeOfDay(TimeOfDay.fromDateTime(dateTime));
  return '${localizations.formatShortDate(dateTime)} · $time';
}

class EmployeeLeaveNotificationDetailsPage extends StatefulWidget {
  const EmployeeLeaveNotificationDetailsPage({
    super.key,
    required this.request,
    this.navigationDrawer,
  });

  final LeaveRequest request;
  final Widget? navigationDrawer;

  @override
  State<EmployeeLeaveNotificationDetailsPage> createState() =>
      _EmployeeLeaveNotificationDetailsPageState();
}

class _EmployeeLeaveNotificationDetailsPageState
    extends State<EmployeeLeaveNotificationDetailsPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final dateRange = request.startDate == request.endDate
        ? MaterialLocalizations.of(context).formatMediumDate(request.startDate)
        : '${MaterialLocalizations.of(context).formatMediumDate(request.startDate)}'
              ' – '
              '${MaterialLocalizations.of(context).formatMediumDate(request.endDate)}';
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        floating: true,
        onBackPressed: () => Navigator.of(context).maybePop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.navigationDrawer,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.status.toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(dateRange),
                  const SizedBox(height: 12),
                  const Text(
                    'Reason',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(request.reason),
                  if (request.reviewRemark case final remark?) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Supervisor note',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(remark),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
