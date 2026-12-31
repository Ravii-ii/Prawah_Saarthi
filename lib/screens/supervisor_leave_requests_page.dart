import 'dart:async';

import 'package:flutter/material.dart';

import '../models/leave_request.dart';
import '../services/leave_request_service.dart';
import '../widgets/leave_request_widgets.dart';
import '../widgets/prawah_navigation.dart';

class SupervisorLeaveRequestsPage extends StatefulWidget {
  const SupervisorLeaveRequestsPage({
    super.key,
    required this.service,
    this.navigationDrawer,
  });

  final LeaveRequestService service;
  final Widget? navigationDrawer;

  @override
  State<SupervisorLeaveRequestsPage> createState() =>
      _SupervisorLeaveRequestsPageState();
}

class _SupervisorLeaveRequestsPageState
    extends State<SupervisorLeaveRequestsPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  static const _statusFilters = [
    ('All Requests', 'all'),
    ('Pending', 'pending'),
    ('Approved', 'approved'),
    ('Rejected', 'rejected'),
  ];
  static const _roleFilters = [
    ('All Roles', 'all'),
    ('Field Worker', 'worker'),
    ('Crew Leader', 'crew_leader'),
    ('Inspector', 'inspector'),
  ];

  StreamSubscription<void>? _changesSubscription;
  List<LeaveRequest>? _requests;
  String _statusFilter = 'all';
  String _roleFilter = 'all';
  String? _error;
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isFetching = false;
  bool _refreshQueued = false;
  String? _reviewingRequestId;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshRequests());
    _changesSubscription = widget.service.watchSupervisorChanges().listen(
      (_) => unawaited(_refreshRequests()),
      onError: (Object error, StackTrace stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'supervisor leave request updates',
          ),
        );
        if (!mounted) return;
        setState(() {
          _error = 'Live updates are unavailable. Refresh to check again.';
        });
      },
    );
  }

  @override
  void dispose() {
    unawaited(_changesSubscription?.cancel());
    super.dispose();
  }

  Future<void> _refreshRequests() async {
    if (_isFetching) {
      _refreshQueued = true;
      return;
    }
    _isFetching = true;
    if (mounted) {
      setState(() {
        _isLoading = _requests == null;
        _isRefreshing = _requests != null;
      });
    }
    try {
      final requests = await widget.service.loadSupervisorRequests();
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _error = null;
      });
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'supervisor leave requests',
        ),
      );
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load leave requests: $error';
      });
    } finally {
      _isFetching = false;
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
      if (_refreshQueued) {
        _refreshQueued = false;
        unawaited(_refreshRequests());
      }
    }
  }

  Future<void> _review(LeaveRequest request, String status) async {
    if (request.status != 'pending' || _reviewingRequestId != null) return;
    final decision = await _confirmDecision(status);
    if (decision == null || !decision.confirmed || !mounted) return;

    setState(() => _reviewingRequestId = request.id);
    try {
      await widget.service.reviewRequest(
        requestId: request.id,
        status: status,
        reviewRemark: decision.remark,
      );
      await _refreshRequests();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'approved'
                ? 'Leave request approved.'
                : 'Leave request rejected.',
          ),
        ),
      );
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'supervisor leave decision',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to review leave request: $error')),
      );
    } finally {
      if (mounted) setState(() => _reviewingRequestId = null);
    }
  }

  Future<({bool confirmed, String? remark})?> _confirmDecision(
    String status,
  ) async {
    if (status == 'approved') {
      return showDialog<({bool confirmed, String? remark})>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Approve leave request?'),
          content: const Text(
            'This decision will be recorded and cannot be changed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (confirmed: true, remark: null)),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
    }

    var reviewRemark = '';
    return showDialog<({bool confirmed, String? remark})>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject leave request?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('This decision will be recorded and cannot be changed.'),
            const SizedBox(height: 12),
            TextField(
              maxLines: 3,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (value) => reviewRemark = value,
              decoration: const InputDecoration(
                labelText: 'Rejection remark (optional)',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (
              confirmed: true,
              remark: reviewRemark.trim().isEmpty ? null : reviewRemark.trim(),
            )),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final requests = _requests ?? const <LeaveRequest>[];
    final pendingCount = requests
        .where((item) => item.status == 'pending')
        .length;
    final approvedCount = requests
        .where((item) => item.status == 'approved')
        .length;
    final rejectedCount = requests
        .where((item) => item.status == 'rejected')
        .length;
    final filteredRequests = requests.where((request) {
      final statusMatches =
          _statusFilter == 'all' || request.status == _statusFilter;
      final roleMatches =
          _roleFilter == 'all' || request.employeeRole == _roleFilter;
      return statusMatches && roleMatches;
    }).toList();

    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        floating: true,
        onBackPressed: () => Navigator.of(context).maybePop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.navigationDrawer,
      body: RefreshIndicator(
        onRefresh: _refreshRequests,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Leave Requests',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: const Color(0xFF173B4A),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth < 520 ? 2 : 3;
                final cardWidth =
                    (constraints.maxWidth - 12 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _SummaryCard(
                      width: cardWidth,
                      title: 'Total Pending Requests',
                      count: pendingCount,
                      color: const Color(0xFF9A6700),
                      icon: Icons.hourglass_top,
                    ),
                    _SummaryCard(
                      width: cardWidth,
                      title: 'Total Approved Requests',
                      count: approvedCount,
                      color: const Color(0xFF177245),
                      icon: Icons.check_circle_outline,
                    ),
                    _SummaryCard(
                      width: cardWidth,
                      title: 'Total Rejected Requests',
                      count: rejectedCount,
                      color: const Color(0xFFB42318),
                      icon: Icons.cancel_outlined,
                    ),
                  ],
                );
              },
            ),
            if (_isRefreshing)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: LinearProgressIndicator(),
              ),
            if (_error != null)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(child: Text(_error!)),
                      TextButton(
                        onPressed: _refreshRequests,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Text(
              'Requests',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            _FilterSection(
              title: 'Status',
              filters: _statusFilters,
              selected: _statusFilter,
              onSelected: (value) => setState(() => _statusFilter = value),
            ),
            const SizedBox(height: 8),
            _FilterSection(
              title: 'Employee role',
              filters: _roleFilters,
              selected: _roleFilter,
              onSelected: (value) => setState(() => _roleFilter = value),
            ),
            const SizedBox(height: 10),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && _requests == null)
              _SupervisorEmptyState(
                message: _error!,
                action: TextButton(
                  onPressed: _refreshRequests,
                  child: const Text('Retry'),
                ),
              )
            else if (filteredRequests.isEmpty)
              const _SupervisorEmptyState(
                message: 'No leave requests match these filters.',
              )
            else
              for (final request in filteredRequests)
                _SupervisorLeaveRequestCard(
                  request: request,
                  isReviewing: _reviewingRequestId == request.id,
                  actionsEnabled: _reviewingRequestId == null && !_isRefreshing,
                  onApprove: () => _review(request, 'approved'),
                  onReject: () => _review(request, 'rejected'),
                ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.width,
    required this.title,
    required this.count,
    required this.color,
    required this.icon,
  });

  final double width;
  final String title;
  final int count;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 8),
              Text(
                '$count',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: color, fontWeight: FontWeight.w800),
              ),
              Text(title, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterSection extends StatelessWidget {
  const _FilterSection({
    required this.title,
    required this.filters,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final List<(String, String)> filters;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final filter in filters)
              ChoiceChip(
                label: Text(filter.$1),
                selected: selected == filter.$2,
                onSelected: (_) => onSelected(filter.$2),
              ),
          ],
        ),
      ],
    );
  }
}

