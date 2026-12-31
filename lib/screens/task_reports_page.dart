import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../models/task_dashboard_data.dart';
import '../models/task_report.dart';
import '../services/task_report_service.dart';
import '../widgets/photo_capture_page.dart';
import '../widgets/prawah_navigation.dart';
import '../widgets/task_date_picker.dart';

DateTime _indiaToday() => DateUtils.dateOnly(
  DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)),
);

DateTime _reportIndiaDate(TaskReport report) => DateUtils.dateOnly(
  report.createdAt.toUtc().add(const Duration(hours: 5, minutes: 30)),
);

bool _reportIsWithinPeriod(TaskReport report, DateTime start, DateTime end) {
  final date = _reportIndiaDate(report);
  return !date.isBefore(start) && !date.isAfter(end);
}

class EmployeeTaskReportsTab extends StatefulWidget {
  const EmployeeTaskReportsTab({
    super.key,
    required this.profile,
    required this.service,
    this.active = true,
    this.navigationDrawer,
  });

  final EmployeeProfile profile;
  final TaskReportService service;
  final bool active;
  final Widget? navigationDrawer;

  @override
  State<EmployeeTaskReportsTab> createState() => _EmployeeTaskReportsTabState();
}

class _EmployeeTaskReportsTabState extends State<EmployeeTaskReportsTab> {
  StreamSubscription<List<TaskReport>>? _subscription;
  List<TaskReport> _reports = const [];
  bool _isLoading = true;
  String? _error;
  bool _hasStartedLoading = false;
  DateTime _selectedDate = _indiaToday();
  DateTime? _rangeStart;
  DateTime? _rangeEnd;

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = DateUtils.dateOnly(date);
      _rangeStart = null;
      _rangeEnd = null;
    });
  }

  void _selectDateRange(DateTimeRange range) {
    final start = DateUtils.dateOnly(range.start);
    final end = DateUtils.dateOnly(range.end);
    if (DateUtils.isSameDay(start, end)) {
      _selectDate(start);
      return;
    }
    setState(() {
      _selectedDate = start;
      _rangeStart = start;
      _rangeEnd = end;
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.active) _listenForReports();
  }

  @override
  void didUpdateWidget(covariant EmployeeTaskReportsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active && !_hasStartedLoading) {
      _listenForReports();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  void _listenForReports() {
    _hasStartedLoading = true;
    unawaited(_subscription?.cancel());
    _subscription = widget.service
        .watchMyReports(widget.profile.userId)
        .listen(
          (reports) {
            if (!mounted) return;
            setState(() {
              _reports = reports;
              _isLoading = false;
              _error = null;
            });
          },
          onError: (Object error, StackTrace stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'employee task reports',
              ),
            );
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _error = 'Unable to load your reports.';
            });
          },
        );
  }

  void _retryLoadingReports() {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    _listenForReports();
  }

  Future<void> _openNewReport() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TaskReportFormPage(
          profile: widget.profile,
          service: widget.service,
          navigationDrawer: widget.navigationDrawer,
        ),
      ),
    );
  }

  Future<void> _openReport(TaskReport report) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TaskReportDetailsPage(
          report: report,
          service: widget.service,
          navigationDrawer: widget.navigationDrawer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active && !_hasStartedLoading) return const SizedBox.shrink();

    final start = _rangeStart ?? _selectedDate;
    final end = _rangeEnd ?? _selectedDate;
    final selectedReports = _reports
        .where((report) => _reportIsWithinPeriod(report, start, end))
        .toList(growable: false);
    final emptyMessage = _rangeStart == null
        ? 'No reports for this date'
        : 'No reports in this period';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Report',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: const Color(0xFF173B4A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.icon(
                key: const Key('report-new-task'),
                onPressed: _openNewReport,
                icon: const Icon(Icons.add),
                label: const Text('Report New Task'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TaskDatePicker(
            keyPrefix: 'report',
            selectedDate: _selectedDate,
            rangeStart: _rangeStart,
            rangeEnd: _rangeEnd,
            today: _indiaToday(),
            onSelectDate: _selectDate,
            onSelectDateRange: _selectDateRange,
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _retryLoadingReports,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : selectedReports.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(emptyMessage),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: selectedReports.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final report = selectedReports[index];
                    return _TaskReportCard(
                      report: report,
                      onTap: () => _openReport(report),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class TaskReportFormPage extends StatefulWidget {
  const TaskReportFormPage({
    super.key,
    required this.profile,
    required this.service,
    this.navigationDrawer,
  });

  final EmployeeProfile profile;
  final TaskReportService service;
  final Widget? navigationDrawer;

  @override
  State<TaskReportFormPage> createState() => _TaskReportFormPageState();
}

class _TaskReportFormPageState extends State<TaskReportFormPage> {
  static const _maxPhotoBytes = 10 * 1024 * 1024;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _location = TextEditingController();
  String _priority = 'medium';
  Uint8List? _photoBytes;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    super.dispose();
  }

  String? _requiredValue(String? value, int maxLength) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'This field is required.';
    if (trimmed.length > maxLength) {
      return 'Use no more than $maxLength characters.';
    }
    return null;
  }

  Future<void> _capturePhoto() async {
    List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } on CameraException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Unable to access the device camera: '
            '${error.description ?? error.code}',
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    if (cameras.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No device camera is available.')),
      );
      return;
    }

    final backCameras = cameras
        .where((camera) => camera.lensDirection == CameraLensDirection.back)
        .toList();
    final camera = backCameras.isNotEmpty ? backCameras.first : cameras.first;
    final capture = await Navigator.of(context)
        .push<({Uint8List bytes, DateTime capturedAt})>(
          MaterialPageRoute<({Uint8List bytes, DateTime capturedAt})>(
            builder: (_) => PhotoCapturePage(
              camera: camera,
              title: 'Capture report photo',
              navigationDrawer: widget.navigationDrawer,
            ),
          ),
        );
    if (capture == null || !mounted) return;
    if (capture.bytes.length > _maxPhotoBytes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Photo must be 10 MB or smaller.')),
      );
      return;
    }
    setState(() => _photoBytes = capture.bytes);
  }

  Future<void> _submit() async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.service.submitReport(
        userId: widget.profile.userId,
        title: _title.text.trim(),
        description: _description.text.trim(),
        location: _location.text.trim(),
        priority: _priority,
        photoBytes: _photoBytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Task report submitted for review.')),
      );
      Navigator.of(context).pop();
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'task report submission',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to submit report. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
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
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Task Report',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: const Color(0xFF173B4A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('report-title'),
                  controller: _title,
                  enabled: !_isSubmitting,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => _requiredValue(value, 200),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('report-description'),
                  controller: _description,
                  enabled: !_isSubmitting,
                  maxLength: 5000,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => _requiredValue(value, 5000),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('report-location'),
                  controller: _location,
                  enabled: !_isSubmitting,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Location',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => _requiredValue(value, 500),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('report-priority'),
                  initialValue: _priority,
                  decoration: const InputDecoration(
                    labelText: 'Priority',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('Low')),
                    DropdownMenuItem(value: 'medium', child: Text('Medium')),
                    DropdownMenuItem(value: 'high', child: Text('High')),
                    DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (value) {
                          if (value != null) setState(() => _priority = value);
                        },
                ),
                const SizedBox(height: 12),
                if (_photoBytes case final bytes?) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      bytes,
                      key: const Key('report-photo-preview'),
                      height: 190,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    key: const Key('report-photo-remove'),
                    onPressed: _isSubmitting
                        ? null
                        : () => setState(() => _photoBytes = null),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Remove photo'),
                  ),
                ] else
                  OutlinedButton.icon(
                    key: const Key('report-photo-capture'),
                    onPressed: _isSubmitting ? null : _capturePhoto,
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Add photo (optional)'),
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('report-submit'),
                  onPressed: _isSubmitting ? null : _submit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_outlined),
                  label: const Text('Submit report'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SupervisorTaskReportsTab extends StatefulWidget {
  const SupervisorTaskReportsTab({
    super.key,
    required this.service,
    required this.onAccept,
    this.active = true,
    this.visible = true,
    this.onPendingCountChanged,
    this.navigationDrawer,
  });

  final TaskReportService service;
  final Future<TaskRecord?> Function(TaskReport report) onAccept;
  final bool active;
  final bool visible;
  final ValueChanged<int>? onPendingCountChanged;
  final Widget? navigationDrawer;

  @override
  State<SupervisorTaskReportsTab> createState() =>
      _SupervisorTaskReportsTabState();
}

class _SupervisorTaskReportsTabState extends State<SupervisorTaskReportsTab> {
  List<TaskReport>? _reports;
  String? _error;
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _hasStartedLoading = false;
  DateTime _selectedDate = _indiaToday();
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  bool _showingPendingOtherDates = false;

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = DateUtils.dateOnly(date);
      _rangeStart = null;
      _rangeEnd = null;
      _showingPendingOtherDates = false;
    });
  }

  void _selectDateRange(DateTimeRange range) {
    final start = DateUtils.dateOnly(range.start);
    final end = DateUtils.dateOnly(range.end);
    if (DateUtils.isSameDay(start, end)) {
      _selectDate(start);
      return;
    }
    setState(() {
      _selectedDate = start;
      _rangeStart = start;
      _rangeEnd = end;
      _showingPendingOtherDates = false;
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.active) unawaited(_loadReports());
  }

  @override
  void didUpdateWidget(covariant SupervisorTaskReportsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active && !_hasStartedLoading) {
      unawaited(_loadReports());
    }
  }

  Future<void> _loadReports() async {
    _hasStartedLoading = true;
    setState(() {
      _isLoading = _reports == null;
      _isRefreshing = _reports != null;
    });
    try {
      final reports = await widget.service.loadSupervisorReports();
      if (!mounted) return;
      setState(() {
        _reports = reports;
        _error = null;
      });
      widget.onPendingCountChanged?.call(
        reports.where((report) => report.status == 'pending').length,
      );
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'supervisor task reports',
        ),
      );
      if (!mounted) return;
      setState(() => _error = 'Unable to load task reports.');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _openReport(TaskReport report) async {
    final reviewed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SupervisorTaskReportDetailPage(
          report: report,
          service: widget.service,
          onAccept: widget.onAccept,
          navigationDrawer: widget.navigationDrawer,
        ),
      ),
    );
    if (reviewed == true && mounted) await _loadReports();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active && !_hasStartedLoading) return const SizedBox.shrink();
    if (!widget.visible && _isLoading) return const SizedBox.shrink();

    final reports = _reports ?? const <TaskReport>[];
    final start = _rangeStart ?? _selectedDate;
    final end = _rangeEnd ?? _selectedDate;
    final pendingOtherDates = reports
        .where(
          (report) =>
              report.status == 'pending' &&
              !_reportIsWithinPeriod(report, start, end),
        )
        .toList(growable: false);
    final selectedReports = _showingPendingOtherDates
        ? pendingOtherDates
        : reports
              .where((report) => _reportIsWithinPeriod(report, start, end))
              .toList(growable: false);
    final emptyMessage = _showingPendingOtherDates
        ? 'No pending reports from other dates.'
        : _rangeStart == null
        ? 'No reports for this date'
        : 'No reports in this period';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Task Reports',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: const Color(0xFF173B4A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                key: const Key('refresh-supervisor-reports'),
                tooltip: 'Refresh reports',
                onPressed: _isRefreshing ? null : _loadReports,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TaskDatePicker(
            keyPrefix: 'report',
            selectedDate: _selectedDate,
            rangeStart: _rangeStart,
            rangeEnd: _rangeEnd,
            today: _indiaToday(),
            onSelectDate: _selectDate,
            onSelectDateRange: _selectDateRange,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${pendingOtherDates.length} pending '
                  '${pendingOtherDates.length == 1 ? 'report' : 'reports'} '
                  'from other dates',
                  style: const TextStyle(color: Color(0xFF465B65)),
                ),
              ),
              TextButton.icon(
                key: const Key('show-pending-reports-other-dates'),
                onPressed: pendingOtherDates.isEmpty
                    ? null
                    : () => setState(
                        () => _showingPendingOtherDates =
                            !_showingPendingOtherDates,
                      ),
                icon: Icon(
                  _showingPendingOtherDates
                      ? Icons.calendar_today_outlined
                      : Icons.pending_actions_outlined,
                ),
                label: Text(
                  _showingPendingOtherDates
                      ? 'Show selected date'
                      : 'Show them',
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadReports,
            child: _isLoading
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(
                        height: 320,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ],
                  )
                : _error != null
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  )
                : selectedReports.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: 320,
                        child: Center(child: Text(emptyMessage)),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: selectedReports.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final report = selectedReports[index];
                      return _TaskReportCard(
                        report: report,
                        reporter: true,
                        onTap: () => _openReport(report),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

class SupervisorTaskReportDetailPage extends StatefulWidget {
  const SupervisorTaskReportDetailPage({
    super.key,
    required this.report,
    required this.service,
    required this.onAccept,
    this.navigationDrawer,
  });

  final TaskReport report;
  final TaskReportService service;
  final Future<TaskRecord?> Function(TaskReport report) onAccept;
  final Widget? navigationDrawer;

  @override
  State<SupervisorTaskReportDetailPage> createState() =>
      _SupervisorTaskReportDetailPageState();
}

class _SupervisorTaskReportDetailPageState
    extends State<SupervisorTaskReportDetailPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _isReviewing = false;

  Future<String?> _requestRejectionReason() {
    return showDialog<String>(
      context: context,
      builder: (_) => const _ReportRejectionDialog(),
    );
  }

  Future<void> _reject() async {
    final reason = await _requestRejectionReason();
    if (reason == null || !mounted) return;
    setState(() => _isReviewing = true);
    try {
      await widget.service.rejectReport(
        reportId: widget.report.reportId,
        reason: reason,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'supervisor task report rejection',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to reject report. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isReviewing = false);
    }
  }

  Future<void> _accept() async {
    if (_isReviewing) return;
    setState(() => _isReviewing = true);
    try {
      final createdTask = await widget.onAccept(widget.report);
      if (createdTask != null && mounted) Navigator.of(context).pop(true);
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'supervisor task report acceptance',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to create task from report. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isReviewing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final isPending = report.status == 'pending';
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        floating: true,
        onBackPressed: () => Navigator.of(context).maybePop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.navigationDrawer,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Task Report',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF173B4A),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Expanded(
            child: _TaskReportDetails(
              report: report,
              service: widget.service,
              showSubmitter: true,
            ),
          ),
          if (isPending)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('report-reject'),
                        onPressed: _isReviewing ? null : _reject,
                        icon: const Icon(Icons.close),
                        label: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('report-accept'),
                        onPressed: _isReviewing ? null : _accept,
                        icon: const Icon(Icons.check),
                        label: const Text('Accept'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReportRejectionDialog extends StatefulWidget {
  const _ReportRejectionDialog();

  @override
  State<_ReportRejectionDialog> createState() => _ReportRejectionDialogState();
}

class _ReportRejectionDialogState extends State<_ReportRejectionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject task report'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const Key('report-rejection-reason'),
          controller: _controller,
          autofocus: true,
          maxLines: 3,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Reason for rejection',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
          validator: (value) {
            if (value?.trim().isNotEmpty != true) {
              return 'A rejection reason is required.';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('report-reject-confirm'),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.pop(context, _controller.text.trim());
          },
          child: const Text('Reject report'),
        ),
      ],
    );
  }
}

