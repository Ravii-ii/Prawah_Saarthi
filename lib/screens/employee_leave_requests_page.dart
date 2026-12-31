import 'dart:async';

import 'package:flutter/material.dart';

import '../models/leave_request.dart';
import '../models/task_dashboard_data.dart';
import '../services/leave_request_service.dart';
import '../widgets/leave_request_widgets.dart';
import '../widgets/prawah_navigation.dart';

class EmployeeLeaveRequestsPage extends StatefulWidget {
  const EmployeeLeaveRequestsPage({
    super.key,
    required this.profile,
    required this.service,
    this.active = true,
    this.embedded = false,
    this.navigationDrawer,
  });

  final EmployeeProfile profile;
  final LeaveRequestService service;
  final bool active;
  final bool embedded;
  final Widget? navigationDrawer;

  @override
  State<EmployeeLeaveRequestsPage> createState() =>
      _EmployeeLeaveRequestsPageState();
}

class _EmployeeLeaveRequestsPageState extends State<EmployeeLeaveRequestsPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  StreamSubscription<List<LeaveRequest>>? _requestsSubscription;
  List<LeaveRequest> _requests = const [];
  DateTimeRange? _dateRange;
  String? _loadError;
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _hasStartedLoading = false;
  bool _hasLoadedRequests = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _listenForRequests();
  }

  @override
  void didUpdateWidget(covariant EmployeeLeaveRequestsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) _listenForRequests();
  }

  @override
  void dispose() {
    unawaited(_requestsSubscription?.cancel());
    _reasonController.dispose();
    super.dispose();
  }

  void _listenForRequests() {
    _hasStartedLoading = true;
    unawaited(_requestsSubscription?.cancel());
    setState(() {
      _isLoading = !_hasLoadedRequests;
      _loadError = null;
    });
    _requestsSubscription = widget.service
        .watchMyRequests(widget.profile.userId)
        .listen(
          (requests) {
            if (!mounted) return;
            setState(() {
              _requests = requests;
              _hasLoadedRequests = true;
              _isLoading = false;
              _loadError = null;
            });
          },
          onError: (Object error, StackTrace stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'employee leave requests',
              ),
            );
            if (!mounted) return;
            setState(() {
              _hasLoadedRequests = true;
              _isLoading = false;
              _loadError = 'Unable to load your leave requests.';
            });
          },
        );
  }

  Future<void> _selectDateRange() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showDialog<DateTimeRange>(
      context: context,
      builder: (context) => _LeaveDateRangePickerDialog(
        firstDate: today,
        lastDate: DateTime(2100, 12, 31),
        initialDateRange: _dateRange,
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _dateRange = DateTimeRange(
        start: DateUtils.dateOnly(selected.start),
        end: DateUtils.dateOnly(selected.end),
      );
    });
  }

  Future<void> _submitRequest() async {
    if (_isSubmitting) return;
    final range = _dateRange;
    final reason = _reasonController.text.trim();
    if (range == null || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final totalDays = range.end.difference(range.start).inDays + 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submit leave request?'),
        content: Text(
          '${formatLeaveDate(context, range.start)} – '
          '${formatLeaveDate(context, range.end)} ($totalDays '
          '${totalDays == 1 ? 'day' : 'days'})\n\nReason: $reason',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Submit request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      await widget.service.submitRequest(
        userId: widget.profile.userId,
        startDate: range.start,
        endDate: range.end,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {
        _dateRange = null;
        _reasonController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Leave request submitted for approval.')),
      );
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'leave request submission',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to submit leave request: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active && !_hasStartedLoading) return const SizedBox.shrink();

    final content = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!widget.embedded) ...[
          Text(
            'Request Leave',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: const Color(0xFF173B4A),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Leave dates',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('leave-date-picker'),
                  onPressed: _isSubmitting ? null : _selectDateRange,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(
                    _dateRange == null
                        ? 'Choose date or date range'
                        : 'Change leave dates',
                  ),
                ),
                if (_dateRange case final range?) ...[
                  const SizedBox(height: 12),
                  _DateRangeSummary(range: range),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Reason for Leave',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('leave-reason'),
                    controller: _reasonController,
                    enabled: !_isSubmitting,
                    maxLines: 4,
                    maxLength: 500,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Explain why you need leave',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final reason = value ?? '';
                      final nonWhitespaceLength = reason
                          .replaceAll(RegExp(r'\s'), '')
                          .length;
                      if (nonWhitespaceLength < 5) {
                        return 'Enter a reason of at least 5 characters.';
                      }
                      if (reason.length > 500) {
                        return 'The reason must be 500 characters or fewer.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      key: const Key('submit-leave-request'),
                      onPressed: _isSubmitting || _dateRange == null
                          ? null
                          : _submitRequest,
                      icon: _isSubmitting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_outlined),
                      label: const Text('Submit Leave Request'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'My Leave Requests',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (_loadError != null)
          _LeaveLoadError(message: _loadError!, onRetry: _listenForRequests)
        else if (_requests.isEmpty)
          const _LeaveEmptyState(
            message: 'Your submitted leave requests will appear here.',
          )
        else
          for (final request in _requests)
            _EmployeeLeaveRequestCard(request: request),
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        floating: true,
        onBackPressed: () => Navigator.of(context).maybePop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.navigationDrawer,
      body: content,
    );
  }
}

class _LeaveDateRangePickerDialog extends StatefulWidget {
  const _LeaveDateRangePickerDialog({
    required this.firstDate,
    required this.lastDate,
    required this.initialDateRange,
  });

  final DateTime firstDate;
  final DateTime lastDate;
  final DateTimeRange? initialDateRange;

  @override
  State<_LeaveDateRangePickerDialog> createState() =>
      _LeaveDateRangePickerDialogState();
}

class _LeaveDateRangePickerDialogState
    extends State<_LeaveDateRangePickerDialog> {
  late DateTime _visibleMonth;
  DateTime? _startDate;
  DateTime? _endDate;
  var _selectionTapCount = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialDateRange;
    _startDate = initial?.start;
    _endDate = initial?.end;
    final initialMonth = initial?.start ?? widget.firstDate;
    _visibleMonth = DateTime(initialMonth.year, initialMonth.month);
  }

  void _selectDate(DateTime date) {
    setState(() {
      if (_selectionTapCount == 0 || _selectionTapCount == 2) {
        _startDate = date;
        _endDate = date;
        _selectionTapCount = 1;
        return;
      }

      final start = _startDate!;
      if (DateUtils.isSameDay(date, start)) return;
      if (date.isBefore(start)) {
        _startDate = date;
        _endDate = start;
      } else {
        _endDate = date;
      }
      _selectionTapCount = 2;
    });
  }

  void _changeMonth(int amount) {
    setState(() {
      _visibleMonth = DateTime(
        _visibleMonth.year,
        _visibleMonth.month + amount,
      );
    });
  }

  bool _isSameMonth(DateTime first, DateTime second) =>
      first.year == second.year && first.month == second.month;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final daysInMonth = DateUtils.getDaysInMonth(
      _visibleMonth.year,
      _visibleMonth.month,
    );
    final firstWeekdayOffset =
        (DateTime(_visibleMonth.year, _visibleMonth.month).weekday -
            1 -
            localizations.firstDayOfWeekIndex +
            7) %
        7;
    final weekdays = localizations.narrowWeekdays;
    final totalDays = _startDate == null || _endDate == null
        ? null
        : _endDate!.difference(_startDate!).inDays + 1;

    return AlertDialog(
      title: const Text('Select leave dates'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _startDate == null
                  ? 'Tap once for one day; tap a second date for a range.'
                  : totalDays == 1
                  ? '${localizations.formatMediumDate(_startDate!)} · 1 day'
                  : '${localizations.formatMediumDate(_startDate!)} – '
                        '${localizations.formatMediumDate(_endDate!)} · '
                        '$totalDays days',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  key: const Key('leave-calendar-previous-month'),
                  tooltip: 'Previous month',
                  onPressed:
                      _isSameMonth(_visibleMonth, widget.firstDate) ||
                          _visibleMonth.isBefore(widget.firstDate)
                      ? null
                      : () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    localizations.formatMonthYear(_visibleMonth),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const Key('leave-calendar-next-month'),
                  tooltip: 'Next month',
                  onPressed:
                      _isSameMonth(_visibleMonth, widget.lastDate) ||
                          _visibleMonth.isAfter(widget.lastDate)
                      ? null
                      : () => _changeMonth(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: List.generate(
                7,
                (index) => Expanded(
                  child: SizedBox(
                    height: 36,
                    child: Center(
                      child: Text(
                        weekdays[(localizations.firstDayOfWeekIndex + index) %
                            7],
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1,
              ),
              itemCount: firstWeekdayOffset + daysInMonth,
              itemBuilder: (context, index) {
                if (index < firstWeekdayOffset) {
                  return const SizedBox.shrink();
                }

                final date = DateTime(
                  _visibleMonth.year,
                  _visibleMonth.month,
                  index - firstWeekdayOffset + 1,
                );
                final isDisabled =
                    date.isBefore(widget.firstDate) ||
                    date.isAfter(widget.lastDate);
                final isStart =
                    _startDate != null && DateUtils.isSameDay(date, _startDate);
                final isEnd =
                    _endDate != null && DateUtils.isSameDay(date, _endDate);
                final isInRange =
                    _startDate != null &&
                    _endDate != null &&
                    date.isAfter(_startDate!) &&
                    date.isBefore(_endDate!);
                final isSelected = isStart || isEnd;

                return Tooltip(
                  message: localizations.formatMediumDate(date),
                  child: InkWell(
                    key: Key(
                      'leave-calendar-day-${date.year}-${date.month}-${date.day}',
                    ),
                    onTap: isDisabled ? null : () => _selectDate(date),
                    customBorder: const CircleBorder(),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? colorScheme.primary
                            : isInRange
                            ? colorScheme.primaryContainer
                            : Colors.transparent,
                      ),
                      child: Center(
                        child: Text(
                          '${date.day}',
                          style: TextStyle(
                            color: isDisabled
                                ? colorScheme.onSurface.withValues(alpha: 0.3)
                                : isSelected
                                ? colorScheme.onPrimary
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('leave-date-done'),
          onPressed: _startDate == null || _endDate == null
              ? null
              : () => Navigator.pop(
                  context,
                  DateTimeRange(start: _startDate!, end: _endDate!),
                ),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _DateRangeSummary extends StatelessWidget {
  const _DateRangeSummary({required this.range});

  final DateTimeRange range;

  @override
  Widget build(BuildContext context) {
    final totalDays = range.end.difference(range.start).inDays + 1;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer
            .withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DateLine(
            label: 'Start date',
            value: formatLeaveDate(context, range.start),
          ),
          const SizedBox(height: 6),
          _DateLine(
            label: 'End date',
            value: formatLeaveDate(context, range.end),
          ),
          const Divider(height: 18),
          Text(
            'Total: $totalDays ${totalDays == 1 ? 'day' : 'days'}',
            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _DateLine extends StatelessWidget {
  const _DateLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _EmployeeLeaveRequestCard extends StatelessWidget {
  const _EmployeeLeaveRequestCard({required this.request});

  final LeaveRequest request;

  @override
  Widget build(BuildContext context) {
    final colors = leaveStatusColors(request.status);
    return Card(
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
                    '${formatLeaveDate(context, request.startDate)} – '
                    '${formatLeaveDate(context, request.endDate)}',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                LeaveRequestStatusChip(status: request.status),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${request.totalDays} ${request.totalDays == 1 ? 'day' : 'days'}',
            ),
            const SizedBox(height: 12),
            Text(request.reason),
            const SizedBox(height: 12),
            Text(
              'Submitted ${formatLeaveDate(context, request.createdAt)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (request.status == 'rejected' &&
                request.reviewRemark?.isNotEmpty == true) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('Supervisor remark: ${request.reviewRemark}'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LeaveLoadError extends StatelessWidget {
  const _LeaveLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(message),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _LeaveEmptyState extends StatelessWidget {
  const _LeaveEmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Center(child: Text(message, textAlign: TextAlign.center)),
      ),
    );
  }
}
