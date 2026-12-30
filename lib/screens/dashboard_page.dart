import 'dart:async';

import 'package:flutter/material.dart';

import '../models/task_dashboard_data.dart';
import '../models/supervisor_dashboard_data.dart';
import '../models/user_role.dart';
import '../services/authentication_service.dart';
import '../services/leave_request_service.dart';
import '../services/supervisor_dashboard_service.dart';
import '../services/task_dashboard_service.dart';
import 'login_page.dart';
import 'employee_leave_requests_page.dart';
import 'supervisor_dashboard_page.dart';
import 'task_details_page.dart';
import '../widgets/prawah_navigation.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.authenticationService,
    this.taskDashboardService,
    this.supervisorDashboardService,
    this.leaveRequestService,
  });

  final AuthenticationService authenticationService;
  final TaskDashboardService? taskDashboardService;
  final SupervisorDashboardService? supervisorDashboardService;
  final LeaveRequestService? leaveRequestService;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final StreamSubscription<void> _signedOutSubscription;
  bool _isSigningOut = false;
  bool _returningToLogin = false;
  int _selectedTab = 0;
  DateTime _tasksSelectedDate = DateUtils.dateOnly(DateTime.now());
  DateTime? _tasksRangeStart;
  DateTime? _tasksRangeEnd;
  String? _errorMessage;
  bool _isProfileLoading = true;
  bool _isTasksLoading = true;
  int _dashboardRequestVersion = 0;
  String? _profileError;
  String? _tasksError;
  EmployeeProfile? _employeeProfile;
  EmployeeDashboardData? _dashboardData;
  SupervisorDashboardSnapshot? _supervisorDashboard;

  UserRole? get _role => _employeeProfile?.role;

  void _selectTasksDate(DateTime date) {
    final selectedDate = DateUtils.dateOnly(date);
    setState(() {
      _tasksSelectedDate = selectedDate;
      _tasksRangeStart = null;
      _tasksRangeEnd = null;
    });
  }

  void _selectTasksDateRange(DateTimeRange range) {
    final rangeStart = DateUtils.dateOnly(range.start);
    final rangeEnd = DateUtils.dateOnly(range.end);
    if (DateUtils.isSameDay(rangeStart, rangeEnd)) {
      _selectTasksDate(rangeStart);
      return;
    }
    setState(() {
      _tasksSelectedDate = rangeStart;
      _tasksRangeStart = rangeStart;
      _tasksRangeEnd = rangeEnd;
    });
  }

  @override
  void initState() {
    super.initState();
    _signedOutSubscription = widget.authenticationService.signedOutEvents
        .listen((_) => _returnToLogin());
    unawaited(_loadDashboardData());
  }

  @override
  void dispose() {
    unawaited(_signedOutSubscription.cancel());
    super.dispose();
  }

  Future<void> _loadDashboardData() async {
    final requestVersion = ++_dashboardRequestVersion;
    final service = widget.taskDashboardService;
    if (service == null) {
      if (!mounted) return;
      setState(() {
        _profileError = 'Supabase dashboard service is not configured.';
        _tasksError = _profileError;
        _isProfileLoading = false;
        _isTasksLoading = false;
      });
      return;
    }

    setState(() {
      _isProfileLoading = _employeeProfile == null;
      _isTasksLoading = true;
      _profileError = null;
      _tasksError = null;
    });

    late final EmployeeProfile profile;
    try {
      profile = await service.loadEmployeeProfile().timeout(
        const Duration(seconds: 20),
      );
      if (!mounted || requestVersion != _dashboardRequestVersion) return;
      setState(() {
        _employeeProfile = profile;
        _isProfileLoading = false;
      });
    } on Exception catch (error, stackTrace) {
      _handleProfileLoadFailure(error, stackTrace, requestVersion);
      return;
    } on StateError catch (error, stackTrace) {
      _handleProfileLoadFailure(error, stackTrace, requestVersion);
      return;
    }

    if (profile.role == UserRole.supervisor) {
      final supervisorService = widget.supervisorDashboardService;
      if (supervisorService == null) {
        if (!mounted || requestVersion != _dashboardRequestVersion) return;
        setState(() {
          _tasksError = 'Supervisor dashboard service is not configured.';
          _isTasksLoading = false;
        });
        return;
      }
      try {
        final dashboard = await supervisorService.loadDashboard().timeout(
          const Duration(seconds: 30),
        );
        if (!mounted || requestVersion != _dashboardRequestVersion) return;
        setState(() {
          _supervisorDashboard = dashboard;
          _isTasksLoading = false;
        });
      } on Exception catch (error, stackTrace) {
        _handleTasksLoadFailure(error, stackTrace, requestVersion);
      } on StateError catch (error, stackTrace) {
        _handleTasksLoadFailure(error, stackTrace, requestVersion);
      }
      return;
    }

    try {
      final tasks = await service
          .loadAssignedTasks(profile)
          .timeout(const Duration(seconds: 20));
      if (!mounted || requestVersion != _dashboardRequestVersion) return;
      setState(() {
        _dashboardData = EmployeeDashboardData(
          role: profile.role,
          firstName: profile.firstName,
          lastName: profile.lastName,
          tasks: tasks,
        );
        _isTasksLoading = false;
      });
    } on Exception catch (error, stackTrace) {
      _handleTasksLoadFailure(error, stackTrace, requestVersion);
    } on StateError catch (error, stackTrace) {
      _handleTasksLoadFailure(error, stackTrace, requestVersion);
    }
  }

  Future<void> _refreshSupervisorDashboard() async {
    final service = widget.supervisorDashboardService;
    if (service == null) {
      if (!mounted) return;
      setState(() {
        _tasksError = 'Supervisor dashboard service is not configured.';
      });
      return;
    }

    final requestVersion = ++_dashboardRequestVersion;
    setState(() {
      _isTasksLoading = true;
      _tasksError = null;
    });
    try {
      final dashboard = await service.loadDashboard().timeout(
        const Duration(seconds: 30),
      );
      if (!mounted || requestVersion != _dashboardRequestVersion) return;
      setState(() {
        _supervisorDashboard = dashboard;
        _isTasksLoading = false;
      });
    } on Exception catch (error, stackTrace) {
      _handleTasksLoadFailure(error, stackTrace, requestVersion);
    } on StateError catch (error, stackTrace) {
      _handleTasksLoadFailure(error, stackTrace, requestVersion);
    }
  }

  void _handleProfileLoadFailure(
    Object error,
    StackTrace stackTrace,
    int requestVersion,
  ) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'employee home data',
      ),
    );
    if (!mounted || requestVersion != _dashboardRequestVersion) return;
    setState(() {
      _profileError = 'Unable to load your profile. $error';
      _tasksError = _profileError;
      _isProfileLoading = false;
      _isTasksLoading = false;
    });
  }

  void _handleTasksLoadFailure(
    Object error,
    StackTrace stackTrace,
    int requestVersion,
  ) {
    final isSupervisor = _role == UserRole.supervisor;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: isSupervisor
            ? 'supervisor dashboard data'
            : 'employee task assignments',
      ),
    );
    if (!mounted || requestVersion != _dashboardRequestVersion) return;
    setState(() {
      _tasksError = isSupervisor
          ? 'Unable to load supervisor dashboard data. $error'
          : 'Unable to load assigned tasks. $error';
      _isTasksLoading = false;
    });
  }

  Future<void> _openTaskDetails(String taskId) async {
    final service = widget.taskDashboardService;
    if (service == null) return;
    final profile = _employeeProfile;
    EmployeeTask? employeeTask;
    for (final entry in _dashboardData?.tasks ?? const <EmployeeTask>[]) {
      if (entry.task.taskId == taskId) {
        employeeTask = entry;
        break;
      }
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TaskDetailsPage(
          taskId: taskId,
          taskDashboardService: service,
          employeeProfile: profile,
          workerNames: employeeTask?.workerNames ?? const [],
          workerContacts: employeeTask?.workerContacts ?? const [],
          crewLeaderContact: employeeTask?.crewLeaderContact,
          crewLeaderName: employeeTask?.crewLeaderName,
          inspectorId: employeeTask?.inspectorId,
        ),
      ),
    );
    if (mounted) await _loadDashboardData();
  }

  void _openOverdueTasks(List<EmployeeTask> tasks) {
    final role = _role;
    if (role == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _OverdueTasksPage(
          tasks: tasks,
          role: role,
          onOpenTask: _openOverdueTaskDetails,
        ),
      ),
    );
  }

  Future<List<EmployeeTask>> _openOverdueTaskDetails(String taskId) async {
    await _openTaskDetails(taskId);
    return _findOverdueTasks(_dashboardData?.tasks ?? const []);
  }

  Future<void> _signOut() async {
    if (_isSigningOut) return;
    setState(() {
      _isSigningOut = true;
      _errorMessage = null;
    });

    try {
      await widget.authenticationService.signOut();
      if (mounted) _returnToLogin();
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'Supabase sign-out',
        ),
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to sign out. Please try again.';
        _isSigningOut = false;
      });
    }
  }

  void _returnToLogin() {
    if (!mounted || _returningToLogin) return;
    _returningToLogin = true;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => LoginPage(
          authenticationService: widget.authenticationService,
          taskDashboardService: widget.taskDashboardService,
          supervisorDashboardService: widget.supervisorDashboardService,
          leaveRequestService: widget.leaveRequestService,
        ),
      ),
      (_) => false,
    );
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const _BackendUnavailablePage(
          title: 'Notifications',
          description:
              'A notifications data source is not configured in this project. '
              'No sample notifications are shown.',
        ),
      ),
    );
  }

  void _openLeaveRequests() {
    final service = widget.leaveRequestService;
    final profile = _employeeProfile;
    if (service == null || profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Leave requests are not configured.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            EmployeeLeaveRequestsPage(profile: profile, service: service),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final role = _role;

    if (_isProfileLoading && _employeeProfile == null) {
      return Scaffold(
        key: _scaffoldKey,
        appBar: PrawahAppBar(
          onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
        ),
        endDrawer: PrawahNavigationDrawer(
          items: [
            PrawahDrawerItem(
              label: _isSigningOut ? 'Signing out...' : 'Sign out',
              icon: Icons.logout,
              onTap: _isSigningOut ? () {} : _signOut,
            ),
          ],
        ),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading your account...'),
            ],
          ),
        ),
      );
    }

    if (role == UserRole.supervisor) {
      return SupervisorDashboardPage(
        profile: _employeeProfile!,
        dashboard: _supervisorDashboard,
        isLoading: _isTasksLoading,
        error: _tasksError,
        isSigningOut: _isSigningOut,
        signOutError: _errorMessage,
        onRetry: _refreshSupervisorDashboard,
        onSignOut: _signOut,
        service: widget.supervisorDashboardService,
        leaveRequestService: widget.leaveRequestService,
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: PrawahNavigationDrawer(
        items: [
          PrawahDrawerItem(
            label: 'Dashboard',
            icon: Icons.space_dashboard_outlined,
            selected: _selectedTab == 0,
            onTap: () => setState(() => _selectedTab = 0),
          ),
          PrawahDrawerItem(
            label: 'Tasks',
            icon: Icons.assignment_outlined,
            selected: _selectedTab == 1,
            onTap: () => setState(() => _selectedTab = 1),
          ),
          PrawahDrawerItem(
            label: 'Map',
            icon: Icons.map_outlined,
            selected: _selectedTab == 2,
            onTap: () => setState(() => _selectedTab = 2),
          ),
          PrawahDrawerItem(
            label: 'Profile',
            icon: Icons.person_outline,
            selected: _selectedTab == 3,
            onTap: () => setState(() => _selectedTab = 3),
          ),
          if (role == UserRole.fieldWorker ||
              role == UserRole.crewLeader ||
              role == UserRole.inspector)
            PrawahDrawerItem(
              label: 'Request Leave',
              icon: Icons.event_available_outlined,
              onTap: _openLeaveRequests,
            ),
          PrawahDrawerItem(
            label: 'Notifications',
            icon: Icons.notifications_none,
            onTap: _openNotifications,
          ),
          PrawahDrawerItem(
            label: _isSigningOut ? 'Signing out...' : 'Sign out',
            icon: Icons.logout,
            onTap: _isSigningOut ? () {} : _signOut,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _errorMessage!,
                style: TextStyle(color: theme.colorScheme.error),
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(child: _buildSelectedTab(role)),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Stack(
          children: [
            NavigationBar(
              selectedIndex: _selectedTab,
              onDestinationSelected: (index) {
                setState(() {
                  _selectedTab = index;
                });
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  selectedIcon: Icon(Icons.space_dashboard),
                  label: 'Dashboard',
                ),
                NavigationDestination(
                  icon: Icon(Icons.assignment_outlined),
                  selectedIcon: Icon(Icons.assignment),
                  label: 'Tasks',
                ),
                NavigationDestination(
                  icon: Icon(Icons.map_outlined),
                  selectedIcon: Icon(Icons.map),
                  label: 'Map',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Profile',
                ),
              ],
            ),
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: SizedBox(
                height: 1,
                child: ColoredBox(color: Color(0xFFDDE3E1)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedTab(UserRole? role) {
    return switch (_selectedTab) {
      0 => _HomeTab(
        name:
            _employeeProfile?.displayName ??
            widget.authenticationService.userDisplayName,
        role: _role,
        dashboard: _dashboardData,
        isProfileLoading: _isProfileLoading,
        isTasksLoading: _isTasksLoading,
        error: _tasksError ?? _profileError,
        onRetry: _loadDashboardData,
        onOpenTask: _openTaskDetails,
        onOpenOverdueTasks: _openOverdueTasks,
      ),
      1 => _TasksTab(
        dashboard: _dashboardData,
        isLoading: _isTasksLoading,
        error: _tasksError ?? _profileError,
        selectedDate: _tasksSelectedDate,
        rangeStart: _tasksRangeStart,
        rangeEnd: _tasksRangeEnd,
        onRetry: _loadDashboardData,
        onSelectDate: _selectTasksDate,
        onSelectDateRange: _selectTasksDateRange,
        onOpenTask: _openTaskDetails,
      ),
      2 => const _BackendUnavailablePage(
        title: 'Map',
        description:
            'No authorized task-location data source is configured. '
            'Locations are not available in this app yet.',
      ),
      _ => _ProfileTab(
        authenticationService: widget.authenticationService,
        role: role,
      ),
    };
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({
    required this.name,
    required this.role,
    required this.dashboard,
    required this.isProfileLoading,
    required this.isTasksLoading,
    required this.error,
    required this.onRetry,
    required this.onOpenTask,
    required this.onOpenOverdueTasks,
  });

  final String? name;
  final UserRole? role;
  final EmployeeDashboardData? dashboard;
  final bool isProfileLoading;
  final bool isTasksLoading;
  final String? error;
  final Future<void> Function() onRetry;
  final ValueChanged<String> onOpenTask;
  final ValueChanged<List<EmployeeTask>> onOpenOverdueTasks;

  @override
  Widget build(BuildContext context) {
    final displayName = name?.trim().isNotEmpty == true
        ? name!.trim()
        : 'Signed-in user';
    final roleLabel =
        role?.label ??
        (isProfileLoading ? 'Loading your role…' : 'Role unavailable');
    final welcomeCardImage = switch (role) {
      UserRole.fieldWorker => 'assets/images/card_orange.png',
      UserRole.crewLeader => 'assets/images/card_green.png',
      UserRole.inspector => 'assets/images/card_blue.png',
      _ => null,
    };
    final overdueTasks = isTasksLoading
        ? const <EmployeeTask>[]
        : _findOverdueTasks(dashboard?.tasks ?? const []);

    return RefreshIndicator(
      onRefresh: onRetry,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          Card(
            key: const Key('welcome-card'),
            color: const Color(0xFF087D68),
            elevation: 0,
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Stack(
              children: [
                if (welcomeCardImage != null)
                  Positioned.fill(
                    child: Transform.scale(
                      scale: 1.05,
                      child: Image.asset(
                        welcomeCardImage,
                        key: const Key('welcome-card-background'),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                if (welcomeCardImage != null)
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Color(0x80000000),
                            Color(0x40000000),
                            Colors.transparent,
                          ],
                          stops: [0, 0.55, 1],
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome, $displayName',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        roleLabel,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _OverdueTasksSection(
            tasks: overdueTasks,
            onTap: () => onOpenOverdueTasks(overdueTasks),
          ),
          if (overdueTasks.isNotEmpty) const SizedBox(height: 22),
          _TodayTasksSection(
            dashboard: dashboard,
            isLoading: isTasksLoading,
            error: error,
            onRetry: onRetry,
            onOpenTask: onOpenTask,
          ),
        ],
      ),
    );
  }
}

class _OverdueTasksSection extends StatelessWidget {
  const _OverdueTasksSection({required this.tasks, required this.onTap});

  final List<EmployeeTask> tasks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    final oldestTask = tasks.first.task;
    final title = oldestTask.title?.trim().isNotEmpty == true
        ? oldestTask.title!.trim()
        : oldestTask.taskId;
    final dueDate = oldestTask.dueAt?.trim().isNotEmpty == true
        ? oldestTask.dueAt
        : oldestTask.dueDate;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const Key('overdue-section'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF0EC),
            border: Border.all(color: const Color(0xFFE9B8A8)),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${tasks.length} overdue ${tasks.length == 1 ? 'task' : 'tasks'}',
                      style: const TextStyle(
                        color: Color(0xFF9C2F12),
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$title, due ${_formatTaskDate(dueDate)}',
                      style: const TextStyle(
                        color: Color(0xFF51403B),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                key: const Key('view-overdue-tasks'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 14,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFF9C2F12),
                  borderRadius: BorderRadius.all(Radius.circular(32)),
                ),
                child: const Text(
                  'View',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodayTasksSection extends StatelessWidget {
  const _TodayTasksSection({
    required this.dashboard,
    required this.isLoading,
    required this.error,
    required this.onRetry,
    required this.onOpenTask,
  });

  final EmployeeDashboardData? dashboard;
  final bool isLoading;
  final String? error;
  final Future<void> Function() onRetry;
  final ValueChanged<String> onOpenTask;

  @override
  Widget build(BuildContext context) {
    final assignedTasks = dashboard?.tasks ?? const <EmployeeTask>[];
    final overdueTaskIds = _findOverdueTasks(assignedTasks)
        .map((entry) => entry.task.taskId)
        .toSet();
    final tasks = assignedTasks
        .where((entry) => !overdueTaskIds.contains(entry.task.taskId))
        .toList();
    final completedCount = tasks
        .where((entry) => _isCompletedTask(entry.task.status))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                "Today's Tasks",
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF173B4A),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: const Key('refresh-today-tasks'),
              tooltip: 'Refresh tasks',
              onPressed: isLoading ? null : onRetry,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (tasks.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '$completedCount of ${tasks.length} completed',
            style: const TextStyle(color: Color(0xFF465B65), fontSize: 14),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: completedCount / tasks.length,
              minHeight: 6,
              color: const Color(0xFF367C68),
              backgroundColor: const Color(0xFFE5ECEC),
            ),
          ),
          const SizedBox(height: 16),
        ] else
          const SizedBox(height: 12),
        if (isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (error != null)
          _ErrorNotice(message: error!, onRetry: onRetry)
        else if (dashboard != null && tasks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'No tasks assigned for today',
              style: TextStyle(color: Color(0xFF65737E)),
            ),
          )
        else if (dashboard != null)
          for (final entry in tasks) ...[
            _TaskCard(
              entry: entry,
              role: dashboard!.role,
              onTap: () => onOpenTask(entry.task.taskId),
            ),
            if (entry != tasks.last) const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _OverdueTasksPage extends StatefulWidget {
  const _OverdueTasksPage({
    required this.tasks,
    required this.role,
    required this.onOpenTask,
  });

  final List<EmployeeTask> tasks;
  final UserRole role;
  final Future<List<EmployeeTask>> Function(String taskId) onOpenTask;

  @override
  State<_OverdueTasksPage> createState() => _OverdueTasksPageState();
}

class _OverdueTasksPageState extends State<_OverdueTasksPage> {
  late List<EmployeeTask> _tasks;

  @override
  void initState() {
    super.initState();
    _tasks = widget.tasks;
  }

  Future<void> _openTask(String taskId) async {
    final updatedTasks = await widget.onOpenTask(taskId);
    if (!mounted) return;
    setState(() => _tasks = updatedTasks);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Overdue Tasks')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final entry in _tasks) ...[
            _TaskCard(
              entry: entry,
              role: widget.role,
              isOverdue: true,
              onTap: () => _openTask(entry.task.taskId),
            ),
            if (entry != _tasks.last) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: const TextStyle(color: Color(0xFFB42318))),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
        ),
      ],
    );
  }
}

class _TaskCard extends StatefulWidget {
  const _TaskCard({
    required this.entry,
    required this.role,
    required this.onTap,
    this.isOverdue = false,
  });

  final EmployeeTask entry;
  final UserRole role;
  final VoidCallback onTap;
  final bool isOverdue;

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard> {
  bool _isHovered = false;

  void _handleTap() {
    if (_isHovered) setState(() => _isHovered = false);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final role = widget.role;
    final isOverdue = widget.isOverdue;
    final task = entry.task;
    final normalizedStatus = (task.status ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s-]+'), '_');
    final displayStatus = isOverdue
        ? 'overdue'
        : role == UserRole.inspector && normalizedStatus == 'submitted'
        ? 'inspection_pending'
        : task.status;
    final statusLabel = _formatEmployeeTaskStatus(displayStatus, role: role);
    return MouseRegion(
      onEnter: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      onHover: (_) {
        if (!_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered) setState(() => _isHovered = false);
      },
      child: Card(
        color: isOverdue
            ? const Color(0xFFFDF3F2)
            : _isHovered
            ? const Color(0xFFEFEFEF)
            : Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isOverdue
                ? const Color(0xFFEBC4C1)
                : const Color(0xFFE5ECEC),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _handleTap,
          hoverColor: Colors.transparent,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            task.title?.isNotEmpty == true
                                ? task.title!
                                : task.taskId,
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
                        _EmployeeTaskStatusChip(
                          label: statusLabel,
                          status: displayStatus,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _TaskInfoLine(
                      icon: Icons.location_on_outlined,
                      label: task.address?.isNotEmpty == true
                          ? task.address!
                          : 'Address not provided',
                    ),
                    const SizedBox(height: 7),
                    _TaskInfoLine(
                      icon: Icons.event_outlined,
                      label:
                          'Due: ${_formatTaskDate(isOverdue ? task.dueAt ?? task.dueDate : task.dueDate ?? task.dueAt)}'
                          '${isOverdue ? ' (Overdue)' : ''}',
                      color: isOverdue ? const Color(0xFFB3261E) : null,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: _TaskInfoLine(
                            icon: Icons.flag_outlined,
                            label: 'Priority: ${_formatLabel(task.priority)}',
                            leading: _PriorityDot(priority: task.priority),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _handleTap,
                          icon: const Icon(Icons.open_in_new),
                          label: const Text('View Details'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (isOverdue)
                const Positioned(
                  left: 1,
                  top: 1,
                  bottom: 1,
                  width: 5,
                  child: ColoredBox(color: Color(0xFFC5352C)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmployeeTaskStatusChip extends StatelessWidget {
  const _EmployeeTaskStatusChip({required this.label, required this.status});

  final String label;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final normalized = (status ?? '').trim().toLowerCase().replaceAll(
      RegExp(r'[\s-]+'),
      '_',
    );
    final color = switch (normalized) {
      'overdue' => const Color(0xFFB3261E),
      'completed' || 'verified' || 'closed' => const Color(0xFF39805A),
      'inspection_pending' || 'submitted' => const Color(0xFF7963A7),
      'in_progress' => const Color(0xFF347F8C),
      _ => const Color(0xFF596D83),
    };
    if (normalized == 'overdue') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFBE3E1),
          border: Border.all(color: const Color(0xFFEBC4C1)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded, color: color, size: 14),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: normalized == 'overdue'
            ? const Color(0xFFFDF0EC)
            : color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _TaskInfoLine extends StatelessWidget {
  const _TaskInfoLine({
    required this.icon,
    required this.label,
    this.color,
    this.leading,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading ??
            Icon(icon, size: 17, color: color ?? const Color(0xFF087D68)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: color ?? const Color(0xFF465B65),
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

class _PriorityDot extends StatelessWidget {
  const _PriorityDot({required this.priority});

  final String? priority;

  @override
  Widget build(BuildContext context) {
    final normalized = (priority ?? '').trim().toLowerCase();
    final color = switch (normalized) {
      'low' => const Color(0xFF4CB565),
      'medium' => const Color(0xFFE5B53A),
      'high' => const Color(0xFFEC8332),
      'urgent' => const Color(0xFFD9534A),
      _ => const Color(0xFF65737E),
    };
    return SizedBox(
      width: 17,
      height: 17,
      child: Center(
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

class _TasksTab extends StatefulWidget {
  const _TasksTab({
    required this.dashboard,
    required this.isLoading,
    required this.error,
    required this.selectedDate,
    required this.rangeStart,
    required this.rangeEnd,
    required this.onRetry,
    required this.onSelectDate,
    required this.onSelectDateRange,
    required this.onOpenTask,
  });

  final EmployeeDashboardData? dashboard;
  final bool isLoading;
  final String? error;
  final DateTime selectedDate;
  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final Future<void> Function() onRetry;
  final ValueChanged<DateTime> onSelectDate;
  final ValueChanged<DateTimeRange> onSelectDateRange;
  final ValueChanged<String> onOpenTask;

  @override
  State<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<_TasksTab> {
  static final _firstStripDate = DateTime(1, 1, 1);
  static final _lastStripDate = DateTime(9999, 12, 31);
  static final _stripDayCount =
      DateTime.utc(9999, 12, 31).difference(DateTime.utc(1, 1, 1)).inDays + 1;
  static const _stripItemExtent = 66.0;

  bool _isAnimatingToDate = false;
  late final ScrollController _dateStripController = ScrollController(
    initialScrollOffset: _dateOffsetFor(
      widget.rangeStart ?? widget.selectedDate,
    ),
  );

  @override
  void dispose() {
    _dateStripController.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final selectedRange = await showDateRangePicker(
      context: context,
      initialDateRange: widget.rangeStart == null
          ? null
          : DateTimeRange(start: widget.rangeStart!, end: widget.rangeEnd!),
      firstDate: _firstStripDate,
      lastDate: _lastStripDate,
    );
    if (selectedRange == null || !mounted) return;
    final start = DateUtils.dateOnly(selectedRange.start);
    final end = DateUtils.dateOnly(selectedRange.end);
    if (DateUtils.isSameDay(start, end)) {
      widget.onSelectDate(start);
    } else {
      widget.onSelectDateRange(DateTimeRange(start: start, end: end));
    }
    _centerDateStripOn(start);
  }

  void _selectSingleDate(DateTime date) {
    final selectedDate = DateUtils.dateOnly(date);
    widget.onSelectDate(selectedDate);
    _centerDateStripOn(selectedDate);
  }

  void _centerDateStripOn(DateTime date) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_dateStripController.hasClients) return;
      final targetOffset = _dateOffsetFor(date);
      if ((_dateStripController.offset - targetOffset).abs() < 0.5) return;
      _isAnimatingToDate = true;
      try {
        await _dateStripController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeInOut,
        );
      } finally {
        _isAnimatingToDate = false;
      }
    });
  }

  bool _onDateStripScrollEnd(ScrollEndNotification notification) {
    if (widget.rangeStart != null ||
        _isAnimatingToDate ||
        !_dateStripController.hasClients) {
      return false;
    }
    final centeredIndex = (_dateStripController.offset / _stripItemExtent)
        .round()
        .clamp(0, _stripDayCount - 1)
        .toInt();
    final centeredDate = _dateAtStripIndex(centeredIndex);
    if (!DateUtils.isSameDay(centeredDate, widget.selectedDate)) {
      widget.onSelectDate(centeredDate);
    }
    _centerDateStripOn(centeredDate);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = widget.dashboard;
    final tasks = dashboard?.tasks ?? const <EmployeeTask>[];
    final selectedTasks =
        tasks.where((entry) {
          final dueDate = _taskDueCalendarDate(entry.task);
          if (dueDate == null) return false;
          final start = widget.rangeStart ?? widget.selectedDate;
          final end = widget.rangeEnd ?? widget.selectedDate;
          return !dueDate.isBefore(start) && !dueDate.isAfter(end);
        }).toList()..sort((first, second) {
          return _taskDeadline(first)!.compareTo(_taskDeadline(second)!);
        });
    final today = DateUtils.dateOnly(DateTime.now());
    final focusDate = widget.rangeStart ?? widget.selectedDate;
    final dateDescription = focusDate.isBefore(today)
        ? 'Showing past tasks'
        : focusDate.isAfter(today)
        ? "Showing upcoming tasks"
        : "Showing today's tasks";

    return RefreshIndicator(
      onRefresh: widget.onRetry,
      child: ListView(
        key: const PageStorageKey<String>('tasks-screen-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Tasks',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: const Color(0xFF173B4A),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          _TaskDatePickerCard(
            selectedDate: widget.selectedDate,
            rangeStart: widget.rangeStart,
            rangeEnd: widget.rangeEnd,
            today: today,
            controller: _dateStripController,
            onPickDateRange: _pickDateRange,
            onSelectDate: _selectSingleDate,
            onScrollEnd: _onDateStripScrollEnd,
          ),
          const SizedBox(height: 12),
          Text(
            dateDescription,
            style: const TextStyle(
              color: Color(0xFF465B65),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          if (widget.isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (widget.error != null)
            _ErrorNotice(message: widget.error!, onRetry: widget.onRetry)
          else if (dashboard != null && selectedTasks.isEmpty)
            const Text(
              'No tasks in this period',
              style: TextStyle(color: Color(0xFF65737E)),
            )
          else if (dashboard != null)
            for (final entry in selectedTasks) ...[
              _TaskCard(
                entry: entry,
                role: dashboard.role,
                onTap: () => widget.onOpenTask(entry.task.taskId),
              ),
              if (entry != selectedTasks.last) const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _TaskDatePickerCard extends StatelessWidget {
  const _TaskDatePickerCard({
    required this.selectedDate,
    required this.rangeStart,
    required this.rangeEnd,
    required this.today,
    required this.controller,
    required this.onPickDateRange,
    required this.onSelectDate,
    required this.onScrollEnd,
  });

  final DateTime selectedDate;
  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final DateTime today;
  final ScrollController controller;
  final VoidCallback onPickDateRange;
  final ValueChanged<DateTime> onSelectDate;
  final NotificationListenerCallback<ScrollEndNotification> onScrollEnd;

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
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('select-task-date'),
                    onPressed: onPickDateRange,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      rangeStart == null
                          ? 'Select Date · ${_formatLongCalendarDate(selectedDate)}'
                          : _formatCalendarDateRange(rangeStart!, rangeEnd!),
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF173B4A),
                      alignment: Alignment.centerLeft,
                      side: const BorderSide(color: Color(0xFFE5ECEC)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('select-task-today'),
                  onPressed: () => onSelectDate(today),
                  child: const Text('Today'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final sidePadding =
                    (constraints.maxWidth - _TasksTabState._stripItemExtent) /
                    2;
                return NotificationListener<ScrollEndNotification>(
                  onNotification: onScrollEnd,
                  child: SizedBox(
                    height: _TasksTabState._stripItemExtent,
                    child: ListView.builder(
                      key: const PageStorageKey<String>('task-date-strip'),
                      controller: controller,
                      scrollDirection: Axis.horizontal,
                      itemExtent: _TasksTabState._stripItemExtent,
                      padding: EdgeInsets.symmetric(horizontal: sidePadding),
                      itemCount: _TasksTabState._stripDayCount,
                      itemBuilder: (context, index) {
                        final date = _dateAtStripIndex(index);
                        return Center(
                          child: _TaskDateChip(
                            date: date,
                            isToday: DateUtils.isSameDay(date, today),
                            isSelected:
                                rangeStart == null &&
                                DateUtils.isSameDay(date, selectedDate),
                            isRangeStart:
                                rangeStart != null &&
                                DateUtils.isSameDay(date, rangeStart),
                            isRangeEnd:
                                rangeEnd != null &&
                                DateUtils.isSameDay(date, rangeEnd),
                            isInRange:
                                rangeStart != null &&
                                date.isAfter(rangeStart!) &&
                                date.isBefore(rangeEnd!),
                            onTap: () => onSelectDate(date),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskDateChip extends StatelessWidget {
  const _TaskDateChip({
    required this.date,
    required this.isToday,
    required this.isSelected,
    required this.isRangeStart,
    required this.isRangeEnd,
    required this.isInRange,
    required this.onTap,
  });

  final DateTime date;
  final bool isToday;
  final bool isSelected;
  final bool isRangeStart;
  final bool isRangeEnd;
  final bool isInRange;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isHighlighted = isSelected || isRangeStart || isRangeEnd;
    final color = isHighlighted ? Colors.white : const Color(0xFF465B65);
    final backgroundColor = isHighlighted
        ? const Color(0xFF087D68)
        : isInRange
        ? const Color(0xFFDDF2E5)
        : Colors.transparent;
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('task-date-${date.year}-${date.month}-${date.day}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 58,
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            border: Border.all(
              color: isHighlighted || isInRange
                  ? Colors.transparent
                  : const Color(0xFFE5ECEC),
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                isToday ? 'Today' : _weekdayAbbreviation(date.weekday),
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${date.day}',
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

DateTime _dateAtStripIndex(int index) {
  final utcDate = DateTime.utc(1, 1, 1).add(Duration(days: index));
  return DateTime(utcDate.year, utcDate.month, utcDate.day);
}

double _dateOffsetFor(DateTime date) {
  final dateIndex = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(1, 1, 1)).inDays;
  return dateIndex * _TasksTabState._stripItemExtent;
}

DateTime? _taskDueCalendarDate(TaskRecord task) {
  final deadline = _parseTaskDeadline(task);
  return deadline == null ? null : DateUtils.dateOnly(deadline.toLocal());
}

String _weekdayAbbreviation(int weekday) =>
    const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][weekday - 1];

String _formatLongCalendarDate(DateTime date) =>
    '${_weekdayAbbreviation(date.weekday)}, ${date.day} '
    '${_monthAbbreviation(date.month)} ${date.year}';

String _formatCalendarDateRange(DateTime start, DateTime end) {
  final startDate = DateUtils.dateOnly(start);
  final endDate = DateUtils.dateOnly(end);
  final startLabel =
      '${startDate.day} ${_monthAbbreviation(startDate.month)}'
      '${startDate.year == endDate.year ? '' : ' ${startDate.year}'}';
  return '$startLabel – ${endDate.day} ${_monthAbbreviation(endDate.month)} '
      '${endDate.year}';
}

String _monthAbbreviation(int month) => const [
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

String _formatTaskDate(String? value) {
  final date = DateTime.tryParse(value ?? '');
  if (date == null) return 'Not set';
  final local = date.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(local.day)}/${twoDigits(local.month)}/${local.year} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}

List<EmployeeTask> _findOverdueTasks(List<EmployeeTask> tasks) {
  final now = DateTime.now();
  final overdue = tasks.where((entry) {
    final task = entry.task;
    final dueAt = task.dueAt?.trim();
    final dueDate = task.dueDate?.trim();
    final deadline = DateTime.tryParse(
      dueAt?.isNotEmpty == true ? dueAt! : dueDate ?? '',
    );
    return deadline != null &&
        deadline.isBefore(now) &&
        !_isCompletedTask(task.status) &&
        !_hasTaskStarted(task);
  }).toList();
  overdue.sort((first, second) {
    final firstDeadline = _taskDeadline(first);
    final secondDeadline = _taskDeadline(second);
    if (firstDeadline == null) return 1;
    if (secondDeadline == null) return -1;
    return firstDeadline.compareTo(secondDeadline);
  });
  return overdue;
}

DateTime? _taskDeadline(EmployeeTask entry) {
  return _parseTaskDeadline(entry.task);
}

DateTime? _parseTaskDeadline(TaskRecord task) {
  final dueAt = task.dueAt?.trim();
  final dueDate = task.dueDate?.trim();
  return DateTime.tryParse(dueAt?.isNotEmpty == true ? dueAt! : dueDate ?? '');
}

bool _isCompletedTask(String? status) {
  final normalized = (status ?? '').trim().toLowerCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  return const {'completed', 'verified', 'closed'}.contains(normalized);
}

bool _hasTaskStarted(TaskRecord task) {
  final normalized = (task.status ?? '').trim().toLowerCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  if (const {
    'in_progress',
    'blocked',
    'submitted',
    'inspection_pending',
    'rework',
    'rejected',
    'verified',
    'completed',
    'closed',
  }.contains(normalized)) {
    return true;
  }
  return normalized == 'pending' &&
      (task.submittedAt?.trim().isNotEmpty == true ||
          task.blockedReason?.trim().isNotEmpty == true);
}

String _formatLabel(String? value) {
  if (value == null || value.trim().isEmpty) return 'Not set';
  return value
      .trim()
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .split(RegExp(r'\s+'))
      .map(
        (word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
      )
      .join(' ');
}

String _formatEmployeeTaskStatus(String? status, {required UserRole role}) {
  final normalized = (status ?? '').trim().toLowerCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  if (role == UserRole.inspector &&
      (normalized == 'inspection_pending' || normalized == 'submitted')) {
    return 'Inspection';
  }
  if (const {'completed', 'verified', 'closed'}.contains(normalized)) {
    return 'Completed';
  }
  return _formatLabel(status);
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({required this.authenticationService, required this.role});

  final AuthenticationService authenticationService;
  final UserRole? role;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Profile',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: const Color(0xFF173B4A),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        _ProfileValue(
          label: 'Name',
          value: authenticationService.userDisplayName,
        ),
        _ProfileValue(label: 'User ID', value: authenticationService.userId),
        _ProfileValue(label: 'Email', value: authenticationService.userEmail),
        _ProfileValue(label: 'Role', value: role?.label),
        const _ProfileValue(
          label: 'Department',
          value: null,
          unavailableHint: 'Not provided by the current backend integration',
        ),
        const _ProfileValue(
          label: 'Assigned jurisdiction',
          value: null,
          unavailableHint: 'Not provided by the current backend integration',
        ),
        const _ProfileValue(
          label: 'Permissions',
          value: null,
          unavailableHint: 'No permissions endpoint or claim is configured',
        ),
      ],
    );
  }
}

class _ProfileValue extends StatelessWidget {
  const _ProfileValue({
    required this.label,
    required this.value,
    this.unavailableHint,
  });

  final String label;
  final String? value;
  final String? unavailableHint;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5ECEC)),
      ),
      child: ListTile(
        title: Text(label),
        subtitle: Text(
          value ?? unavailableHint ?? 'Not available',
          style: TextStyle(
            color: value == null
                ? const Color(0xFF65737E)
                : const Color(0xFF173B4A),
          ),
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5ECEC)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: const Color(0xFF087D68)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFF173B4A),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(message, style: const TextStyle(height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackendUnavailablePage extends StatelessWidget {
  const _BackendUnavailablePage({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: _NoticeCard(
            icon: Icons.cloud_off_outlined,
            title: '$title unavailable',
            message: description,
          ),
        ),
      ),
    );
  }
}