class _SupervisorLeaveRequestCard extends StatelessWidget {
  const _SupervisorLeaveRequestCard({
    required this.request,
    required this.isReviewing,
    required this.actionsEnabled,
    required this.onApprove,
    required this.onReject,
  });

  final LeaveRequest request;
  final bool isReviewing;
  final bool actionsEnabled;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final role = switch (request.employeeRole) {
      'worker' => 'Field Worker',
      'crew_leader' => 'Crew Leader',
      'inspector' => 'Inspector',
      _ => request.employeeRole ?? 'Employee',
    };
    return Card(
      key: Key('leave-request-${request.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    request.employeeName ?? 'Employee',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                LeaveRequestStatusChip(status: request.status),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              [
                if (request.employeeMunicipalId?.isNotEmpty == true)
                  request.employeeMunicipalId!,
                role,
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Divider(height: 20),
            Text(
              '${formatLeaveDate(context, request.startDate)} – '
              '${formatLeaveDate(context, request.endDate)}'
              '  ·  ${request.totalDays} '
              '${request.totalDays == 1 ? 'day' : 'days'}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Text(request.reason),
            const SizedBox(height: 10),
            Text(
              'Submitted ${formatLeaveDate(context, request.createdAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (request.reviewRemark?.isNotEmpty == true) ...[
              const SizedBox(height: 10),
              Text(
                'Supervisor remark: ${request.reviewRemark}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            if (request.status == 'pending') ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: actionsEnabled ? onApprove : null,
                    icon: isReviewing
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    label: const Text('Approve'),
                  ),
                  OutlinedButton.icon(
                    onPressed: actionsEnabled ? onReject : null,
                    icon: const Icon(Icons.close),
                    label: const Text('Reject'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SupervisorEmptyState extends StatelessWidget {
  const _SupervisorEmptyState({required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Text(message, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}