class TaskReportDetailsPage extends StatefulWidget {
  const TaskReportDetailsPage({
    super.key,
    required this.report,
    required this.service,
    this.navigationDrawer,
  });

  final TaskReport report;
  final TaskReportService service;
  final Widget? navigationDrawer;

  @override
  State<TaskReportDetailsPage> createState() => _TaskReportDetailsPageState();
}

class _TaskReportDetailsPageState extends State<TaskReportDetailsPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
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
              'Task Report',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: const Color(0xFF173B4A),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: _TaskReportDetails(report: report, service: widget.service),
          ),
        ],
      ),
    );
  }
}

class _TaskReportDetails extends StatelessWidget {
  const _TaskReportDetails({
    required this.report,
    required this.service,
    this.showSubmitter = false,
  });

  final TaskReport report;
  final TaskReportService service;
  final bool showSubmitter;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                report.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF173B4A),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _ReportStatusChip(status: report.status),
          ],
        ),
        const SizedBox(height: 16),
        if (showSubmitter) ...[
          _ReportDetailLine(
            label: 'Submitted by',
            value: report.submitterName ?? 'Unknown employee',
          ),
          if (report.submitterRole != null)
            _ReportDetailLine(
              label: 'Role',
              value: _roleLabel(report.submitterRole!),
            ),
        ],
        _ReportDetailLine(
          label: 'Submitted',
          value: _formatTimestamp(report.createdAt),
        ),
        _ReportDetailLine(
          label: 'Location',
          value: report.location,
          icon: Icons.location_on_outlined,
        ),
        _ReportDetailLine(
          label: 'Priority',
          value: _priorityLabel(report.priority),
          icon: Icons.flag_outlined,
        ),
        const SizedBox(height: 12),
        Text(
          'Description',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(report.description),
        if (report.rejectionReason != null) ...[
          const SizedBox(height: 16),
          Text(
            'Supervisor reason',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: const Color(0xFF9A2D2A),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(report.rejectionReason!),
        ],
        if (report.photoStoragePath != null) ...[
          const SizedBox(height: 16),
          Text(
            'Photo',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          _ReportPhoto(path: report.photoStoragePath!, service: service),
        ],
      ],
    );
  }
}

