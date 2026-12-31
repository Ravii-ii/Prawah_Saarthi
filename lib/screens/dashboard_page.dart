import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/app_notification.dart';
import '../models/task_dashboard_data.dart';
import '../models/supervisor_dashboard_data.dart';
import '../models/user_role.dart';
import '../services/authentication_service.dart';
import '../services/leave_request_service.dart';
import '../services/notification_service.dart';
import '../services/supervisor_dashboard_service.dart';
import '../services/task_dashboard_service.dart';
import '../services/task_report_service.dart';
import 'login_page.dart';
import 'employee_leave_requests_page.dart';
import 'notifications_page.dart';
import 'supervisor_dashboard_page.dart';
import 'task_reports_page.dart';
import 'task_details_page.dart';
import '../widgets/prawah_navigation.dart';
import '../widgets/profile_screen.dart';
import '../widgets/task_date_picker.dart';
import '../widgets/welcome_role_badge.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.authenticationService,
    this.taskDashboardService,
    this.supervisorDashboardService,
    this.leaveRequestService,
    this.notificationService,
    this.taskReportService,
  });

  final AuthenticationService authenticationService;
  final TaskDashboardService? taskDashboardService;
  final SupervisorDashboardService? supervisorDashboardService;
  final LeaveRequestService? leaveRequestService;
  final NotificationService? notificationService;
  final TaskReportService? taskReportService;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final StreamSubscription<void> _signedOutSubscription;
  StreamSubscription<List<AppNotification>>? _notificationsSubscription;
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
  List<AppNotification> _notifications = const [];

  int get _unreadNotificationCount =>
      _notifications.where((notification) => !notification.isRead).length;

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
    unawaited(_notificationsSubscription?.cancel());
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
      if (profile.role != UserRole.supervisor) {
        _watchNotifications(profile);
      }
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
          email: widget.authenticationService.userEmail,
          isSigningOut: _isSigningOut,
          onSignOut: _signOut,
          menuAccentColor: profile == null
              ? const Color(0xFF087D68)
              : _roleAccent(profile.role),
          navigationItems: [
            PrawahDrawerItem(
              label: 'Map',
              icon: Icons.map_outlined,
              onTap: _openMapPage,
            ),
            if (profile?.role == UserRole.crewLeader ||
                profile?.role == UserRole.inspector)
              PrawahDrawerItem(
                label: 'Request Leave',
                icon: Icons.event_available_outlined,
                onTap: _openLeaveRequests,
              ),
          ],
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
          navigationDrawer: _navigationDrawer(),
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
          notificationService: widget.notificationService,
          taskReportService: widget.taskReportService,
        ),
      ),
      (_) => false,
    );
  }

  void _watchNotifications(EmployeeProfile profile) {
    final service = widget.notificationService;
    if (service == null) return;
    unawaited(_notificationsSubscription?.cancel());
    _notificationsSubscription = service
        .watchNotifications(profile.userId)
        .listen(
          (notifications) {
            void updateNotifications() {
              if (!mounted) return;
              setState(() => _notifications = notifications);
            }

            if (WidgetsBinding.instance.schedulerPhase ==
                SchedulerPhase.persistentCallbacks) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => updateNotifications(),
              );
            } else {
              updateNotifications();
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'notification badge',
              ),
            );
          },
        );
  }

  Future<void> _openNotifications() async {
    final service = widget.notificationService;
    final profile = _employeeProfile;
    if (service == null || profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notifications are not configured.')),
      );
      return;
    }

    final notification = await Navigator.of(context).push<AppNotification>(
      MaterialPageRoute<AppNotification>(
        builder: (_) => NotificationsPage(
          recipientId: profile.userId,
          service: service,
          accentColor: _roleAccent(profile.role),
          navigationDrawer: _navigationDrawer(),
        ),
      ),
    );
    if (notification == null || !mounted) return;

    try {
      switch (notification.relatedItemType) {
        case 'task':
          await _openTaskDetails(notification.relatedItemId);
        case 'task_report':
          final reportService = widget.taskReportService;
          if (reportService == null) {
            throw FormatException('Task report service is not configured.');
          }
          final report = await reportService.loadMyReport(
            userId: profile.userId,
            reportId: notification.relatedItemId,
          );
          if (!mounted) return;
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => TaskReportDetailsPage(
                report: report,
                service: reportService,
                navigationDrawer: _navigationDrawer(),
              ),
            ),
          );
        case 'leave_request':
          final leaveService = widget.leaveRequestService;
          if (leaveService == null) {
            throw FormatException('Leave request service is not configured.');
          }
          final request = await leaveService.loadMyRequest(
            userId: profile.userId,
            requestId: notification.relatedItemId,
          );
          if (!mounted) return;
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => EmployeeLeaveNotificationDetailsPage(
                request: request,
                navigationDrawer: _navigationDrawer(),
              ),
            ),
          );
        default:
          throw FormatException(
            'Unsupported notification item: ${notification.relatedItemType}.',
          );
      }
    } on Exception catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'open notification item',
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open this notification.')),
      );
    }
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
        builder: (_) => EmployeeLeaveRequestsPage(
          profile: profile,
          service: service,
          navigationDrawer: _navigationDrawer(),
        ),
      ),
    );
  }

  void _openMapPage() {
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
            body: const _BackendUnavailablePage(
              title: 'Map',
              description:
                  'No authorized task-location data source is configured. '
                  'Locations are not available in this app yet.',
            ),
          );
        },
      ),
    );
  }

  List<PrawahDrawerItem> _navigationItems(UserRole? role) => [
    PrawahDrawerItem(
      label: 'Map',
      icon: Icons.map_outlined,
      onTap: _openMapPage,
    ),
    if (role == UserRole.crewLeader || role == UserRole.inspector)
      PrawahDrawerItem(
        label: 'Request Leave',
        icon: Icons.event_available_outlined,
        onTap: _openLeaveRequests,
      ),
  ];

  PrawahNavigationDrawer _navigationDrawer() {
    final profile = _employeeProfile;
    return PrawahNavigationDrawer(
      displayName:
          profile?.displayName ?? widget.authenticationService.userDisplayName,
      email: widget.authenticationService.userEmail,
      roleName: profile?.role.label,
      accentColor: profile == null
          ? const Color(0xFF087D68)
          : _roleAccent(profile.role),
      isSigningOut: _isSigningOut,
      onSignOut: _signOut,
      items: _navigationItems(profile?.role),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final role = _role;
    final isFieldWorker = role == UserRole.fieldWorker;
    final hasReportsTab =
        role == UserRole.crewLeader || role == UserRole.inspector;

    if (_isProfileLoading && _employeeProfile == null) {
      return Scaffold(
        key: _scaffoldKey,
        appBar: PrawahAppBar(
          onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          onNotificationsPressed: _openNotifications,
          unreadNotificationCount: _unreadNotificationCount,
          floating: true,
        ),
        endDrawer: PrawahNavigationDrawer(
          items: const [],
          displayName: widget.authenticationService.userDisplayName,
          email: widget.authenticationService.userEmail,
          roleName: UserRole.fromTrustedClaim(
            widget.authenticationService.roleClaim,
          )?.label,
          isSigningOut: _isSigningOut,
          onSignOut: _signOut,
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
        taskReportService: widget.taskReportService,
        email: widget.authenticationService.userEmail,
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
        onNotificationsPressed: _openNotifications,
        unreadNotificationCount: _unreadNotificationCount,
        floating: true,
      ),
      endDrawer: _navigationDrawer(),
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
          Expanded(
            child: IndexedStack(
              index: _selectedTab,
              children: _buildTabs(role),
            ),
          ),
        ],
      ),
      bottomNavigationBar: PrawahBottomNavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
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
          PrawahNavigationDestination(
            icon: isFieldWorker
                ? Icons.event_available_outlined
                : hasReportsTab
                ? Icons.feedback_outlined
                : Icons.map_outlined,
            selectedIcon: isFieldWorker
                ? Icons.event_available
                : hasReportsTab
                ? Icons.feedback
                : Icons.map,
            label: isFieldWorker
                ? 'Request Leave'
                : hasReportsTab
                ? 'Report'
                : 'Map',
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

  List<Widget> _buildTabs(UserRole? role) {
    final isFieldWorker = role == UserRole.fieldWorker;
    final hasReportsTab =
        role == UserRole.crewLeader || role == UserRole.inspector;
    final thirdTab = isFieldWorker
        ? _employeeProfile != null && widget.leaveRequestService != null
              ? EmployeeLeaveRequestsPage(
                  key: const ValueKey<String>('field-worker-leave-tab'),
                  profile: _employeeProfile!,
                  service: widget.leaveRequestService!,
                  active: _selectedTab == 2,
                  embedded: true,
                )
              : const _BackendUnavailablePage(
                  title: 'Request Leave',
                  description: 'Leave requests are not configured.',
                )
        : hasReportsTab
        ? _employeeProfile != null && widget.taskReportService != null
              ? EmployeeTaskReportsTab(
                  profile: _employeeProfile!,
                  service: widget.taskReportService!,
                  active: _selectedTab == 2,
                  navigationDrawer: _navigationDrawer(),
                )
              : const _BackendUnavailablePage(
                  title: 'Report',
                  description: 'Report submission is not configured.',
                )
        : const _BackendUnavailablePage(
            title: 'Map',
            description:
                'No authorized task-location data source is configured. '
                'Locations are not available in this app yet.',
          );
    return [
      _HomeTab(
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
      _TasksTab(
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
      thirdTab,
      _ProfileTab(
        authenticationService: widget.authenticationService,
        profile: _employeeProfile,
        isSigningOut: _isSigningOut,
        onSignOut: _signOut,
      ),
    ];
  }
}

Color _roleAccent(UserRole role) => switch (role) {
  UserRole.supervisor => const Color(0xFF7454A5),
  UserRole.fieldWorker => const Color(0xFFD57936),
  UserRole.crewLeader || UserRole.inspector => const Color(0xFF43856F),
};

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
        role?.label.toUpperCase() ??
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
                      const SizedBox(height: 12),
                      WelcomeRoleBadge(role: roleLabel),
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
    final todayInIndia = _indiaDateString(DateTime.now().toUtc());
    final tasks = assignedTasks
        .where(
          (entry) =>
              !overdueTaskIds.contains(entry.task.taskId) &&
              entry.task.startDate?.trim() == todayInIndia,
        )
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
    required this.navigationDrawer,
  });

  final List<EmployeeTask> tasks;
  final UserRole role;
  final Future<List<EmployeeTask>> Function(String taskId) onOpenTask;
  final Widget navigationDrawer;

  @override
  State<_OverdueTasksPage> createState() => _OverdueTasksPageState();
}

class _OverdueTasksPageState extends State<_OverdueTasksPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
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
      key: _scaffoldKey,
      appBar: PrawahAppBar(
        floating: true,
        onBackPressed: () => Navigator.of(context).maybePop(),
        onMenuPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      endDrawer: widget.navigationDrawer,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Overdue Tasks',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: const Color(0xFF173B4A),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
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
          TaskDatePicker(
            selectedDate: widget.selectedDate,
            rangeStart: widget.rangeStart,
            rangeEnd: widget.rangeEnd,
            today: today,
            onSelectDate: widget.onSelectDate,
            onSelectDateRange: widget.onSelectDateRange,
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

DateTime? _taskDueCalendarDate(TaskRecord task) {
  final deadline = _parseTaskDeadline(task);
  return deadline == null ? null : DateUtils.dateOnly(deadline.toLocal());
}

String _indiaDateString(DateTime utcInstant) {
  final indiaDate = utcInstant.add(const Duration(hours: 5, minutes: 30));
  return '${indiaDate.year.toString().padLeft(4, '0')}-'
      '${indiaDate.month.toString().padLeft(2, '0')}-'
      '${indiaDate.day.toString().padLeft(2, '0')}';
}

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
  const _ProfileTab({
    required this.authenticationService,
    required this.profile,
    required this.isSigningOut,
    required this.onSignOut,
  });

  final AuthenticationService authenticationService;
  final EmployeeProfile? profile;
  final bool isSigningOut;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return ProfileScreen(
      name: profile?.displayName ?? authenticationService.userDisplayName,
      role: profile?.role,
      municipalId: profile?.municipalId,
      email: authenticationService.userEmail,
      phone: profile?.phone,
      isSigningOut: isSigningOut,
      onSignOut: onSignOut,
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
