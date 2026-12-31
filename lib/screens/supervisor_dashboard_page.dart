import 'dart:async';

import 'package:flutter/material.dart';

import '../models/supervisor_dashboard_data.dart';
import '../models/task_dashboard_data.dart';
import '../models/task_report.dart';
import '../models/user_role.dart';
import '../services/supervisor_dashboard_service.dart';
import '../services/leave_request_service.dart';
import '../services/task_report_service.dart';
import 'task_reports_page.dart';
import 'supervisor_leave_requests_page.dart';
import '../widgets/prawah_navigation.dart';
import '../widgets/profile_screen.dart';
import '../widgets/welcome_role_badge.dart';

class _TaskDateFilter {
  const _TaskDateFilter({required this.startDate, required this.endDate});

  final DateTime startDate;
  final DateTime endDate;
}

class _TaskDateFilterDialogResult {
  const _TaskDateFilterDialogResult.applied(this.filter) : cleared = false;
  const _TaskDateFilterDialogResult.cleared() : filter = null, cleared = true;

  final _TaskDateFilter? filter;
  final bool cleared;
}

class SupervisorDashboardPage extends StatefulWidget {
  const SupervisorDashboardPage({
    super.key,
    required this.profile,
    required this.dashboard,
    required this.isLoading,
    required this.error,
    required this.isSigningOut,
    required this.signOutError,
    required this.onRetry,
    required this.onSignOut,
    required this.service,
    this.leaveRequestService,
    this.taskReportService,
    this.email,
  });

  final EmployeeProfile profile;
  final SupervisorDashboardSnapshot? dashboard;
  final bool isLoading;
  final String? error;
  final bool isSigningOut;
  final String? signOutError;
  final Future<void> Function() onRetry;
  final Future<void> Function() onSignOut;
  final SupervisorDashboardService? service;
  final LeaveRequestService? leaveRequestService;
  final TaskReportService? taskReportService;
  final String? email;

  @override
  State<SupervisorDashboardPage> createState() =>
      _SupervisorDashboardPageState();
}