class _TaskReportCard extends StatelessWidget {
  const _TaskReportCard({
    required this.report,
    required this.onTap,
    this.reporter = false,
  });

  final TaskReport report;
  final VoidCallback onTap;
  final bool reporter;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5ECEC)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      report.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF173B4A),
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ReportStatusChip(status: report.status),
                ],
              ),
              const SizedBox(height: 10),
              if (reporter)
                _TaskReportInfoLine(
                  icon: Icons.person_outline,
                  text:
                      '${report.submitterName ?? 'Unknown employee'}'
                      '${report.submitterRole == null ? '' : ' · ${_roleLabel(report.submitterRole!)}'}',
                ),
              _TaskReportInfoLine(
                icon: Icons.location_on_outlined,
                text: report.location,
              ),
              _TaskReportInfoLine(
                icon: Icons.flag_outlined,
                text: _priorityLabel(report.priority),
              ),
              _TaskReportInfoLine(
                icon: Icons.schedule_outlined,
                text: 'Submitted ${_formatTimestamp(report.createdAt)}',
              ),
              if (report.status == 'rejected' &&
                  report.rejectionReason != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Reason: ${report.rejectionReason}',
                  style: const TextStyle(
                    color: Color(0xFF9A2D2A),
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportStatusChip extends StatelessWidget {
  const _ReportStatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, foreground, background) = switch (status) {
      'accepted' => (
        'Accepted',
        const Color(0xFF276749),
        const Color(0xFFE4F4EB),
      ),
      'rejected' => (
        'Rejected',
        const Color(0xFF9A2D2A),
        const Color(0xFFFCE9E8),
      ),
      _ => ('Pending', const Color(0xFF8A5A10), const Color(0xFFFFF3D6)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _TaskReportInfoLine extends StatelessWidget {
  const _TaskReportInfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF667780)),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Color(0xFF465B65), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportDetailLine extends StatelessWidget {
  const _ReportDetailLine({
    required this.label,
    required this.value,
    this.icon,
  });

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: const Color(0xFF667780)),
            const SizedBox(width: 8),
          ],
          SizedBox(
            width: icon == null ? 92 : 84,
            child: Text(
              '$label:',
              style: const TextStyle(
                color: Color(0xFF667780),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Color(0xFF173B4A)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportPhoto extends StatelessWidget {
  const _ReportPhoto({required this.path, required this.service});

  final String path;
  final TaskReportService service;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: service.createPhotoSignedUrl(path),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Unable to load report photo.');
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 180,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            snapshot.data!,
            height: 220,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => const SizedBox(
              height: 120,
              child: Center(child: Text('Unable to load report photo.')),
            ),
          ),
        );
      },
    );
  }
}

String _priorityLabel(String priority) =>
    '${priority[0].toUpperCase()}${priority.substring(1)}';

String _roleLabel(String role) => switch (role) {
  'crew_leader' => 'Crew Leader',
  'inspector' => 'Inspector',
  _ => role,
};

String _formatTimestamp(DateTime dateTime) {
  final date = dateTime.toLocal();
  final month = const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][date.month - 1];
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final meridiem = date.hour < 12 ? 'AM' : 'PM';
  return '$month ${date.day}, ${date.year} · $hour:$minute $meridiem';
}
