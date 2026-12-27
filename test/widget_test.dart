import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:prawah_sarthi/models/task_dashboard_data.dart';
import 'package:prawah_sarthi/screens/dashboard_page.dart';
import 'package:prawah_sarthi/screens/task_details_page.dart';
import 'package:prawah_sarthi/screens/login_page.dart';
import 'package:prawah_sarthi/services/authentication_service.dart';
import 'package:prawah_sarthi/models/user_role.dart';
import 'package:prawah_sarthi/services/task_dashboard_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthApiException;

void main() {
  testWidgets(
    'login validates required fields and toggles password visibility',
    (tester) async {
      final internetConnection = _testInternetConnection();
      await tester.pumpWidget(
        MaterialApp(home: LoginPage(internetConnection: internetConnection)),
      );

      expect(find.text('Prawah Saarthi'), findsOneWidget);
      expect(_passwordField(tester).obscureText, isTrue);

      await tester.ensureVisible(find.byKey(const Key('login-button')));
      await tester.tap(find.byKey(const Key('login-button')));
      await tester.pump();

      expect(
        find.text('Please enter your Email / Municipal ID.'),
        findsOneWidget,
      );
      expect(find.text('Please enter your password.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('toggle-password-visibility')));
      await tester.pump();
      expect(_passwordField(tester).obscureText, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await internetConnection.dispose();
    },
  );

  testWidgets('invalid credentials keep the user on the login screen', (
    tester,
  ) async {
    final internetConnection = _testInternetConnection();
    final authenticationService = _FakeAuthenticationService(
      rejectSignIn: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authenticationService: authenticationService,
          internetConnection: internetConnection,
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('identity-field')),
      'field.worker@example.com',
    );
    await tester.enterText(find.byKey(const Key('password-field')), 'wrong');
    await tester.ensureVisible(find.byKey(const Key('login-button')));
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Invalid Email / Municipal ID or Password.'),
      findsOneWidget,
    );
    expect(find.byType(DashboardPage), findsNothing);
    expect(authenticationService.lastIdentity, 'field.worker@example.com');

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
    await internetConnection.dispose();
  });

  testWidgets('valid Work ID signs in and sign-out returns to login', (
    tester,
  ) async {
    final internetConnection = _testInternetConnection();
    final authenticationService = _FakeAuthenticationService(
      displayName: 'Asha Sharma',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          authenticationService: authenticationService,
          internetConnection: internetConnection,
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('identity-field')),
      '  WRK-001  ',
    );
    await tester.enterText(find.byKey(const Key('password-field')), '  pass  ');
    await tester.ensureVisible(find.byKey(const Key('login-button')));
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardPage), findsOneWidget);
    expect(find.text('Role unavailable'), findsOneWidget);
    expect(find.text('Welcome, Asha Sharma'), findsOneWidget);
    expect(authenticationService.lastIdentity, 'WRK-001');
    expect(authenticationService.lastPassword, '  pass  ');

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
    await internetConnection.dispose();
  });

  testWidgets('accepts all supported Municipal ID prefixes', (tester) async {
    final internetConnection = _testInternetConnection();
    await tester.pumpWidget(
      MaterialApp(home: LoginPage(internetConnection: internetConnection)),
    );

    for (final municipalId in ['WRK-001', 'INS-001', 'SUP-001', 'CL-001']) {
      await tester.enterText(
        find.byKey(const Key('identity-field')),
        municipalId,
      );
      await tester.pump();
      expect(
        find.text(
          'Enter a valid email address or Municipal ID '
          '(e.g. WRK-001, INS-001, SUP-001, or CL-001).',
        ),
        findsNothing,
      );
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await internetConnection.dispose();
  });

  testWidgets('worker sees assigned task and crew leader', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'worker',
    );
    final pendingTasks = Completer<List<EmployeeTask>>();
    final taskService = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.fieldWorker,
        firstName: 'Asha',
        lastName: 'Sharma',
        tasks: [
          EmployeeTask(
            task: TaskRecord(
              taskId: 'TASK-001',
              title: 'Clear blocked drain',
              description: 'Remove accumulated debris from the drain.',
              taskType: 'Drain cleaning',
              serviceType: 'Maintenance',
              address: '12 Main Road',
              priority: 'High',
              dueAt: '2026-12-28T09:00:00Z',
              dueDate: '2026-12-29',
              status: 'Blocked',
              assignedCrewLeaderId: 'leader-1',
              assignedInspectorId: 'inspector-9',
              inspectionRemarks:
                  'Inspector asked the team to recheck the drain.',
            ),
            crewLeaderName: 'Ravi Singh',
            crewLeaderAssigned: true,
            inspectorId: 'inspector-9',
            workerNames: ['Mina Patel'],
            workerContacts: [
              EmployeeContact(
                name: 'Mina Patel',
                municipalId: 'WRK-021',
                phone: '+91 90000 00021',
              ),
            ],
            crewLeaderContact: EmployeeContact(
              name: 'Ravi Singh',
              municipalId: 'CL-001',
              phone: '+91 90000 00001',
            ),
          ),
        ],
      ),
      pendingTasks: pendingTasks,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          authenticationService: authenticationService,
          taskDashboardService: taskService,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Field Worker'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pendingTasks.complete(taskService.dashboard.tasks);
    await tester.pumpAndSettle();

    expect(find.text('Field Worker'), findsOneWidget);
    expect(find.text('Role: Field Worker'), findsNothing);
    expect(find.text('Online'), findsNothing);
    expect(find.text('Welcome, Asha Sharma'), findsOneWidget);
    expect(find.byKey(const Key('welcome-card')), findsOneWidget);
    expect(find.text('Work Summary'), findsOneWidget);
    expect(find.text("Today's Tasks"), findsOneWidget);
    expect(find.textContaining('Completed includes Verified'), findsNothing);
    expect(find.text('Clear blocked drain'), findsOneWidget);
    expect(find.text('Due: 29/12/2026 00:00'), findsOneWidget);
    expect(find.text('Crew leader: Ravi Singh'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(2));
    expect(find.text('0'), findsOneWidget);
    expect(taskService.dashboardLoadCount, 1);

    await tester.ensureVisible(find.byKey(const Key('refresh-today-tasks')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('refresh-today-tasks')));
    await tester.pumpAndSettle();
    expect(taskService.dashboardLoadCount, 2);

    await tester.ensureVisible(find.text('View Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailsPage), findsOneWidget);
    expect(
      tester.widget<TaskDetailsPage>(find.byType(TaskDetailsPage)).workerNames,
      ['Mina Patel'],
    );
    expect(taskService.requestedTaskId, 'TASK-001');
    expect(find.text('12 Main Road'), findsOneWidget);
    expect(
      find.text('Remove accumulated debris from the drain.'),
      findsOneWidget,
    );
    expect(find.text('Inspector Feedback'), findsOneWidget);
    expect(
      find.text('Inspector asked the team to recheck the drain.'),
      findsOneWidget,
    );
    expect(find.textContaining('Mina Patel'), findsOneWidget);
    expect(find.text('WRK-021'), findsOneWidget);
    expect(find.text('+91 90000 00001'), findsOneWidget);
    expect(find.text('CL-001'), findsOneWidget);
    expect(find.text('Task Information'), findsNothing);
    expect(find.text('Task Status & Timeline'), findsNothing);
    expect(find.text('Start Task'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('crew leader sees assigned workers on tasks', (tester) async {
    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'crew_leader',
    );
    final taskService = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.crewLeader,
        firstName: 'Ravi',
        lastName: 'Singh',
        tasks: [
          EmployeeTask(
            task: TaskRecord(
              taskId: 'TASK-002',
              title: 'Inspect drainage line',
              taskType: 'Inspection',
              serviceType: 'Drainage',
              address: 'Park Avenue',
              priority: 'Normal',
              status: 'In Progress',
            ),
            crewLeaderName: null,
            crewLeaderAssigned: true,
            workerNames: ['Mina Patel', 'Dev Kumar', 'Rani Shah'],
            workerContacts: [
              EmployeeContact(
                name: 'Mina Patel',
                municipalId: 'WRK-021',
                phone: '+91 90000 00021',
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          authenticationService: authenticationService,
          taskDashboardService: taskService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Workers: Mina Patel, Dev Kumar, Rani Shah'),
      findsOneWidget,
    );
    expect(find.text('Crew Leader'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('inspector sees crew leader and inspection actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'inspector',
    );
    final service = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.inspector,
        firstName: 'Neha',
        lastName: 'Verma',
        tasks: [
          EmployeeTask(
            task: TaskRecord(
              taskId: 'TASK-INSPECT',
              title: 'Drainage Cleaning',
              address: 'Sector 5, Dehradun',
              status: 'submitted',
              taskFeedback: 'Crew members cleared the drainage line.',
            ),
            crewLeaderName: 'Ravi Singh',
            crewLeaderAssigned: true,
            workerNames: ['Mina Patel'],
            workerContacts: [
              EmployeeContact(
                name: 'Mina Patel',
                municipalId: 'WRK-021',
                phone: '+91 90000 00021',
              ),
            ],
            crewLeaderContact: EmployeeContact(
              name: 'Ravi Singh',
              municipalId: 'CL-001',
              phone: '+91 90000 00001',
            ),
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          authenticationService: authenticationService,
          taskDashboardService: service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Crew leader: Ravi Singh'), findsOneWidget);
    expect(find.text('Status: Inspection Pending'), findsOneWidget);
    await tester.ensureVisible(find.text('View Details'));
    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();

    expect(find.text('Inspection Pending'), findsOneWidget);
    expect(find.text('Crew Leader'), findsOneWidget);
    expect(find.text('Ravi Singh'), findsOneWidget);
    expect(find.text('Task feedback'), findsNothing);
    expect(find.text('Team Feedback'), findsOneWidget);
    expect(find.text('Add Inspection Evidence'), findsOneWidget);
    expect(find.text('+91 90000 00001'), findsOneWidget);
    await tester.tap(find.text('Assigned field workers'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Phone: +91 90000 00021'), findsOneWidget);
    expect(find.byKey(const Key('inspection-remarks-field')), findsOneWidget);
    expect(find.byKey(const Key('rework-task-button')), findsOneWidget);
    expect(find.byKey(const Key('verify-task-button')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('crew leader can view assigned worker contact details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.crewLeader,
        firstName: 'Ravi',
        lastName: 'Singh',
        tasks: [
          EmployeeTask(
            task: TaskRecord(
              taskId: 'TASK-DETAIL',
              title: 'Inspect drain',
              status: 'created',
              inspectionRemarks: 'Recheck the debris beside the inlet.',
            ),
            crewLeaderName: 'Ravi Singh',
            crewLeaderAssigned: true,
            inspectorId: 'inspector-9',
            workerNames: ['Mina Patel'],
            workerContacts: [
              EmployeeContact(
                name: 'Mina Patel',
                municipalId: 'WRK-021',
                phone: '+91 90000 00021',
              ),
            ],
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TaskDetailsPage(
          taskId: 'TASK-DETAIL',
          taskDashboardService: service,
          employeeProfile: const EmployeeProfile(
            userId: 'leader-1',
            role: UserRole.crewLeader,
            firstName: 'Ravi',
            lastName: 'Singh',
          ),
          workerNames: const ['Mina Patel'],
          workerContacts: const [
            EmployeeContact(
              name: 'Mina Patel',
              municipalId: 'WRK-021',
              phone: '+91 90000 00021',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Inspector Feedback'), findsOneWidget);
    expect(find.text('Recheck the debris beside the inlet.'), findsOneWidget);
    await tester.tap(find.text('Assigned field workers'));
    await tester.pumpAndSettle();
    expect(find.text('Mina Patel'), findsOneWidget);
    await tester.tap(find.byTooltip('View Mina Patel details'));
    await tester.pumpAndSettle();
    expect(find.text('+91 90000 00021'), findsOneWidget);
    expect(find.text('WRK-021'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('blocking a task requires a reason before blocked submission', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.crewLeader,
        firstName: 'Ravi',
        lastName: 'Singh',
        tasks: [
          EmployeeTask(
            task: TaskRecord(
              taskId: 'TASK-BLOCK',
              title: 'Clear blocked drain',
              status: 'In Progress',
            ),
            crewLeaderName: 'Ravi Singh',
            crewLeaderAssigned: true,
            workerNames: [],
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TaskDetailsPage(
          taskId: 'TASK-BLOCK',
          taskDashboardService: service,
          employeeProfile: const EmployeeProfile(
            userId: 'leader-1',
            role: UserRole.crewLeader,
            firstName: 'Ravi',
            lastName: 'Singh',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Capture Image'), findsOneWidget);
    expect(
      find.textContaining('Camera photos include GPS coordinates'),
      findsNothing,
    );
    expect(find.textContaining('sent to OpenStreetMap'), findsNothing);
    await tester.tap(find.text('Mark as Blocked'));
    await tester.pumpAndSettle();
    expect(find.text('Reason for blocking'), findsOneWidget);
    expect(find.text('Submit Blocked Task'), findsOneWidget);

    final submitButton = tester.widget<FilledButton>(
      find.byKey(const Key('submit-task-button')),
    );
    expect(submitButton.onPressed, isNull);
    await tester.enterText(
      find.byType(TextField).first,
      'Drain access is obstructed by a fallen tree.',
    );
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('submit-task-button')))
          .onPressed,
      isNotNull,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('task and profile tabs show available backend information', (
    tester,
  ) async {
    final authenticationService = _FakeAuthenticationService();
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(authenticationService: authenticationService),
      ),
    );

    expect(find.text('Role unavailable'), findsOneWidget);
    expect(
      find.text('Supabase dashboard service is not configured.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Tasks'), findsNWidgets(2));

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsNWidgets(2));

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('unknown server role fails closed', (tester) async {
    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'citizen',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(authenticationService: authenticationService),
      ),
    );

    expect(find.text('Role unavailable'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('profile state errors stop the loading indicators', (
    tester,
  ) async {
    final previousFlutterErrorHandler = FlutterError.onError;
    FlutterError.onError = (_) {};
    addTearDown(() {
      FlutterError.onError = previousFlutterErrorHandler;
    });
    final authenticationService = _FakeAuthenticationService();
    final taskService = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.fieldWorker,
        firstName: null,
        lastName: null,
        tasks: [],
      ),
      profileError: StateError('Profile lookup failed'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          authenticationService: authenticationService,
          taskDashboardService: taskService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Role unavailable'), findsOneWidget);
    expect(find.textContaining('Unable to load your profile.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('task state errors stop the task loading indicator', (
    tester,
  ) async {
    final previousFlutterErrorHandler = FlutterError.onError;
    FlutterError.onError = (_) {};
    addTearDown(() {
      FlutterError.onError = previousFlutterErrorHandler;
    });
    final authenticationService = _FakeAuthenticationService();
    final taskService = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.fieldWorker,
        firstName: 'Asha',
        lastName: 'Sharma',
        tasks: [],
      ),
      taskError: StateError('Assignment lookup failed'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          authenticationService: authenticationService,
          taskDashboardService: taskService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Field Worker'), findsOneWidget);
    expect(
      find.textContaining('Unable to load assigned tasks.'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  test('unrecognized roles do not map to a dashboard role', () {
    expect(UserRole.fromTrustedClaim('field_worker'), UserRole.fieldWorker);
    expect(UserRole.fromTrustedClaim('worker'), UserRole.fieldWorker);
    expect(UserRole.fromTrustedClaim('crew_leader'), UserRole.crewLeader);
    expect(UserRole.fromTrustedClaim('inspector'), UserRole.inspector);
    expect(UserRole.fromTrustedClaim('SUPERVISOR'), UserRole.supervisor);
    expect(UserRole.fromTrustedClaim('citizen'), isNull);
    expect(UserRole.fromTrustedClaim(null), isNull);
  });

  test('summary treats verified as complete and cancelled as not pending', () {
    final dashboard = EmployeeDashboardData(
      role: UserRole.fieldWorker,
      firstName: null,
      lastName: null,
      tasks: [
        for (final (taskId, status) in [
          ('TASK-1', 'Completed'),
          ('TASK-2', 'Verified'),
          ('TASK-3', 'Submitted'),
          ('TASK-4', 'Blocked'),
          ('TASK-5', 'Rework'),
          ('TASK-6', 'Cancelled'),
        ])
          EmployeeTask(
            task: TaskRecord(taskId: taskId, status: status),
            crewLeaderName: null,
            crewLeaderAssigned: false,
            workerNames: const [],
          ),
      ],
    );

    expect(dashboard.assignedCount, 6);
    expect(dashboard.completedCount, 2);
    expect(dashboard.pendingCount, 3);
  });
}

EditableText _passwordField(WidgetTester tester) {
  return tester.widget<EditableText>(
    find.descendant(
      of: find.byKey(const Key('password-field')),
      matching: find.byType(EditableText),
    ),
  );
}

InternetConnection _testInternetConnection() {
  return InternetConnection.createInstance(
    checkInterval: const Duration(hours: 1),
    useDefaultOptions: false,
    customCheckOptions: [
      InternetCheckOption(uri: Uri.parse('https://connectivity.test')),
    ],
    customConnectivityCheck: (option) async {
      return InternetCheckResult(option: option, isSuccess: true);
    },
  );
}

class _FakeAuthenticationService implements AuthenticationService {
  _FakeAuthenticationService({
    this.rejectSignIn = false,
    this.roleClaim = 'field_worker',
    this.displayName,
  });

  final bool rejectSignIn;
  final String? displayName;
  @override
  final String? roleClaim;
  final StreamController<void> _signedOutController =
      StreamController<void>.broadcast(sync: true);

  bool _isAuthenticated = false;
  String? lastIdentity;
  String? lastPassword;

  @override
  bool get isAuthenticated => _isAuthenticated;

  @override
  String? get userEmail => lastIdentity;

  @override
  String? get userId => 'test-user-id';

  @override
  String? get userDisplayName => displayName ?? lastIdentity;

  @override
  Stream<void> get signedOutEvents => _signedOutController.stream;

  @override
  Future<void> signIn(String identity, String password) async {
    lastIdentity = identity;
    lastPassword = password;
    if (rejectSignIn) {
      throw const AuthApiException(
        'Invalid login credentials',
        statusCode: '400',
        code: 'invalid_credentials',
      );
    }
    _isAuthenticated = true;
  }

  @override
  Future<void> signOut() async {
    _isAuthenticated = false;
    _signedOutController.add(null);
  }

  Future<void> dispose() => _signedOutController.close();
}

class _FakeTaskDashboardService implements TaskDashboardService {
  _FakeTaskDashboardService(
    this.dashboard, {
    this.pendingTasks,
    this.profileError,
    this.taskError,
  });

  final EmployeeDashboardData dashboard;
  final Completer<List<EmployeeTask>>? pendingTasks;
  final Object? profileError;
  final Object? taskError;
  String? requestedTaskId;
  int dashboardLoadCount = 0;

  @override
  Future<EmployeeProfile> loadEmployeeProfile() async {
    if (profileError != null) throw profileError!;
    return EmployeeProfile(
      userId: 'test-user-id',
      role: dashboard.role,
      firstName: dashboard.firstName,
      lastName: dashboard.lastName,
    );
  }

  @override
  Future<List<EmployeeTask>> loadAssignedTasks(EmployeeProfile profile) {
    dashboardLoadCount++;
    if (taskError != null) return Future.error(taskError!);
    return pendingTasks?.future ?? Future.value(dashboard.tasks);
  }

  @override
  Future<TaskRecord> loadTaskDetails(String taskId) async {
    requestedTaskId = taskId;
    return dashboard.tasks
        .firstWhere((entry) => entry.task.taskId == taskId)
        .task;
  }
}