class _SupervisorDashboardPageState extends State<SupervisorDashboardPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _selectedTab = 0;
  int _pendingReportCount = 0;
  int _pendingLeaveRequestCount = 0;
  StreamSubscription<void>? _leaveChangesSubscription;
  int _leaveCountRequestVersion = 0;
  String _taskFilter = 'All';
  bool _onlyUnassigned = false;
  _TaskDateFilter? _taskDateFilter;
  final _taskSearch = TextEditingController();
  final _workforceSearch = TextEditingController();
  String _workforceRole = 'All';

  static const _taskFilters = [
    'All',
    'Created',
    'Assigned',
    'In Progress',
    'Blocked',
    'Submitted',
    'Inspection',
    'Completed',
  ];

  @override
  void initState() {
    super.initState();
    _watchPendingLeaveRequests();
  }

  @override
  void dispose() {
    unawaited(_leaveChangesSubscription?.cancel());
    _taskSearch.dispose();
    _workforceSearch.dispose();
    super.dispose();
  }

  void _watchPendingLeaveRequests() {
    final service = widget.leaveRequestService;
    if (service == null) return;
    unawaited(_refreshPendingLeaveRequestCount());
    _leaveChangesSubscription = service.watchSupervisorChanges().listen(
      (_) => unawaited(_refreshPendingLeaveRequestCount()),
      onError: (Object error, StackTrace stackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stackTrace,
            library: 'pending leave request count',
          ),
        );
      },
    );
  }

  Future<void> _refreshPendingLeaveRequestCount() async {
    final service = widget.leaveRequestService;
    if (service == null) return;
    final requestVersion = ++_leaveCountRequestVersion;
    try {
      final requests = await service.loadSupervisorRequests();
      if (!mounted || requestVersion != _leaveCountRequestVersion) return;
      final count = requests
          .where((request) => request.status == 'pending')
          .length;
      if (count != _pendingLeaveRequestCount) {
        setState(() => _pendingLeaveRequestCount = count);
      }
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'pending leave request count',
        ),
      );
    }
  }

  void _returnToHome() {
    Navigator.of(context).pop();
    if (!mounted) return;
    setState(() {
      _selectedTab = 0;
      _onlyUnassigned = false;
    });
  }

  Future<void> _openTask(TaskRecord task) async {
    final service = widget.service;
    final dashboard = widget.dashboard;
    if (service == null || dashboard == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SupervisorTaskDetailsPage(
          task: task,
          dashboard: dashboard,
          service: service,
          onSaved: widget.onRetry,
          onBackPressed: _returnToHome,
          profile: widget.profile,
          email: widget.email,
          isSigningOut: widget.isSigningOut,
          onSignOut: widget.onSignOut,
          navigationItems: _navigationItems(),
        ),
      ),
    );
  }

  Future<void> _openCreateTask() async {
    final service = widget.service;
    if (service == null) return;
    final createdTask = await Navigator.of(context).push<TaskRecord>(
      MaterialPageRoute<TaskRecord>(
        builder: (_) => SupervisorCreateTaskPage(
          service: service,
          onBackPressed: _returnToHome,
          profile: widget.profile,
          email: widget.email,
          isSigningOut: widget.isSigningOut,
          onSignOut: widget.onSignOut,
          navigationItems: _navigationItems(),
        ),
      ),
    );
    if (createdTask == null || !mounted) return;

    await widget.onRetry();
    if (!mounted) return;
    setState(() {
      _selectedTab = 1;
      _taskFilter = 'Created';
      _onlyUnassigned = true;
      _taskSearch.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Task created. Open it to assign the team.'),
      ),
    );
  }

  void _openAssignmentQueue() {
    setState(() {
      _selectedTab = 1;
      _taskFilter = 'Created';
      _onlyUnassigned = true;
    });
  }

  Future<void> _openDateFilter() async {
    final result = await showDialog<_TaskDateFilterDialogResult>(
      context: context,
      builder: (_) => _TaskDateFilterDialog(initialFilter: _taskDateFilter),
    );
    if (result == null || !mounted) return;
    setState(() {
      _taskDateFilter = result.cleared ? null : result.filter;
      _selectedTab = 1;
    });
  }

  void _showNotifications() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notifications'),
        content: const Text(
          'There are no notifications available from the current data source.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _openLeaveRequests() {
    final service = widget.leaveRequestService;
    if (service == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Leave requests are not configured.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SupervisorLeaveRequestsPage(
          service: service,
          navigationDrawer: _navigationDrawer(),
        ),
      ),
    );
  }

  List<PrawahDrawerItem> _navigationItems() => [
    PrawahDrawerItem(
      label: 'Leave Requests',
      icon: Icons.event_note_outlined,
      onTap: _openLeaveRequests,
      badgeCount: _pendingLeaveRequestCount,
    ),
    PrawahDrawerItem(
      label: 'Create Task',
      icon: Icons.add_task,
      onTap: widget.isLoading ? () {} : _openCreateTask,
    ),
    PrawahDrawerItem(
      label: 'Analytics',
      icon: Icons.bar_chart_outlined,
      onTap: _openAnalytics,
    ),
  ];

  PrawahNavigationDrawer _navigationDrawer() => PrawahNavigationDrawer(
    displayName: widget.profile.displayName,
    email: widget.email,
    roleName: widget.profile.role.label,
    accentColor: const Color(0xFF7454A5),
    isSigningOut: widget.isSigningOut,
    onSignOut: widget.onSignOut,
    items: _navigationItems(),
  );

  void _showReportTab() => setState(() => _selectedTab = 3);

  void _setPendingReportCount(int count) {
    if (!mounted || count == _pendingReportCount) return;
    setState(() => _pendingReportCount = count);
  }

  void _openAnalytics() {
    final dashboard = widget.dashboard;
    if (dashboard == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Analytics are not available.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) {
          final scaffoldKey = GlobalKey<ScaffoldState>();
          return Scaffold(
            key: scaffoldKey,
            appBar: PrawahAppBar(
              floating: true,
              onBackPressed: () => Navigator.of(context).maybePop(),
              onMenuPressed: () => scaffoldKey.currentState?.openEndDrawer(),
            ),
            endDrawer: _navigationDrawer(),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Analytics',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: const Color(0xFF173B4A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(child: _ReportsTab(dashboard: dashboard)),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<TaskRecord?> _openTaskFromReport(TaskReport report) async {
    final service = widget.service;
    final reportService = widget.taskReportService;
    if (service == null || reportService == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Task creation is not configured.')),
      );
      return null;
    }
    final createdTask = await Navigator.of(context).push<TaskRecord>(
      MaterialPageRoute<TaskRecord>(
        builder: (_) => SupervisorCreateTaskPage(
          service: service,
          report: report,
          reportService: reportService,
          onBackPressed: () => Navigator.of(context).pop(),
          profile: widget.profile,
          email: widget.email,
          isSigningOut: widget.isSigningOut,
          onSignOut: widget.onSignOut,
          navigationItems: _navigationItems(),
        ),
      ),
    );
    if (createdTask != null && mounted) await widget.onRetry();
    return createdTask;
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = widget.dashboard;
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
        onNotificationsPressed: _showNotifications,
        floating: true,
      ),
      endDrawer: _navigationDrawer(),
      body: Column(
        children: [
          if (widget.signOutError != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: Theme.of(context).colorScheme.errorContainer,
              child: Text(
                widget.signOutError!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
            ),
          if (widget.error != null && dashboard != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onRetry,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: widget.isLoading && dashboard == null
                ? const Center(child: CircularProgressIndicator())
                : widget.error != null && dashboard == null
                ? _LoadError(message: widget.error!, onRetry: widget.onRetry)
                : dashboard == null
                ? _LoadError(
                    message: 'Supervisor dashboard data is unavailable.',
                    onRetry: widget.onRetry,
                  )
                : IndexedStack(
                    index: _selectedTab,
                    children: _buildTabs(dashboard),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: PrawahBottomNavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) {
          setState(() {
            _selectedTab = index;
            if (index != 1) _onlyUnassigned = false;
          });
        },
        destinations: [
          const PrawahNavigationDestination(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home,
            label: 'Home',
          ),
          const PrawahNavigationDestination(
            icon: Icons.assignment_outlined,
            selectedIcon: Icons.assignment,
            label: 'Tasks',
          ),
          const PrawahNavigationDestination(
            icon: Icons.groups_outlined,
            selectedIcon: Icons.groups,
            label: 'Workforce',
          ),
          PrawahNavigationDestination(
            icon: Icons.feedback_outlined,
            selectedIcon: Icons.feedback,
            label: 'Report',
            badgeCount: _pendingReportCount,
          ),
          const PrawahNavigationDestination(
            icon: Icons.person_outline,
            selectedIcon: Icons.person,
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  List<Widget> _buildTabs(SupervisorDashboardSnapshot dashboard) {
    final reportService = widget.taskReportService;
    return [
      _HomeTab(
        profile: widget.profile,
        dashboard: dashboard,
        onAssignNewTask: _openAssignmentQueue,
        onCreateTask: _openCreateTask,
        onShowReports: _showReportTab,
        onOpenTasks: () => setState(() => _selectedTab = 1),
        onOpenTask: _openTask,
      ),
      _TaskManagementTab(
        dashboard: dashboard,
        searchController: _taskSearch,
        filters: _taskFilters,
        selectedFilter: _taskFilter,
        onlyUnassigned: _onlyUnassigned,
        dateFilter: _taskDateFilter,
        onFilterChanged: (value) => setState(() {
          _taskFilter = value;
          _onlyUnassigned = false;
        }),
        onOpenDateFilter: _openDateFilter,
        onClearUnassigned: () => setState(() => _onlyUnassigned = false),
        onOpenTask: _openTask,
      ),
      _WorkforceTab(
        dashboard: dashboard,
        searchController: _workforceSearch,
        selectedRole: _workforceRole,
        onRoleChanged: (role) => setState(() => _workforceRole = role),
      ),
      if (reportService != null)
        SupervisorTaskReportsTab(
          service: reportService,
          onAccept: _openTaskFromReport,
          active: true,
          visible: _selectedTab == 3,
          onPendingCountChanged: _setPendingReportCount,
          navigationDrawer: _navigationDrawer(),
        )
      else
        const Center(child: Text('Task reports are not configured.')),
      _ProfileTab(
        profile: widget.profile,
        email: widget.email,
        isSigningOut: widget.isSigningOut,
        onSignOut: widget.onSignOut,
      ),
    ];
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({
    required this.profile,
    required this.dashboard,
    required this.onCreateTask,
    required this.onShowReports,
    required this.onAssignNewTask,
    required this.onOpenTasks,
    required this.onOpenTask,
  });

  final EmployeeProfile profile;
  final SupervisorDashboardSnapshot dashboard;
  final VoidCallback onCreateTask;
  final VoidCallback onShowReports;
  final VoidCallback onAssignNewTask;
  final VoidCallback onOpenTasks;
  final ValueChanged<TaskRecord> onOpenTask;

  @override
  Widget build(BuildContext context) {
    final name = profile.displayName ?? 'Supervisor';
    final tasks = [...dashboard.tasks]
      ..sort(
        (a, b) =>
            _dateValue(b.updatedAt ?? b.createdAt)
                .compareTo(_dateValue(a.updatedAt ?? a.createdAt)),
      );
    final total = tasks.length;
    final awaiting = tasks
        .where((task) => !_isFinalStatus(_status(task)))
        .where((task) => _isUnassigned(task, dashboard))
        .length;
    final inProgress = tasks
        .where((task) => _status(task) == 'in_progress')
        .length;
    final completed = tasks.where((task) => _isCompleted(_status(task))).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          key: const Key('supervisor-welcome-card'),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF102B50).withValues(alpha: .16),
                blurRadius: 18,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Transform.scale(
                    scale: 1.05,
                    child: Image.asset(
                      'assets/images/card_purple.png',
                      key: const Key('supervisor-welcome-card-background'),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome, $name',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const WelcomeRoleBadge(role: 'SUPERVISOR'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          key: const Key('supervisor-task-overview'),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFD5DBDD), width: 1),
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionHeader(title: 'Task overview'),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  const columns = 2;
                  const spacing = 8.0;
                  final cardWidth =
                      (constraints.maxWidth - spacing * (columns - 1)) /
                      columns;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      _StatCard(
                        width: cardWidth,
                        label: 'Total tasks',
                        value: total,
                        icon: Icons.assignment_outlined,
                        color: const Color(0xFF315D8C),
                      ),
                      _StatCard(
                        width: cardWidth,
                        label: 'Awaiting assignment',
                        value: awaiting,
                        icon: Icons.person_add_alt_1_outlined,
                        color: const Color(0xFFB36B19),
                      ),
                      _StatCard(
                        width: cardWidth,
                        label: 'In progress',
                        value: inProgress,
                        icon: Icons.sync_outlined,
                        color: const Color(0xFF347F8C),
                      ),
                      _StatCard(
                        width: cardWidth,
                        label: 'Completed',
                        value: completed,
                        icon: Icons.task_alt,
                        color: const Color(0xFF39805A),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          key: const Key('supervisor-quick-actions'),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFE0E5E8), width: 1),
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: _SectionHeader(title: 'Quick actions')),
                  const Icon(Icons.reorder, size: 18, color: Color(0xFF71808A)),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  const spacing = 8.0;
                  final width = (constraints.maxWidth - spacing * 2) / 3;
                  return Row(
                    children: [
                      _QuickActionButton(
                        key: const Key('quick-action-create-task'),
                        width: width,
                        label: 'Create Task',
                        icon: Icons.add,
                        onPressed: onCreateTask,
                      ),
                      const SizedBox(width: spacing),
                      _QuickActionButton(
                        key: const Key('quick-action-assign-task'),
                        width: width,
                        label: 'Assign Task',
                        icon: Icons.group_add_outlined,
                        onPressed: onAssignNewTask,
                      ),
                      const SizedBox(width: spacing),
                      _QuickActionButton(
                        key: const Key('quick-action-report'),
                        width: width,
                        label: 'Report',
                        icon: Icons.feedback_outlined,
                        onPressed: onShowReports,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            const Expanded(child: _SectionHeader(title: 'Recent tasks')),
            TextButton(onPressed: onOpenTasks, child: const Text('View all')),
          ],
        ),
        if (tasks.isEmpty)
          const _EmptyState(
            icon: Icons.assignment_outlined,
            title: 'No tasks yet',
            message: 'Tasks created in the system will appear here.',
          )
        else
          ...tasks
              .take(5)
              .map(
                (task) => _TaskCard(
                  task: task,
                  dashboard: dashboard,
                  showAssignmentDetails: false,
                  onTap: () => onOpenTask(task),
                ),
              ),
      ],
    );
  }
}

class _TaskManagementTab extends StatelessWidget {
  const _TaskManagementTab({
    required this.dashboard,
    required this.searchController,
    required this.filters,
    required this.selectedFilter,
    required this.onlyUnassigned,
    required this.dateFilter,
    required this.onFilterChanged,
    required this.onOpenDateFilter,
    required this.onClearUnassigned,
    required this.onOpenTask,
  });

  final SupervisorDashboardSnapshot dashboard;
  final TextEditingController searchController;
  final List<String> filters;
  final String selectedFilter;
  final bool onlyUnassigned;
  final _TaskDateFilter? dateFilter;
  final ValueChanged<String> onFilterChanged;
  final VoidCallback onOpenDateFilter;
  final VoidCallback onClearUnassigned;
  final ValueChanged<TaskRecord> onOpenTask;

  @override
  Widget build(BuildContext context) {
    return StatefulBuilder(
      builder: (context, setLocalState) {
        final query = searchController.text.trim().toLowerCase();
        final tasks =
            dashboard.tasks.where((task) {
              final status = _status(task);
              final filterMatches = _filterMatches(selectedFilter, status);
              final assignmentMatches =
                  !onlyUnassigned || _isUnassigned(task, dashboard);
              final dateMatches = _taskMatchesDateFilter(task, dateFilter);
              final textMatches =
                  query.isEmpty ||
                  [task.taskId, task.title, task.address]
                      .whereType<String>()
                      .any((text) => text.toLowerCase().contains(query));
              return filterMatches &&
                  assignmentMatches &&
                  dateMatches &&
                  textMatches;
            }).toList()..sort(
              (a, b) =>
                  _dateValue(b.updatedAt ?? b.createdAt)
                      .compareTo(_dateValue(a.updatedAt ?? a.createdAt)),
            );
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: TextField(
                controller: searchController,
                onChanged: (_) => setLocalState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search task ID, title, or location',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            searchController.clear();
                            setLocalState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                scrollDirection: Axis.horizontal,
                children: [
                  for (final filter in filters)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(filter),
                        selected: selectedFilter == filter,
                        onSelected: (_) => onFilterChanged(filter),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (dateFilter != null) ...[
                    Flexible(
                      child: Text(
                        _formatDateRange(
                          dateFilter!.startDate,
                          dateFilter!.endDate,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  TextButton.icon(
                    onPressed: onOpenDateFilter,
                    icon: const Icon(Icons.calendar_month_outlined, size: 19),
                    label: const Text('Filter by Date'),
                  ),
                ],
              ),
            ),
            if (onlyUnassigned)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Showing tasks awaiting a team assignment',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: onClearUnassigned,
                      child: const Text('Clear'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: tasks.isEmpty
                  ? const _EmptyState(
                      icon: Icons.search_off,
                      title: 'No matching tasks',
                      message: 'Try another search or choose a different status filter.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      itemCount: tasks.length,
                      itemBuilder: (context, index) => _TaskCard(
                        task: tasks[index],
                        dashboard: dashboard,
                        showAssignmentDetails: false,
                        onTap: () => onOpenTask(tasks[index]),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

enum _CalendarSelectionMode { singleDate, dateRange }

class _TaskDateFilterDialog extends StatefulWidget {
  const _TaskDateFilterDialog({this.initialFilter});

  final _TaskDateFilter? initialFilter;

  @override
  State<_TaskDateFilterDialog> createState() => _TaskDateFilterDialogState();
}

class _TaskDateFilterDialogState extends State<_TaskDateFilterDialog> {
  late _CalendarSelectionMode _mode;
  late DateTime _displayedMonth;
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialFilter;
    _mode = initial != null && initial.startDate != initial.endDate
        ? _CalendarSelectionMode.dateRange
        : _CalendarSelectionMode.singleDate;
    _startDate = initial?.startDate;
    _endDate = initial?.endDate;
    final initialDate = initial?.startDate ?? DateTime.now();
    _displayedMonth = DateTime(initialDate.year, initialDate.month);
  }

  void _selectDate(DateTime date) {
    setState(() {
      if (_mode == _CalendarSelectionMode.singleDate) {
        _startDate = date;
        _endDate = date;
      } else if (_startDate == null || _endDate != null) {
        _startDate = date;
        _endDate = null;
      } else if (date.isBefore(_startDate!)) {
        _endDate = _startDate;
        _startDate = date;
      } else {
        _endDate = date;
      }
    });
  }

  void _changeMonth(int offset) {
    final nextMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + offset,
    );
    if (nextMonth.year < 2000 || nextMonth.year > 2100) return;
    setState(() => _displayedMonth = nextMonth);
  }

  bool get _canApply =>
      _startDate != null &&
      (_mode == _CalendarSelectionMode.singleDate || _endDate != null);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = _dateOnly(DateTime.now());
    final firstOfMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month,
      1,
    );
    final offset = firstOfMonth.weekday % 7;
    final daysInMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + 1,
      0,
    ).day;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Filter by Date',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close calendar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              SegmentedButton<_CalendarSelectionMode>(
                segments: const [
                  ButtonSegment(
                    value: _CalendarSelectionMode.singleDate,
                    label: Text('Single date'),
                  ),
                  ButtonSegment(
                    value: _CalendarSelectionMode.dateRange,
                    label: Text('Date range'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  setState(() {
                    _mode = selection.first;
                    if (_mode == _CalendarSelectionMode.singleDate &&
                        _startDate != null) {
                      _endDate = _startDate;
                    } else if (_mode == _CalendarSelectionMode.dateRange) {
                      _endDate = null;
                    }
                  });
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => _changeMonth(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '${_monthName(_displayedMonth.month)} ${_displayedMonth.year}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () => _changeMonth(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Row(
                children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S'].map((day) {
                  return Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          day,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 42,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  childAspectRatio: 1.15,
                ),
                itemBuilder: (context, index) {
                  final dayNumber = index - offset + 1;
                  final inMonth = dayNumber >= 1 && dayNumber <= daysInMonth;
                  if (!inMonth) return const SizedBox.shrink();
                  final date = DateTime(
                    _displayedMonth.year,
                    _displayedMonth.month,
                    dayNumber,
                  );
                  final isStart =
                      _startDate != null && _sameDate(date, _startDate!);
                  final isEnd = _endDate != null && _sameDate(date, _endDate!);
                  final isSelectedDate =
                      _mode == _CalendarSelectionMode.singleDate && isStart;
                  final isRangeEndpoint =
                      _mode == _CalendarSelectionMode.dateRange &&
                      (isStart || isEnd);
                  final inRange =
                      _mode == _CalendarSelectionMode.dateRange &&
                      _startDate != null &&
                      _endDate != null &&
                      !date.isBefore(_startDate!) &&
                      !date.isAfter(_endDate!);
                  final isToday = _sameDate(date, now);
                  final selected = isSelectedDate || isRangeEndpoint;
                  return Padding(
                    padding: const EdgeInsets.all(2),
                    child: Material(
                      color: selected
                          ? theme.colorScheme.primary
                          : inRange
                          ? theme.colorScheme.primaryContainer
                          : Colors.transparent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _selectDate(date),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: isToday
                                ? Border.all(
                                    color: theme.colorScheme.primary,
                                    width: 1.5,
                                  )
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$dayNumber',
                            style: TextStyle(
                              color: selected
                                  ? theme.colorScheme.onPrimary
                                  : theme.colorScheme.onSurface,
                              fontWeight: selected || isToday
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (_mode == _CalendarSelectionMode.dateRange &&
                  _startDate != null &&
                  _endDate == null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Select an end date to apply the range.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 4,
                  children: [
                    if (widget.initialFilter != null)
                      TextButton(
                        onPressed: () => Navigator.pop(
                          context,
                          const _TaskDateFilterDialogResult.cleared(),
                        ),
                        child: const Text('Clear Filter'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: !_canApply
                          ? null
                          : () {
                              final start = _dateOnly(_startDate!);
                              final end =
                                  _mode == _CalendarSelectionMode.singleDate
                                  ? start
                                  : _dateOnly(_endDate!);
                              Navigator.pop(
                                context,
                                _TaskDateFilterDialogResult.applied(
                                  _TaskDateFilter(
                                    startDate: start,
                                    endDate: end,
                                  ),
                                ),
                              );
                            },
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkforceTab extends StatelessWidget {
  const _WorkforceTab({
    required this.dashboard,
    required this.searchController,
    required this.selectedRole,
    required this.onRoleChanged,
  });

  final SupervisorDashboardSnapshot dashboard;
  final TextEditingController searchController;
  final String selectedRole;
  final ValueChanged<String> onRoleChanged;

  static const _roles = ['All', 'Field Worker', 'Crew Leader', 'Inspector'];

  @override
  Widget build(BuildContext context) {
    return StatefulBuilder(
      builder: (context, setLocalState) {
        final query = searchController.text.trim().toLowerCase();
        final people = dashboard.workforce.where((person) {
          final roleName = _roleLabel(person.role);
          return (selectedRole == 'All' || selectedRole == roleName) &&
              (query.isEmpty ||
                  [person.displayName, person.municipalId, person.phone]
                      .whereType<String>()
                      .any((value) => value.toLowerCase().contains(query)));
        }).toList()..sort((a, b) => a.displayName.compareTo(b.displayName));
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: TextField(
                controller: searchController,
                onChanged: (_) => setLocalState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search name or Municipal ID',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                scrollDirection: Axis.horizontal,
                children: [
                  for (final role in _roles)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(role),
                        selected: selectedRole == role,
                        onSelected: (_) => onRoleChanged(role),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: people.isEmpty
                  ? const _EmptyState(
                      icon: Icons.groups_outlined,
                      title: 'No matching personnel',
                      message: 'Active and inactive workforce records will appear here.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      itemCount: people.length,
                      itemBuilder: (context, index) {
                        final person = people[index];
                        final assignedCount = dashboard.activeTaskCountFor(
                          person.id,
                        );
                        final availability = !person.access
                            ? 'Inactive'
                            : assignedCount == 0
                            ? 'Available'
                            : 'Busy';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          elevation: 1,
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: const Color(0xFFE7EEF6),
                                  foregroundColor: const Color(0xFF234A73),
                                  child: Icon(_roleIcon(person.role)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        person.displayName.isEmpty
                                            ? 'Unnamed staff member'
                                            : person.displayName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${_roleLabel(person.role)} · ${person.municipalId}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      if (person.phone != null) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          person.phone!,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                      const SizedBox(height: 7),
                                      Text(
                                        '$availability · $assignedCount active ${assignedCount == 1 ? 'task' : 'tasks'}',
                                        style: TextStyle(
                                          color: !person.access
                                              ? const Color(0xFF9A4A43)
                                              : assignedCount == 0
                                              ? const Color(0xFF39805A)
                                              : const Color(0xFF9A681A),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ReportsTab extends StatelessWidget {
  const _ReportsTab({required this.dashboard});

  final SupervisorDashboardSnapshot dashboard;

  @override
  Widget build(BuildContext context) {
    final statuses = <String, int>{};
    final priorities = <String, int>{};
    for (final task in dashboard.tasks) {
      final status = _displayStatus(task.status);
      statuses.update(status, (count) => count + 1, ifAbsent: () => 1);
      final priority = _capitalize(task.priority ?? 'Unspecified');
      priorities.update(priority, (count) => count + 1, ifAbsent: () => 1);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _SectionHeader(title: 'Operations reports'),
        const SizedBox(height: 8),
        Text(
          'Live summaries based on tasks currently stored in Supabase.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        _ReportSummaryCard(
          title: 'Task lifecycle',
          icon: Icons.alt_route,
          values: statuses,
          total: dashboard.tasks.length,
        ),
        const SizedBox(height: 12),
        _ReportSummaryCard(
          title: 'Priority distribution',
          icon: Icons.flag_outlined,
          values: priorities,
          total: dashboard.tasks.length,
        ),
        const SizedBox(height: 12),
        _ReportSummaryCard(
          title: 'Workforce',
          icon: Icons.groups_outlined,
          values: {
            'Field Workers': dashboard.workforce
                .where((p) => p.role == UserRole.fieldWorker)
                .length,
            'Crew Leaders': dashboard.workforce
                .where((p) => p.role == UserRole.crewLeader)
                .length,
            'Inspectors': dashboard.workforce
                .where((p) => p.role == UserRole.inspector)
                .length,
          },
          total: dashboard.workforce.length,
        ),
      ],
    );
  }
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({
    required this.profile,
    required this.email,
    required this.isSigningOut,
    required this.onSignOut,
  });

  final EmployeeProfile profile;
  final String? email;
  final bool isSigningOut;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return ProfileScreen(
      name: profile.displayName,
      role: profile.role,
      municipalId: profile.municipalId,
      email: email,
      phone: profile.phone,
      isSigningOut: isSigningOut,
      onSignOut: onSignOut,
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.dashboard,
    required this.onTap,
    this.showAssignmentDetails = true,
  });

  final TaskRecord task;
  final SupervisorDashboardSnapshot dashboard;
  final VoidCallback onTap;
  final bool showAssignmentDetails;

  @override
  Widget build(BuildContext context) {
    final workers = dashboard.peopleFor(task.taskId, 'worker');
    final leaders = dashboard.peopleFor(task.taskId, 'crew_leader');
    final inspectors = dashboard.peopleFor(task.taskId, 'inspector');
    final personById = dashboard.peopleById;
    final leader = leaders.isNotEmpty
        ? leaders.first
        : personById[task.assignedCrewLeaderId];
    final inspector = inspectors.isNotEmpty
        ? inspectors.first
        : personById[task.assignedInspectorId];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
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
                      task.title ?? 'Untitled task',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  _StatusChip(status: task.status),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Task ID: ${task.taskId}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 7),
              _InfoLine(
                icon: Icons.location_on_outlined,
                text: task.address ?? 'Location not provided',
              ),
              _InfoLine(
                icon: Icons.flag_outlined,
                text:
                    '${_capitalize(task.priority ?? 'Unspecified')} priority · Created ${_formatDate(task.createdAt)}',
              ),
              if (showAssignmentDetails) ...[
                const Divider(height: 18),
                _InfoLine(
                  icon: Icons.engineering_outlined,
                  text: 'Field workers: ${_names(workers)}',
                ),
                _InfoLine(
                  icon: Icons.groups_outlined,
                  text: 'Crew leader: ${leader?.displayName ?? 'Not assigned'}',
                ),
                _InfoLine(
                  icon: Icons.fact_check_outlined,
                  text:
                      'Inspector: ${inspector?.displayName ?? 'Not assigned'}',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SupervisorCreateTaskPage extends StatefulWidget {
  const SupervisorCreateTaskPage({
    super.key,
    required this.service,
    required this.onBackPressed,
    this.report,
    this.reportService,
    this.profile,
    this.email,
    this.isSigningOut = false,
    this.onSignOut,
    this.navigationItems = const [],
  });

  final SupervisorDashboardService service;
  final VoidCallback onBackPressed;
  final TaskReport? report;
  final TaskReportService? reportService;
  final EmployeeProfile? profile;
  final String? email;
  final bool isSigningOut;
  final Future<void> Function()? onSignOut;
  final List<PrawahDrawerItem> navigationItems;

  @override
  State<SupervisorCreateTaskPage> createState() =>
      _SupervisorCreateTaskPageState();
}

class _SupervisorCreateTaskPageState extends State<SupervisorCreateTaskPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _department = TextEditingController();
  final _taskType = TextEditingController();
  final _address = TextEditingController();
  final _description = TextEditingController();
  final _instructions = TextEditingController();
  String _priority = 'medium';
  DateTime? _startDate;
  DateTime? _dueDate;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final report = widget.report;
    if (report != null) {
      _title.text = report.title;
      _address.text = report.location;
      _description.text = report.description;
      _priority = report.priority;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _department.dispose();
    _taskType.dispose();
    _address.dispose();
    _description.dispose();
    _instructions.dispose();
    super.dispose();
  }

  String? _validateRequired(String? value, int maxLength) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'This field is required.';
    if (trimmed.length > maxLength) {
      return 'Use no more than $maxLength characters.';
    }
    return null;
  }

  Future<void> _selectStartDate() async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _startDate ?? today,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null && mounted) {
      setState(() {
        _startDate = selected;
        _error = null;
        if (_dueDate != null && _dueDate!.isBefore(selected)) {
          _dueDate = null;
        }
      });
    }
  }

  Future<void> _selectDueDate() async {
    final today = DateTime.now();
    final firstDate = _startDate ?? DateTime(2000);
    final selected = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _startDate ?? today,
      firstDate: firstDate,
      lastDate: DateTime(2100),
    );
    if (selected != null && mounted) {
      setState(() {
        _dueDate = selected;
        _error = null;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_startDate == null || _dueDate == null) {
      setState(() => _error = 'Start date and due date are required.');
      return;
    }
    if (_dueDate!.isBefore(_startDate!)) {
      setState(() => _error = 'Due date cannot be before start date.');
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final report = widget.report;
      final description = _description.text.trim().isEmpty
          ? null
          : _description.text.trim();
      final instructions = _instructions.text.trim().isEmpty
          ? null
          : _instructions.text.trim();
      final startDate = _formatDateForApi(_startDate!);
      final dueDate = _formatDateForApi(_dueDate!);
      final TaskRecord createdTask;
      if (report == null) {
        createdTask = await widget.service.createTask(
          title: _title.text.trim(),
          department: _department.text.trim(),
          taskType: _taskType.text.trim(),
          address: _address.text.trim(),
          description: description,
          instructions: instructions,
          priority: _priority,
          startDate: startDate,
          dueDate: dueDate,
        );
      } else {
        final reportService = widget.reportService;
        if (reportService == null) {
          setState(() {
            _error = 'Report review is not configured.';
            _isSaving = false;
          });
          return;
        }
        createdTask = await reportService.acceptReport(
          reportId: report.reportId,
          title: _title.text.trim(),
          department: _department.text.trim(),
          taskType: _taskType.text.trim(),
          address: _address.text.trim(),
          description: description,
          instructions: instructions,
          priority: _priority,
          startDate: startDate,
          dueDate: dueDate,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(createdTask);
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to create task. $error';
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
        onBackPressed: widget.onBackPressed,
        floating: true,
      ),
      endDrawer: PrawahNavigationDrawer(
        displayName: widget.profile?.displayName,
        email: widget.email,
        roleName: widget.profile?.role.label,
        accentColor: const Color(0xFF7454A5),
        isSigningOut: widget.isSigningOut,
        onSignOut: widget.onSignOut,
        items: widget.navigationItems,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Task information',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFF172E49),
              ),
            ),
            const SizedBox(height: 12),
            _TaskInputField(
              key: const Key('create-task-title'),
              controller: _title,
              label: 'Task title',
              maxLength: 200,
              validator: (value) => _validateRequired(value, 200),
            ),
            _TaskInputField(
              key: const Key('create-task-department'),
              controller: _department,
              label: 'Department',
              maxLength: 150,
              validator: (value) => _validateRequired(value, 150),
            ),
            _TaskInputField(
              key: const Key('create-task-task-type'),
              controller: _taskType,
              label: 'Task type',
              maxLength: 150,
              validator: (value) => _validateRequired(value, 150),
            ),
            _TaskInputField(
              key: const Key('create-task-address'),
              controller: _address,
              label: 'Full address',
              maxLength: 500,
              validator: (value) => _validateRequired(value, 500),
            ),
            DropdownButtonFormField<String>(
              key: const Key('create-task-priority'),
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
              onChanged: _isSaving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _priority = value);
                    },
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('create-task-start-date'),
              onPressed: _isSaving ? null : _selectStartDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                _startDate == null
                    ? 'Add start date'
                    : 'Start ${_formatDate(_startDate!.toIso8601String())}',
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('create-task-due-date'),
              onPressed: _isSaving ? null : _selectDueDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                _dueDate == null
                    ? 'Add due date'
                    : 'Due ${_formatDate(_dueDate!.toIso8601String())}',
              ),
            ),
            const SizedBox(height: 14),
            _TaskInputField(
              controller: _description,
              label: 'Description (optional)',
              maxLength: 5000,
              maxLines: 3,
            ),
            _TaskInputField(
              controller: _instructions,
              label: 'Field instructions (optional)',
              maxLength: 5000,
              maxLines: 3,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('create-task-submit'),
              onPressed: _isSaving ? null : _submit,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_task),
              label: const Text('Create task'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskInputField extends StatelessWidget {
  const _TaskInputField({
    super.key,
    required this.controller,
    required this.label,
    required this.maxLength,
    this.validator,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final int maxLength;
  final FormFieldValidator<String>? validator;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        validator: validator,
        maxLength: maxLength,
        maxLines: maxLines,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: maxLines > 1,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}

class SupervisorTaskDetailsPage extends StatefulWidget {
  const SupervisorTaskDetailsPage({
    super.key,
    required this.task,
    required this.dashboard,
    required this.service,
    required this.onSaved,
    required this.onBackPressed,
    this.profile,
    this.email,
    this.isSigningOut = false,
    this.onSignOut,
    this.navigationItems = const [],
  });

  final TaskRecord task;
  final SupervisorDashboardSnapshot dashboard;
  final SupervisorDashboardService service;
  final Future<void> Function() onSaved;
  final VoidCallback onBackPressed;
  final EmployeeProfile? profile;
  final String? email;
  final bool isSigningOut;
  final Future<void> Function()? onSignOut;
  final List<PrawahDrawerItem> navigationItems;

  @override
  State<SupervisorTaskDetailsPage> createState() =>
      _SupervisorTaskDetailsPageState();
}

class _SupervisorTaskDetailsPageState extends State<SupervisorTaskDetailsPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  SupervisorTaskDetails? _details;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  late Set<String> _workerIds;
  String? _crewLeaderId;
  String? _inspectorId;

  @override
  void initState() {
    super.initState();
    _workerIds = {};
    _crewLeaderId = widget.task.assignedCrewLeaderId;
    _inspectorId = widget.task.assignedInspectorId;
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final details = await widget.service
          .loadTaskDetails(widget.task.taskId)
          .timeout(const Duration(seconds: 25));
      if (!mounted) return;
      setState(() {
        _details = details;
        _workerIds = details.assignments
            .where((assignment) => assignment.role == 'worker')
            .map((assignment) => assignment.userId)
            .toSet();
        _crewLeaderId =
            details.assignments
                .where((assignment) => assignment.role == 'crew_leader')
                .map((assignment) => assignment.userId)
                .firstOrNull ??
            details.task.assignedCrewLeaderId;
        _inspectorId =
            details.assignments
                .where((assignment) => assignment.role == 'inspector')
                .map((assignment) => assignment.userId)
                .firstOrNull ??
            details.task.assignedInspectorId;
        _isLoading = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load task details. $error';
        _isLoading = false;
      });
    }
  }

  Future<void> _selectWorkers() async {
    final staff = widget.dashboard.workforce
        .where(
          (person) =>
              person.role == UserRole.fieldWorker &&
              (person.access || _workerIds.contains(person.id)),
        )
        .toList();
    final selected = Set<String>.from(_workerIds);
    var searchQuery = '';
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final filteredStaff = staff
              .where((person) => _matchesMemberSearch(person, searchQuery))
              .toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .72,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Select field workers',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, selected),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: TextField(
                      key: const Key('assignment-worker-search'),
                      decoration: const InputDecoration(
                        hintText: 'Search name or Municipal ID',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (value) =>
                          setSheetState(() => searchQuery = value),
                    ),
                  ),
                  Expanded(
                    child: filteredStaff.isEmpty
                        ? const Center(child: Text('No member found'))
                        : ListView(
                            children: [
                              for (final person in filteredStaff)
                                CheckboxListTile(
                                  value: selected.contains(person.id),
                                  title: Text(
                                    person.displayName.isEmpty
                                        ? 'Unnamed staff member'
                                        : person.displayName,
                                  ),
                                  subtitle: Text(
                                    '${person.municipalId} · ${person.role.label}'
                                    '${person.access ? '' : ' · Inactive (currently assigned)'}',
                                  ),
                                  onChanged: (checked) => setSheetState(() {
                                    if (checked == true) {
                                      selected.add(person.id);
                                    } else {
                                      selected.remove(person.id);
                                    }
                                  }),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result != null && mounted) setState(() => _workerIds = result);
  }

  Future<String?> _selectOne({
    required String title,
    required List<SupervisorPerson> people,
    required String? selectedId,
  }) async {
    var searchQuery = '';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final filteredPeople = people
              .where((person) => _matchesMemberSearch(person, searchQuery))
              .toList();
          return SimpleDialog(
            title: Text(title),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: TextField(
                  key: const Key('assignment-member-search'),
                  decoration: const InputDecoration(
                    hintText: 'Search name or Municipal ID',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) =>
                      setDialogState(() => searchQuery = value),
                ),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, ''),
                child: const Text('Unassigned'),
              ),
              if (filteredPeople.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No member found'),
                )
              else
                for (final person in filteredPeople)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, person.id),
                    child: Row(
                      children: [
                        Icon(
                          selectedId == person.id
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: const Color(0xFF234A73),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(person.displayName),
                              Text(
                                '${person.municipalId} · ${person.role.label}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _saveAssignments() async {
    final taskStatus = _status(_details?.task ?? widget.task);
    if (_isFinalStatus(taskStatus)) {
      setState(() {
        _error = 'Assignments cannot be changed after a task is completed.';
      });
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save assignment changes?'),
        content: const Text(
          'The task team will be updated and the previous assignments will be recorded in the assignment history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save assignments'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.service.saveAssignments(
        taskId: widget.task.taskId,
        workerIds: _workerIds.toList(),
        crewLeaderId: _crewLeaderId,
        inspectorId: _inspectorId,
      );
      await widget.onSaved();
      await _loadDetails();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Assignments saved.')));
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Unable to save assignments. $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    final people = {
      ...widget.dashboard.peopleById,
      if (details != null)
        for (final person in details.people) person.id: person,
    };
    final submitted = _isSubmitted(details?.task ?? widget.task);
    final assignmentsLocked = _isFinalStatus(
      _status(details?.task ?? widget.task),
    );
    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
        onBackPressed: widget.onBackPressed,
        floating: true,
      ),
      endDrawer: PrawahNavigationDrawer(
        displayName: widget.profile?.displayName,
        email: widget.email,
        roleName: widget.profile?.role.label,
        accentColor: const Color(0xFF7454A5),
        isSigningOut: widget.isSigningOut,
        onSignOut: widget.onSignOut,
        items: widget.navigationItems,
      ),
      body: _isLoading && details == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && details == null
          ? _LoadError(message: _error!, onRetry: _loadDetails)
          : details == null
          ? _LoadError(
              message: 'Task details are unavailable.',
              onRetry: _loadDetails,
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _TaskInformationCard(task: details.task),
                const SizedBox(height: 12),
                _AssignmentCard(
                  title: 'Field workers',
                  subtitle: assignmentsLocked
                      ? 'Locked because this task is finalized'
                      : _workerIds.isEmpty
                      ? 'No field workers assigned'
                      : '${_workerIds.length} assigned',
                  icon: Icons.engineering_outlined,
                  enabled: !assignmentsLocked,
                  onPressed: assignmentsLocked ? null : _selectWorkers,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (_workerIds.isEmpty)
                        const _PersonPill(name: 'Unassigned')
                      else
                        for (final id in _workerIds)
                          _PersonPill(
                            name: people[id]?.displayName ?? 'Staff member',
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _AssignmentCard(
                  title: 'Crew leader',
                  subtitle: assignmentsLocked
                      ? 'Locked because this task is finalized'
                      : people[_crewLeaderId]?.municipalId ??
                            'One crew leader can be assigned',
                  icon: Icons.groups_outlined,
                  enabled: !assignmentsLocked,
                  onPressed: assignmentsLocked
                      ? null
                      : () async {
                          final candidates = widget.dashboard.workforce
                              .where(
                                (person) =>
                                    person.role == UserRole.crewLeader &&
                                    (person.access ||
                                        person.id == _crewLeaderId),
                              )
                              .toList();
                          final result = await _selectOne(
                            title: 'Select crew leader',
                            people: candidates,
                            selectedId: _crewLeaderId,
                          );
                          if (result != null && mounted) {
                            setState(
                              () => _crewLeaderId = result.isEmpty
                                  ? null
                                  : result,
                            );
                          }
                        },
                  child: _PersonPill(
                    name: people[_crewLeaderId]?.displayName ?? 'Unassigned',
                  ),
                ),
                const SizedBox(height: 10),
                _AssignmentCard(
                  title: 'Inspector',
                  subtitle: assignmentsLocked
                      ? 'Locked because this task is finalized'
                      : submitted
                      ? 'Available after team submission'
                      : 'Locked until the team submits this task',
                  icon: Icons.fact_check_outlined,
                  enabled: !assignmentsLocked && submitted,
                  onPressed: !assignmentsLocked && submitted
                      ? () async {
                          final candidates = widget.dashboard.workforce
                              .where(
                                (person) =>
                                    person.role == UserRole.inspector &&
                                    (person.access ||
                                        person.id == _inspectorId),
                              )
                              .toList();
                          final result = await _selectOne(
                            title: 'Select inspector',
                            people: candidates,
                            selectedId: _inspectorId,
                          );
                          if (result != null && mounted) {
                            setState(
                              () =>
                                  _inspectorId = result.isEmpty ? null : result,
                            );
                          }
                        }
                      : null,
                  child: _PersonPill(
                    name: people[_inspectorId]?.displayName ?? 'Unassigned',
                  ),
                ),
                const SizedBox(height: 14),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: _isSaving || assignmentsLocked
                      ? null
                      : _saveAssignments,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: const Text('Save assignments'),
                ),
                const SizedBox(height: 22),
                _SectionHeader(
                  title: 'Task evidence',
                  trailing: '${details.evidence.length}',
                ),
                const SizedBox(height: 8),
                if (details.evidence.isEmpty)
                  const _EmptyState(
                    icon: Icons.photo_library_outlined,
                    title: 'No evidence submitted',
                    message: 'Task photographs will appear here when uploaded.',
                  )
                else
                  ...details.evidence.map(
                    (evidence) => _EvidenceCard(
                      evidence: evidence,
                      people: people,
                      service: widget.service,
                    ),
                  ),
                const SizedBox(height: 16),
                _SectionHeader(
                  title: 'Assignment history',
                  trailing: '${details.assignmentHistory.length}',
                ),
                const SizedBox(height: 8),
                if (details.assignmentHistory.isEmpty)
                  const _HistoryEmpty('No assignment changes recorded.')
                else
                  ...details.assignmentHistory.map(
                    (item) =>
                        _AssignmentHistoryTile(item: item, people: people),
                  ),
                const SizedBox(height: 16),
                _SectionHeader(
                  title: 'Task lifecycle',
                  trailing: '${details.statusHistory.length}',
                ),
                const SizedBox(height: 8),
                if (details.statusHistory.isEmpty)
                  const _HistoryEmpty('No status history recorded.')
                else
                  ...details.statusHistory.map(
                    (item) => _StatusHistoryTile(item: item, people: people),
                  ),
              ],
            ),
    );
  }
}

class _TaskInformationCard extends StatelessWidget {
  const _TaskInformationCard({required this.task});

  final TaskRecord task;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    task.title ?? 'Untitled task',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                _StatusChip(status: task.status),
              ],
            ),
            const SizedBox(height: 8),
            _InfoLine(icon: Icons.tag, text: 'Task ID: ${task.taskId}'),
            _InfoLine(
              icon: Icons.location_on_outlined,
              text: task.address ?? 'Location not provided',
            ),
            _InfoLine(
              icon: Icons.flag_outlined,
              text:
                  '${_capitalize(task.priority ?? 'Unspecified')} priority · Created ${_formatDate(task.createdAt)}',
            ),
            if (task.dueDate != null || task.dueAt != null)
              _InfoLine(
                icon: Icons.event_outlined,
                text: 'Due ${_formatDate(task.dueAt ?? task.dueDate)}',
              ),
            if ((task.description ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              const Divider(),
              Text(task.description!),
            ],
            if ((task.instructions ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Instructions: ${task.instructions}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  const _AssignmentCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
    required this.onPressed,
    this.enabled = true,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;
  final VoidCallback? onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: const Color(0xFF315D8C)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.edit_outlined,
                    color: enabled
                        ? const Color(0xFF315D8C)
                        : Theme.of(context).disabledColor,
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _EvidenceCard extends StatelessWidget {
  const _EvidenceCard({
    required this.evidence,
    required this.people,
    required this.service,
  });

  final TaskEvidence evidence;
  final Map<String, SupervisorPerson> people;
  final SupervisorDashboardService service;

  @override
  Widget build(BuildContext context) {
    final uploader = people[evidence.uploadedBy];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<String>(
            future: service.createEvidenceSignedUrl(evidence.imageStoragePath),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Container(
                  height: 180,
                  alignment: Alignment.center,
                  color: const Color(0xFFF0F3F7),
                  child: const Text('Image could not be loaded.'),
                );
              }
              if (!snapshot.hasData) {
                return const SizedBox(
                  height: 180,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Image.network(
                snapshot.data!,
                width: double.infinity,
                height: 220,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  height: 180,
                  alignment: Alignment.center,
                  color: const Color(0xFFF0F3F7),
                  child: const Text('Image could not be displayed.'),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  uploader == null
                      ? 'Uploaded by: Staff member'
                      : 'Uploaded by: ${uploader.displayName} · ${_roleLabel(uploader.role)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (evidence.capturedAddress != null)
                  _InfoLine(
                    icon: Icons.place_outlined,
                    text: evidence.capturedAddress!,
                  ),
                if (evidence.latitude != null && evidence.longitude != null)
                  _InfoLine(
                    icon: Icons.my_location,
                    text: '${evidence.latitude}, ${evidence.longitude}',
                  ),
                if (evidence.capturedAt != null)
                  _InfoLine(
                    icon: Icons.schedule,
                    text: 'Captured ${_formatDate(evidence.capturedAt)}',
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AssignmentHistoryTile extends StatelessWidget {
  const _AssignmentHistoryTile({required this.item, required this.people});

  final SupervisorAssignmentHistory item;
  final Map<String, SupervisorPerson> people;

  @override
  Widget build(BuildContext context) {
    final previous = people[item.previousUserId]?.displayName ?? 'Unassigned';
    final next = people[item.newUserId]?.displayName ?? 'Unassigned';
    final supervisor = people[item.changedBy]?.displayName ?? 'Supervisor';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Colors.white,
      child: ListTile(
        leading: const Icon(Icons.swap_horiz, color: Color(0xFF315D8C)),
        title: Text(
          '${_roleLabelForAssignment(item.assignmentRole)}: $previous → $next',
        ),
        subtitle: Text(
          'Changed by $supervisor · ${_formatDate(item.changedAt)}',
        ),
      ),
    );
  }
}

class _StatusHistoryTile extends StatelessWidget {
  const _StatusHistoryTile({required this.item, required this.people});

  final TaskStatusHistory item;
  final Map<String, SupervisorPerson> people;

  @override
  Widget build(BuildContext context) {
    final actor = people[item.changedBy]?.displayName ?? 'System or staff';
    final transition = item.previousStatus == null
        ? _displayStatus(item.newStatus)
        : '${_displayStatus(item.previousStatus)} → ${_displayStatus(item.newStatus)}';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Colors.white,
      child: ListTile(
        leading: const Icon(Icons.timeline, color: Color(0xFF315D8C)),
        title: Text(transition),
        subtitle: Text(
          [
            '$actor · ${_formatDate(item.changedAt)}',
            if ((item.reason ?? '').isNotEmpty) item.reason!,
            if ((item.notes ?? '').isNotEmpty) item.notes!,
          ].join('\n'),
        ),
      ),
    );
  }
}

class _ReportSummaryCard extends StatelessWidget {
  const _ReportSummaryCard({
    required this.title,
    required this.icon,
    required this.values,
    required this.total,
  });

  final String title;
  final IconData icon;
  final Map<String, int> values;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, color: const Color(0xFF315D8C)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text('$total'),
              ],
            ),
            const Divider(height: 22),
            for (final entry in values.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(child: Text(entry.key)),
                    Text(
                      '${entry.value}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            if (values.isEmpty)
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('No records available.'),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final double width;
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        color: Colors.white,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: color.withValues(alpha: .10),
                    foregroundColor: color,
                    child: Icon(icon, size: 20),
                  ),
                  Text(
                    '$value',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionButton extends StatefulWidget {
  const _QuickActionButton({
    super.key,
    required this.width,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final double width;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  State<_QuickActionButton> createState() => _QuickActionButtonState();
}

class _QuickActionButtonState extends State<_QuickActionButton> {
  static const _pressedColor = Color(0xFFE3E6E8);

  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final isNarrow = widget.width < 94;
    final isVeryNarrow = widget.width < 78;
    final circleSize = isVeryNarrow
        ? 22.0
        : isNarrow
        ? 26.0
        : 32.0;
    return SizedBox(
      width: widget.width,
      height: 60,
      child: Material(
        borderRadius: BorderRadius.circular(12),
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onPressed,
          onHighlightChanged: (highlighted) {
            if (_isPressed != highlighted) {
              setState(() => _isPressed = highlighted);
            }
          },
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            decoration: BoxDecoration(
              color: _isPressed ? _pressedColor : const Color(0xFFF7F9FA),
              border: Border.all(color: const Color(0xFFE0E5E8)),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF142B38).withValues(alpha: 0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            padding: EdgeInsets.symmetric(
              horizontal: isVeryNarrow
                  ? 2
                  : isNarrow
                  ? 4
                  : 8,
              vertical: 4,
            ),
            child: Row(
              children: [
                Container(
                  width: circleSize,
                  height: circleSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF9BAAB1)),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    widget.icon,
                    size: isNarrow ? 15 : 18,
                    color: const Color(0xFF172E49),
                  ),
                ),
                SizedBox(
                  width: isVeryNarrow
                      ? 2
                      : isNarrow
                      ? 4
                      : 7,
                ),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 2,
                    style: TextStyle(
                      color: const Color(0xFF172E49),
                      fontSize: isVeryNarrow
                          ? 10
                          : isNarrow
                          ? 11
                          : 12,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final normalized = _statusFromValue(status);
    final color = switch (normalized) {
      'completed' || 'verified' || 'closed' => const Color(0xFF39805A),
      'blocked' || 'cancelled' => const Color(0xFFAA514C),
      'in_progress' => const Color(0xFF347F8C),
      'inspection_pending' || 'submitted' => const Color(0xFF7963A7),
      _ => const Color(0xFF596D83),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _displayStatus(status),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF172E49),
            ),
          ),
        ),
        if (trailing != null)
          Text(trailing!, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF718196)),
          const SizedBox(width: 7),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _PersonPill extends StatelessWidget {
  const _PersonPill({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text(name),
      avatar: const Icon(Icons.person_outline, size: 16),
      backgroundColor: const Color(0xFFF0F4F8),
      side: BorderSide.none,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: Column(
        children: [
          Icon(icon, size: 38, color: const Color(0xFF8797AA)),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _HistoryEmpty extends StatelessWidget {
  const _HistoryEmpty(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    child: Padding(padding: const EdgeInsets.all(16), child: Text(message)),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 42,
              color: Color(0xFF8797AA),
            ),
            const SizedBox(height: 10),
            const Text(
              'Could not load data',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

bool _isUnassigned(TaskRecord task, SupervisorDashboardSnapshot dashboard) =>
    task.assignedCrewLeaderId == null &&
    task.assignedInspectorId == null &&
    dashboard.peopleFor(task.taskId, 'worker').isEmpty &&
    dashboard.peopleFor(task.taskId, 'crew_leader').isEmpty &&
    dashboard.peopleFor(task.taskId, 'inspector').isEmpty;

bool _isFinalStatus(String status) =>
    const {'completed', 'verified', 'closed', 'cancelled'}.contains(status);

bool _isCompleted(String status) =>
    const {'completed', 'verified', 'closed'}.contains(status);

bool _isSubmitted(TaskRecord task) =>
    task.submittedAt != null ||
    const {
      'submitted',
      'inspection_pending',
      'pending',
      'completed',
      'verified',
      'rework',
    }.contains(_status(task));

bool _filterMatches(String filter, String status) {
  if (filter == 'All') return true;
  return switch (filter) {
    'Created' => status == 'created',
    'Assigned' => status == 'assigned' || status == 'accepted',
    'In Progress' => status == 'in_progress',
    'Blocked' => status == 'blocked',
    'Submitted' => status == 'submitted',
    'Inspection' => status == 'inspection_pending',
    'Completed' => _isCompleted(status),
    _ => true,
  };
}

String _status(TaskRecord task) => _statusFromValue(task.status);

String _statusFromValue(String? status) => (status ?? 'unknown')
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[\s-]+'), '_');

String _displayStatus(String? status) {
  final value = _statusFromValue(status);
  return value
      .split('_')
      .map((part) => part.isEmpty ? part : _capitalize(part))
      .join(' ');
}

String _capitalize(String value) =>
    value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';

String _roleLabel(UserRole role) => switch (role) {
  UserRole.fieldWorker => 'Field Worker',
  UserRole.crewLeader => 'Crew Leader',
  UserRole.inspector => 'Inspector',
  UserRole.supervisor => 'Supervisor',
};

String _roleLabelForAssignment(String role) => switch (role) {
  'worker' => 'Field worker',
  'crew_leader' => 'Crew leader',
  'inspector' => 'Inspector',
  _ => _capitalize(role),
};

IconData _roleIcon(UserRole role) => switch (role) {
  UserRole.fieldWorker => Icons.engineering_outlined,
  UserRole.crewLeader => Icons.groups_outlined,
  UserRole.inspector => Icons.fact_check_outlined,
  UserRole.supervisor => Icons.admin_panel_settings_outlined,
};

String _names(List<SupervisorPerson> people) {
  if (people.isEmpty) return 'Not assigned';
  return people.map((person) => person.displayName).join(', ');
}

DateTime _dateValue(String? value) =>
    DateTime.tryParse(value ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);

bool _taskMatchesDateFilter(TaskRecord task, _TaskDateFilter? filter) {
  if (filter == null) return true;
  final date = _taskFilterDate(task);
  return date != null &&
      !date.isBefore(filter.startDate) &&
      !date.isAfter(filter.endDate);
}

DateTime? _taskFilterDate(TaskRecord task) {
  final createdAt = DateTime.tryParse(task.createdAt ?? '');
  if (createdAt != null) return _dateOnly(createdAt.toLocal());

  final dateOnly = task.dueDate?.trim();
  if (dateOnly != null && dateOnly.isNotEmpty) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateOnly);
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final day = int.parse(match.group(3)!);
      final parsedDate = DateTime(year, month, day);
      if (parsedDate.year == year &&
          parsedDate.month == month &&
          parsedDate.day == day) {
        return parsedDate;
      }
    }
  }

  final dueAt = DateTime.tryParse(task.dueAt ?? '');
  if (dueAt != null) return _dateOnly(dueAt.toLocal());
  return null;
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

bool _sameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _monthName(int month) => const [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
][month - 1];

String _formatDateRange(DateTime startDate, DateTime endDate) {
  if (_sameDate(startDate, endDate)) {
    return '${startDate.day} ${_shortMonthName(startDate.month)} ${startDate.year}';
  }
  if (startDate.year == endDate.year && startDate.month == endDate.month) {
    return '${startDate.day} ${_shortMonthName(startDate.month)} – '
        '${endDate.day} ${_shortMonthName(endDate.month)} ${endDate.year}';
  }
  return '${startDate.day} ${_shortMonthName(startDate.month)} ${startDate.year} – '
      '${endDate.day} ${_shortMonthName(endDate.month)} ${endDate.year}';
}

String _shortMonthName(int month) => const [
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
][month - 1];

String _formatDate(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  if (parsed == null) return 'Not available';
  final local = parsed.toLocal();
  final date =
      '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  if (value != null && value.length == 10) return date;
  return '$date ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

String _formatDateForApi(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

bool _matchesMemberSearch(SupervisorPerson person, String query) {
  final normalized = query.trim().toLowerCase();
  return normalized.isEmpty ||
      person.displayName.toLowerCase().contains(normalized) ||
      person.municipalId.toLowerCase().contains(normalized);
}
