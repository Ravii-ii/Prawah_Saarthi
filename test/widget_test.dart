import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:prawah_sarthi/models/task_dashboard_data.dart';
import 'package:prawah_sarthi/models/supervisor_dashboard_data.dart';
import 'package:prawah_sarthi/models/leave_request.dart';
import 'package:prawah_sarthi/screens/employee_leave_requests_page.dart';
import 'package:prawah_sarthi/screens/supervisor_leave_requests_page.dart';
import 'package:prawah_sarthi/screens/dashboard_page.dart';
import 'package:prawah_sarthi/screens/supervisor_dashboard_page.dart';
import 'package:prawah_sarthi/screens/task_details_page.dart';
import 'package:prawah_sarthi/screens/login_page.dart';
import 'package:prawah_sarthi/services/authentication_service.dart';
import 'package:prawah_sarthi/models/user_role.dart';
import 'package:prawah_sarthi/services/task_dashboard_service.dart';
import 'package:prawah_sarthi/services/supervisor_dashboard_service.dart';
import 'package:prawah_sarthi/services/leave_request_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthApiException;

void main() {
  testWidgets(
    'login validates required fields and toggles password visibility',
    (tester) async {
      final internetConnection = _testInternetConnection();
      await tester.pumpWidget(
        MaterialApp(home: LoginPage(internetConnection: internetConnection)),
      );

      expect(find.text('Prawah Sarthi'), findsOneWidget);
      final loginTitle = tester.widget<Text>(find.text('Prawah Sarthi'));
      expect(loginTitle.style?.fontFamily, 'PT Serif');
      expect(loginTitle.style?.fontSize, 28);
      expect(loginTitle.style?.fontWeight, FontWeight.w700);
      expect(loginTitle.style?.fontStyle, FontStyle.italic);
      expect(loginTitle.style?.color, Colors.white);
      expect(find.text('Municipal Field Operations'), findsOneWidget);
      expect(find.text('Online'), findsNothing);
      expect(find.text('Offline'), findsNothing);
      expect(find.text('Checking connection'), findsNothing);
      final logoFrame = tester.widget<Container>(
        find.byKey(const Key('login-logo-frame')),
      );
      expect(logoFrame.padding, const EdgeInsets.all(10));
      final logoFrameDecoration = logoFrame.decoration! as BoxDecoration;
      expect(logoFrameDecoration.color, Colors.white.withValues(alpha: 0.15));
      expect(logoFrameDecoration.borderRadius, BorderRadius.circular(34));
      expect(logoFrameDecoration.border!.top.width, 1.5);
      expect(
        logoFrameDecoration.border!.top.color,
        Colors.white.withValues(alpha: 0.3),
      );
      expect(logoFrameDecoration.boxShadow, isNotEmpty);
      expect(find.text('Forgot Password?'), findsNothing);
      expect(
        tester.widget<Image>(find.byKey(const Key('login-background'))).image,
        isA<AssetImage>().having(
          (image) => image.assetName,
          'assetName',
          'assets/images/login_background.png',
        ),
      );
      final statusBarStyle = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .value;
      expect(statusBarStyle.statusBarIconBrightness, Brightness.light);
      expect(statusBarStyle.statusBarColor, Colors.transparent);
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

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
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

  testWidgets('worker task cards hide team names and show status chips', (
    tester,
  ) async {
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
    _expectWelcomeCardAsset(tester, 'assets/images/card_orange.png');
    expect(find.text('Work Summary'), findsNothing);
    expect(find.text("Today's Tasks"), findsOneWidget);
    expect(find.text('1 overdue task'), findsNothing);
    expect(find.textContaining('Clear blocked drain, due'), findsNothing);
    expect(find.text('0 of 1 completed'), findsOneWidget);
    expect(find.textContaining('Completed includes Verified'), findsNothing);
    expect(find.text('Clear blocked drain'), findsOneWidget);
    expect(find.text('Due: 29/12/2026 00:00'), findsOneWidget);
    expect(find.text('Crew leader: Ravi Singh'), findsNothing);
    expect(find.text('Status: Blocked'), findsNothing);
    expect(find.text('Blocked'), findsOneWidget);
    await tester.ensureVisible(find.text('Priority: High'));
    expect(
      (tester.getCenter(find.text('Priority: High')).dy -
              tester.getCenter(find.text('View Details')).dy)
          .abs(),
      lessThan(24),
    );
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0,
    );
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

    await tester.tap(find.byTooltip('Back to Home'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailsPage), findsNothing);
    expect(find.text('Welcome, Asha Sharma'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('overdue section opens cards on the next screen', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'crew_leader',
    );
    final now = DateTime.now();
    String dueLabel(DateTime value) {
      final local = value.toLocal();
      String twoDigits(int number) => number.toString().padLeft(2, '0');
      return 'Due: ${twoDigits(local.day)}/${twoDigits(local.month)}/${local.year} '
          '${twoDigits(local.hour)}:${twoDigits(local.minute)} (Overdue)';
    }

    EmployeeTask task(
      String id,
      String status,
      DateTime dueAt, {
      required String priority,
    }) => EmployeeTask(
      task: TaskRecord(
        taskId: id,
        title: id,
        dueAt: dueAt.toIso8601String(),
        status: status,
        priority: priority,
      ),
      crewLeaderName: null,
      crewLeaderAssigned: false,
      workerNames: const [],
    );
    Finder dotWithColor(Color color) => find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).shape == BoxShape.circle &&
          (widget.decoration! as BoxDecoration).color == color,
      skipOffstage: false,
    );
    final taskService = _FakeTaskDashboardService(
      EmployeeDashboardData(
        role: UserRole.crewLeader,
        firstName: 'Ravi',
        lastName: 'Singh',
        tasks: [
          task(
            'Oldest overdue',
            'Created',
            now.subtract(const Duration(days: 3)),
            priority: 'Low',
          ),
          task(
            'Recent overdue',
            'Assigned',
            now.subtract(const Duration(days: 1)),
            priority: 'Urgent',
          ),
          task(
            'Completed overdue',
            'Completed',
            now.subtract(const Duration(days: 4)),
            priority: 'Medium',
          ),
          task(
            'Future task',
            'Created',
            now.add(const Duration(days: 1)),
            priority: 'High',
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

    expect(find.text('2 overdue tasks'), findsOneWidget);
    expect(find.textContaining('Oldest overdue, due'), findsOneWidget);
    expect(find.text('Oldest overdue'), findsNothing);
    expect(find.text('Recent overdue'), findsNothing);
    expect(find.text('1 of 2 completed'), findsOneWidget);
    expect(dotWithColor(const Color(0xFFE5B53A)), findsOneWidget);
    expect(dotWithColor(const Color(0xFFEC8332)), findsOneWidget);
    final regularTaskCard = find
        .ancestor(
          of: find.text('Completed overdue', skipOffstage: false),
          matching: find.byType(Card),
        )
        .first;
    expect(tester.widget<Card>(regularTaskCard).color, Colors.white);
    final regularTaskInkWell = find
        .descendant(of: regularTaskCard, matching: find.byType(InkWell))
        .first;
    expect(
      tester.widget<InkWell>(regularTaskInkWell).hoverColor,
      Colors.transparent,
    );
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();

    expect(find.text('Overdue Tasks'), findsOneWidget);
    expect(find.text("Today's Tasks"), findsNothing);
    expect(find.text('Oldest overdue'), findsOneWidget);
    expect(find.text('Recent overdue'), findsOneWidget);
    expect(find.text('Completed overdue'), findsNothing);
    expect(find.text('Future task'), findsNothing);
    expect(find.text('Overdue'), findsNWidgets(2));
    expect(dotWithColor(const Color(0xFF4CB565)), findsOneWidget);
    expect(dotWithColor(const Color(0xFFD9534A)), findsOneWidget);
    expect(
      find.text(dueLabel(now.subtract(const Duration(days: 3)))),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.warning_amber_rounded), findsNWidgets(2));
    final overdueBadge = find.text('Overdue').first;
    expect(
      tester.widget<Text>(overdueBadge).style?.color,
      const Color(0xFFB3261E),
    );
    final overdueBadgeContainer = find
        .ancestor(of: overdueBadge, matching: find.byType(Container))
        .first;
    expect(
      (tester.widget<Container>(overdueBadgeContainer).decoration
              as BoxDecoration)
          .color,
      const Color(0xFFFBE3E1),
    );
    expect(
      find.byWidgetPredicate((widget) {
        return widget is ColoredBox && widget.color == const Color(0xFFC5352C);
      }),
      findsNWidgets(2),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('refresh updates overdue and completion progress', (
    tester,
  ) async {
    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'worker',
    );
    final now = DateTime.now();
    EmployeeTask task(String status) => EmployeeTask(
      task: TaskRecord(
        taskId: 'TASK-REFRESH',
        title: 'Refresh task',
        dueAt: now.subtract(const Duration(days: 1)).toIso8601String(),
        status: status,
      ),
      crewLeaderName: null,
      crewLeaderAssigned: false,
      workerNames: const [],
    );
    final taskService = _FakeTaskDashboardService(
      EmployeeDashboardData(
        role: UserRole.fieldWorker,
        firstName: 'Asha',
        lastName: 'Sharma',
        tasks: [task('Assigned')],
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
    expect(find.text('1 overdue task'), findsOneWidget);
    expect(find.text('0 of 1 completed'), findsNothing);

    taskService.dashboard = EmployeeDashboardData(
      role: UserRole.fieldWorker,
      firstName: 'Asha',
      lastName: 'Sharma',
      tasks: [task('In Progress')],
    );
    await tester.tap(find.byKey(const Key('refresh-today-tasks')));
    await tester.pumpAndSettle();

    expect(find.text('1 overdue task'), findsNothing);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('0 of 1 completed'), findsOneWidget);

    taskService.dashboard = EmployeeDashboardData(
      role: UserRole.fieldWorker,
      firstName: 'Asha',
      lastName: 'Sharma',
      tasks: [task('Completed')],
    );
    await tester.tap(find.byKey(const Key('refresh-today-tasks')));
    await tester.pumpAndSettle();

    expect(find.text('1 of 1 completed'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('supervisor dashboard shows live task and workforce views', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'supervisor',
    );
    final taskService = _FakeTaskDashboardService(
      const EmployeeDashboardData(
        role: UserRole.supervisor,
        firstName: 'Asha',
        lastName: 'Sharma',
        tasks: [],
      ),
      pendingProfile: Completer<EmployeeProfile>(),
    );
    final workforce = [
      const SupervisorPerson(
        id: 'worker-1',
        firstName: 'Mina',
        lastName: 'Patel',
        municipalId: 'WRK-021',
        role: UserRole.fieldWorker,
        access: true,
        phone: '+91 90000 00021',
      ),
      const SupervisorPerson(
        id: 'leader-1',
        firstName: 'Ravi',
        lastName: 'Singh',
        municipalId: 'CL-001',
        role: UserRole.crewLeader,
        access: true,
      ),
    ];
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    final yesterdayDueDate =
        '${yesterday.year.toString().padLeft(4, '0')}-'
        '${yesterday.month.toString().padLeft(2, '0')}-'
        '${yesterday.day.toString().padLeft(2, '0')}';
    final middleOfMonthDueDate =
        '${today.year.toString().padLeft(4, '0')}-'
        '${today.month.toString().padLeft(2, '0')}-15';
    final snapshot = SupervisorDashboardSnapshot(
      tasks: [
        TaskRecord(
          taskId: 'TASK-NEW',
          title: 'Unassigned street repair',
          address: '12 Main Road',
          status: 'created',
          createdAt: DateTime(today.year, today.month, 1, 12).toIso8601String(),
          dueDate: middleOfMonthDueDate,
        ),
        TaskRecord(
          taskId: 'TASK-BLOCKED',
          title: 'Clear blocked drain',
          address: '14 Main Road',
          status: 'blocked',
          assignedCrewLeaderId: 'leader-1',
          dueDate: yesterdayDueDate,
        ),
      ],
      workforce: workforce,
      assignments: const [
        SupervisorAssignment(
          taskId: 'TASK-BLOCKED',
          userId: 'worker-1',
          role: 'worker',
        ),
        SupervisorAssignment(
          taskId: 'TASK-BLOCKED',
          userId: 'leader-1',
          role: 'crew_leader',
        ),
      ],
    );
    final supervisorService = _FakeSupervisorDashboardService(snapshot);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          authenticationService: authenticationService,
          taskDashboardService: taskService,
          supervisorDashboardService: supervisorService,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Loading your account...'), findsOneWidget);
    expect(find.text('Work Summary'), findsNothing);
    taskService.pendingProfile!.complete(
      const EmployeeProfile(
        userId: 'test-user-id',
        role: UserRole.supervisor,
        firstName: 'Asha',
        lastName: 'Sharma',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Prawah Sarthi'), findsOneWidget);
    final appBarTitle = tester.widget<Text>(find.text('Prawah Sarthi'));
    expect(appBarTitle.style?.fontFamily, 'PT Serif');
    expect(appBarTitle.style?.fontSize, 22);
    expect(appBarTitle.style?.fontWeight, FontWeight.w700);
    expect(appBarTitle.style?.fontStyle, FontStyle.italic);
    expect(find.text('Welcome, Asha Sharma'), findsOneWidget);
    expect(find.text('Awaiting assignment'), findsOneWidget);
    expect(find.text('Unassigned street repair'), findsOneWidget);
    expect(taskService.dashboardLoadCount, 0);

    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Blocked'), findsWidgets);
    await tester.tap(find.text('Filter by Date'));
    await tester.pumpAndSettle();
    expect(find.text('Filter by Date'), findsNWidgets(2));
    await tester.tap(find.text('Date range'));
    await tester.pumpAndSettle();
    final applyButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Apply'),
    );
    expect(applyButton.onPressed, isNull);
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Apply'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Apply'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    final abbreviatedMonth = const [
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
    ][today.month - 1];
    expect(
      find.text('1 $abbreviatedMonth – 2 $abbreviatedMonth ${today.year}'),
      findsOneWidget,
    );
    expect(find.text('Unassigned street repair'), findsOneWidget);
    await tester.tap(find.text('Filter by Date').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Clear blocked drain'), findsOneWidget);
    await tester.tap(find.text('Filter by Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await tester.pumpAndSettle();
    expect(find.text('1 $abbreviatedMonth ${today.year}'), findsOneWidget);
    await tester.tap(find.text('Filter by Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Clear blocked drain'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Blocked'));
    await tester.pumpAndSettle();
    expect(find.text('Clear blocked drain'), findsOneWidget);
    expect(find.text('Unassigned street repair'), findsNothing);
    expect(find.textContaining('Field workers:'), findsNothing);
    expect(find.textContaining('Crew leader:'), findsNothing);
    expect(find.textContaining('Inspector:'), findsNothing);

    await tester.tap(find.text('Workforce'));
    await tester.pumpAndSettle();
    expect(find.text('Mina Patel'), findsOneWidget);
    expect(find.text('+91 90000 00021'), findsOneWidget);
    expect(find.text('Available · 1 active task'), findsNothing);
    expect(find.text('Busy · 1 active task'), findsWidgets);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Task'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('create-task-title')),
        matching: find.byType(TextFormField),
      ),
      'Repair damaged sidewalk',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('create-task-department')),
        matching: find.byType(TextFormField),
      ),
      'Public Works',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('create-task-task-type')),
        matching: find.byType(TextFormField),
      ),
      'Sidewalk Repair',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('create-task-address')),
        matching: find.byType(TextFormField),
      ),
      '22 Main Road',
    );
    await tester.ensureVisible(find.byKey(const Key('create-task-submit')));
    await tester.tap(find.byKey(const Key('create-task-submit')));
    await tester.pumpAndSettle();

    expect(supervisorService.lastCreatedTask?.title, 'Repair damaged sidewalk');
    expect(find.text('Repair damaged sidewalk'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('crew leader sees assigned workers on tasks', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
      findsNothing,
    );
    expect(find.text('Mina Patel'), findsNothing);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('Crew Leader'), findsOneWidget);
    _expectWelcomeCardAsset(tester, 'assets/images/card_green.png');

    final taskCard = find
        .ancestor(
          of: find.text('Inspect drainage line'),
          matching: find.byType(Card),
        )
        .first;
    expect(tester.widget<Card>(taskCard).color, Colors.white);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(taskCard));
    await tester.pump();
    expect(tester.widget<Card>(taskCard).color, const Color(0xFFEFEFEF));
    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(TaskDetailsPage))).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<Card>(taskCard).color, Colors.white);
    await mouse.removePointer();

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

    expect(find.text('Crew leader: Ravi Singh'), findsNothing);
    expect(find.text('Status: Inspection Pending'), findsNothing);
    expect(find.text('Inspection'), findsOneWidget);
    _expectWelcomeCardAsset(tester, 'assets/images/card_blue.png');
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

  testWidgets('Tasks tab filters assigned tasks by selected due date', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'worker',
    );
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final rangeStart = today.day > 2
        ? today.subtract(const Duration(days: 2))
        : today;
    final rangeEnd = today.day > 2 ? today : today.add(const Duration(days: 2));
    final rangeMiddle = rangeStart.add(const Duration(days: 1));
    EmployeeTask task(String title, DateTime dueDate, {int hour = 18}) =>
        EmployeeTask(
          task: TaskRecord(
            taskId: title,
            title: title,
            dueAt: DateTime(
              dueDate.year,
              dueDate.month,
              dueDate.day,
              hour,
            ).toIso8601String(),
            status: 'created',
          ),
          crewLeaderName: null,
          crewLeaderAssigned: false,
          workerNames: const [],
        );
    final taskService = _FakeTaskDashboardService(
      EmployeeDashboardData(
        role: UserRole.fieldWorker,
        firstName: 'Asha',
        lastName: 'Sharma',
        tasks: [
          task('Yesterday task', today.subtract(const Duration(days: 1))),
          task('Today task', today, hour: 18),
          task('Tomorrow task', today.add(const Duration(days: 1))),
          task('Today early task', today, hour: 9),
        ],
      ),
    );
    final semantics = tester.ensureSemantics();

    void expectStripDateCentered(DateTime date) {
      final strip = tester.getRect(
        find.byKey(const PageStorageKey<String>('task-date-strip')),
      );
      final chip = tester.getRect(
        find.byKey(Key('task-date-${date.year}-${date.month}-${date.day}')),
      );
      expect((chip.center.dx - strip.center.dx).abs(), lessThan(1));
    }

    void expectDateChipTextCentered(DateTime date, String dayLabel) {
      final chipFinder = find.byKey(
        Key('task-date-${date.year}-${date.month}-${date.day}'),
      );
      final chipRect = tester.getRect(chipFinder);
      final textFinders = find.descendant(
        of: chipFinder,
        matching: find.byType(Text),
      );
      final dayLabelRect = tester.getRect(textFinders.at(0));
      final dayNumberRect = tester.getRect(textFinders.at(1));

      expect(tester.widget<Text>(textFinders.at(0)).data, dayLabel);
      expect((dayLabelRect.center.dx - chipRect.center.dx).abs(), lessThan(1));
      expect((dayNumberRect.center.dx - chipRect.center.dx).abs(), lessThan(1));
      expect(dayNumberRect.top - dayLabelRect.bottom, 4);
      expect(
        (dayLabelRect.top -
                chipRect.top -
                (chipRect.bottom - dayNumberRect.bottom))
            .abs(),
        lessThan(1),
      );
    }

    String formatRange(DateTime start, DateTime end) {
      String month(int value) => const [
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
      ][value - 1];
      final startYear = start.year == end.year ? '' : ' ${start.year}';
      return '${start.day} ${month(start.month)}$startYear – '
          '${end.day} ${month(end.month)} ${end.year}';
    }

    String formatSingleDate(DateTime date) {
      final weekday = const [
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ][date.weekday - 1];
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
      return '$weekday, ${date.day} $month ${date.year}';
    }

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardPage(
          authenticationService: authenticationService,
          taskDashboardService: taskService,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasks').last);
    await tester.pumpAndSettle();

    expect(find.text('Showing today\'s tasks'), findsOneWidget);
    expect(find.text('Today task'), findsOneWidget);
    expect(find.text('Today early task'), findsOneWidget);
    expect(find.text('Yesterday task'), findsNothing);
    expect(find.text('Tomorrow task'), findsNothing);
    expectStripDateCentered(today);
    expectDateChipTextCentered(today, 'Today');
    final yesterdayLabel = const [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ][yesterday.weekday - 1];
    expectDateChipTextCentered(yesterday, yesterdayLabel);

    await tester.tap(
      find.byKey(
        Key('task-date-${yesterday.year}-${yesterday.month}-${yesterday.day}'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Showing past tasks'), findsOneWidget);
    expect(find.text('Yesterday task'), findsOneWidget);
    expect(find.text('Today task'), findsNothing);
    expectStripDateCentered(yesterday);
    expectDateChipTextCentered(yesterday, yesterdayLabel);
    expectDateChipTextCentered(today, 'Today');

    await tester.timedDrag(
      find.byKey(const PageStorageKey<String>('task-date-strip')),
      const Offset(-66, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(find.text('Showing today\'s tasks'), findsOneWidget);
    expect(find.text('Today task'), findsOneWidget);
    expectStripDateCentered(today);

    await tester.tap(find.byKey(const Key('select-task-today')));
    await tester.pumpAndSettle();
    expect(find.text('Showing today\'s tasks'), findsOneWidget);
    expect(find.text('Today task'), findsOneWidget);
    expectStripDateCentered(today);

    await tester.tap(find.byKey(const Key('select-task-date')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    final pickerLocalizations = MaterialLocalizations.of(
      tester.element(find.byType(Dialog)),
    );
    Future<void> tapRangeDate(DateTime date) async {
      final label = RegExp(
        '${date.day}, ${pickerLocalizations.formatFullDate(date)}',
      );
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pumpAndSettle();
    }

    await tapRangeDate(rangeStart);
    await tapRangeDate(rangeEnd);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text(formatRange(rangeStart, rangeEnd)), findsOneWidget);
    final includesYesterday =
        !yesterday.isBefore(rangeStart) && !yesterday.isAfter(rangeEnd);
    expect(
      find.text('Yesterday task'),
      includesYesterday ? findsOneWidget : findsNothing,
    );
    expect(find.text('Today task'), findsOneWidget);
    expect(find.text('Today early task'), findsOneWidget);
    expect(
      find.text('Tomorrow task'),
      rangeEnd.isAfter(today) ? findsOneWidget : findsNothing,
    );
    expectStripDateCentered(rangeStart);
    final startChipMaterial = tester.widget<Material>(
      find
          .ancestor(
            of: find.byKey(
              Key(
                'task-date-${rangeStart.year}-${rangeStart.month}-${rangeStart.day}',
              ),
            ),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(startChipMaterial.color, const Color(0xFF087D68));
    final middleChipMaterial = tester.widget<Material>(
      find
          .ancestor(
            of: find.byKey(
              Key(
                'task-date-${rangeMiddle.year}-${rangeMiddle.month}-${rangeMiddle.day}',
              ),
            ),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(middleChipMaterial.color, const Color(0xFFDDF2E5));

    final selectedRangeLabel = formatRange(rangeStart, rangeEnd);
    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasks').last);
    await tester.pumpAndSettle();
    expect(find.text(selectedRangeLabel), findsOneWidget);
    expect(find.text('Today task'), findsOneWidget);
    expectStripDateCentered(rangeStart);

    await tester.tap(find.text('Today task'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailsPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(selectedRangeLabel), findsOneWidget);
    expect(find.text('Today task'), findsOneWidget);
    expectStripDateCentered(rangeStart);

    final loadCountBeforeRefresh = taskService.dashboardLoadCount;
    await tester.drag(
      find.byKey(const PageStorageKey<String>('tasks-screen-list')),
      const Offset(0, 400),
    );
    await tester.pumpAndSettle();
    expect(taskService.dashboardLoadCount, loadCountBeforeRefresh + 1);
    expect(find.text(selectedRangeLabel), findsOneWidget);
    expect(find.text('Today task'), findsOneWidget);

    await tester.timedDrag(
      find.byKey(const PageStorageKey<String>('task-date-strip')),
      const Offset(-66, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(find.text(formatRange(rangeStart, rangeEnd)), findsOneWidget);
    expect(
      find.text('Yesterday task'),
      includesYesterday ? findsOneWidget : findsNothing,
    );
    expect(find.text('Today task'), findsOneWidget);

    await tester.tap(find.byKey(const Key('select-task-today')));
    await tester.pumpAndSettle();
    expect(
      find.text('Select Date · ${formatSingleDate(today)}'),
      findsOneWidget,
    );
    expect(find.text('Yesterday task'), findsNothing);

    await tester.tap(find.byKey(const Key('select-task-date')));
    await tester.pumpAndSettle();
    final sameDayLocalizations = MaterialLocalizations.of(
      tester.element(find.byType(Dialog)),
    );
    final sameDayLabel = RegExp(
      '${today.day}, ${sameDayLocalizations.formatFullDate(today)}',
    );
    await tester.tap(find.bySemanticsLabel(sameDayLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(sameDayLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Select Date · ${formatSingleDate(today)}'),
      findsOneWidget,
    );
    expect(find.text('Today task'), findsOneWidget);

    final twoDaysAfterToday = today.add(const Duration(days: 2));
    await tester.tap(
      find.byKey(
        Key(
          'task-date-${twoDaysAfterToday.year}-'
          '${twoDaysAfterToday.month}-${twoDaysAfterToday.day}',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Showing upcoming tasks'), findsOneWidget);
    expect(find.text('No tasks in this period'), findsOneWidget);

    semantics.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
  });

  testWidgets('task details returns to Tasks and preserves its view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authenticationService = _FakeAuthenticationService(
      roleClaim: 'worker',
    );
    final today = DateUtils.dateOnly(DateTime.now());
    List<EmployeeTask> tasksWithStatus(String lastTaskStatus) => [
      for (var index = 0; index < 12; index++)
        EmployeeTask(
          task: TaskRecord(
            taskId: 'TASK-$index',
            title: 'Task $index',
            dueAt: DateTime(
              today.year,
              today.month,
              today.day,
              18,
            ).toIso8601String(),
            status: index == 11 ? lastTaskStatus : 'assigned',
          ),
          crewLeaderName: null,
          crewLeaderAssigned: false,
          workerNames: const [],
        ),
    ];
    final taskService = _FakeTaskDashboardService(
      EmployeeDashboardData(
        role: UserRole.fieldWorker,
        firstName: 'Asha',
        lastName: 'Sharma',
        tasks: tasksWithStatus('assigned'),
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
    await tester.tap(find.text('Tasks').last);
    await tester.pumpAndSettle();
    final dateField = find.descendant(
      of: find.byKey(const Key('select-task-date')),
      matching: find.byType(Text),
    );
    final selectedDateLabel = tester.widget<Text>(dateField).data;
    final tasksScrollable = find.byType(Scrollable).first;
    final strip = find.byKey(const PageStorageKey<String>('task-date-strip'));
    final todayChip = find.byKey(
      Key('task-date-${today.year}-${today.month}-${today.day}'),
    );
    final stripCenterX = tester.getRect(strip).center.dx;
    final chipCenterX = tester.getRect(todayChip).center.dx;
    await tester.scrollUntilVisible(
      find.text('Task 11'),
      300,
      scrollable: tasksScrollable,
    );

    final listScrollOffset = tester
        .state<ScrollableState>(tasksScrollable)
        .position
        .pixels;

    await tester.tap(find.text('Task 11'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailsPage), findsOneWidget);
    taskService.dashboard = EmployeeDashboardData(
      role: UserRole.fieldWorker,
      firstName: 'Asha',
      lastName: 'Sharma',
      tasks: tasksWithStatus('in_progress'),
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(TaskDetailsPage), findsNothing);
    expect(
      (tester.state<ScrollableState>(tasksScrollable).position.pixels -
              listScrollOffset)
          .abs(),
      lessThan(1),
    );
    expect(find.text('In Progress'), findsOneWidget);
    final listOffsetBeforeTabSwitch = tester
        .state<ScrollableState>(tasksScrollable)
        .position
        .pixels;
    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasks').last);
    await tester.pumpAndSettle();
    expect(
      (tester.state<ScrollableState>(tasksScrollable).position.pixels -
              listOffsetBeforeTabSwitch)
          .abs(),
      lessThan(1),
    );
    expect(find.text('In Progress'), findsOneWidget);
    tester.state<ScrollableState>(tasksScrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(dateField).data, selectedDateLabel);
    expect((tester.getRect(strip).center.dx - stripCenterX).abs(), lessThan(1));
    expect(
      (tester.getRect(todayChip).center.dx - chipCenterX).abs(),
      lessThan(1),
    );

    await tester.scrollUntilVisible(
      find.text('Task 11'),
      300,
      scrollable: tasksScrollable,
    );
    final secondListScrollOffset = tester
        .state<ScrollableState>(tasksScrollable)
        .position
        .pixels;
    await tester.tap(find.text('Task 11'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailsPage), findsOneWidget);
    await tester.tap(find.byTooltip('Back to Home'));
    await tester.pumpAndSettle();

    expect(find.byType(TaskDetailsPage), findsNothing);
    expect(
      (tester.state<ScrollableState>(tasksScrollable).position.pixels -
              secondListScrollOffset)
          .abs(),
      lessThan(1),
    );
    expect(find.text('In Progress'), findsOneWidget);
    tester.state<ScrollableState>(tasksScrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(dateField).data, selectedDateLabel);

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

  testWidgets('field roles can open the employee leave request screen', (
    tester,
  ) async {
    final service = _FakeLeaveRequestService();
    addTearDown(service.dispose);

    for (final role in [
      UserRole.fieldWorker,
      UserRole.crewLeader,
      UserRole.inspector,
    ]) {
      final authenticationService = _FakeAuthenticationService(
        roleClaim: role.assignmentRole,
      );
      final taskService = _FakeTaskDashboardService(
        EmployeeDashboardData(
          role: role,
          firstName: 'Asha',
          lastName: 'Sharma',
          tasks: const [],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardPage(
            authenticationService: authenticationService,
            taskDashboardService: taskService,
            leaveRequestService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(find.text('Request Leave'), findsOneWidget);
      await tester.tap(find.text('Request Leave'));
      await tester.pumpAndSettle();
      expect(find.byType(EmployeeLeaveRequestsPage), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await authenticationService.dispose();
    }
  });

  testWidgets('employee submits a leave request and sees live decisions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeLeaveRequestService();
    addTearDown(service.dispose);
    service.seed(
      _leaveRequest(
        id: 'leave-rejected',
        userId: 'worker-1',
        role: 'worker',
        status: 'pending',
      ),
    );
    service.seed(
      _leaveRequest(
        id: 'other-employee',
        userId: 'worker-2',
        role: 'worker',
        status: 'pending',
        reason: 'Private request for another employee.',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: EmployeeLeaveRequestsPage(
          profile: const EmployeeProfile(
            userId: 'worker-1',
            role: UserRole.fieldWorker,
            firstName: 'Asha',
            lastName: 'Sharma',
          ),
          service: service,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Private request for another employee.'), findsNothing);

    await _selectTomorrowAsSingleDay(tester);
    await tester.enterText(
      find.byKey(const Key('leave-reason')),
      'Family appointment',
    );
    await tester.ensureVisible(find.byKey(const Key('submit-leave-request')));
    await tester.tap(find.byKey(const Key('submit-leave-request')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit request'));
    await tester.pumpAndSettle();

    expect(service.submissionCount, 1);
    expect(service.requests.first.status, 'pending');
    expect(find.text('Leave request submitted for approval.'), findsOneWidget);

    await service.reviewRequest(
      requestId: 'leave-rejected',
      status: 'rejected',
      reviewRemark: 'Please reschedule.',
    );
    await tester.pumpAndSettle();
    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('Supervisor remark: Please reschedule.'), findsOneWidget);

    await service.reviewRequest(
      requestId: service.requests.first.id,
      status: 'approved',
    );
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('leave dates select a day on one tap and a range on two', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeLeaveRequestService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: EmployeeLeaveRequestsPage(
          profile: const EmployeeProfile(
            userId: 'worker-1',
            role: UserRole.fieldWorker,
            firstName: 'Asha',
            lastName: 'Sharma',
          ),
          service: service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final today = DateUtils.dateOnly(DateTime.now());
    final singleDay = today.add(const Duration(days: 1));
    await tester.tap(find.byKey(const Key('leave-date-picker')));
    await tester.pumpAndSettle();
    await _tapLeaveCalendarDate(tester, singleDay, visibleMonth: today);
    final doneButton = tester.widget<FilledButton>(
      find.byKey(const Key('leave-date-done')),
    );
    expect(doneButton.onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('leave-date-done')));
    await tester.pumpAndSettle();
    expect(find.text('Total: 1 day'), findsOneWidget);

    await tester.tap(find.byKey(const Key('leave-date-picker')));
    await tester.pumpAndSettle();
    final rangeEnd = singleDay.add(const Duration(days: 2));
    await _tapLeaveCalendarDate(tester, singleDay, visibleMonth: singleDay);
    await _tapLeaveCalendarDate(
      tester,
      rangeEnd,
      visibleMonth: DateTime(singleDay.year, singleDay.month),
    );
    await tester.tap(find.byKey(const Key('leave-date-done')));
    await tester.pumpAndSettle();
    expect(find.text('Total: 3 days'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('supervisor filters requests and records approve and reject', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeLeaveRequestService()
      ..seed(
        _leaveRequest(
          id: 'worker-pending',
          userId: 'worker-1',
          role: 'worker',
          status: 'pending',
        ),
      )
      ..seed(
        _leaveRequest(
          id: 'leader-approved',
          userId: 'leader-1',
          role: 'crew_leader',
          status: 'approved',
        ),
      )
      ..seed(
        _leaveRequest(
          id: 'inspector-pending',
          userId: 'inspector-1',
          role: 'inspector',
          status: 'pending',
        ),
      );
    addTearDown(service.dispose);

    await tester.pumpWidget(
      MaterialApp(home: SupervisorLeaveRequestsPage(service: service)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Total Pending Requests'), findsOneWidget);
    expect(find.text('Asha Worker'), findsOneWidget);
    expect(find.text('Ravi Leader'), findsOneWidget);
    expect(find.text('Mina Inspector'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Pending'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Field Worker'));
    await tester.pumpAndSettle();
    expect(find.text('Asha Worker'), findsOneWidget);
    expect(find.text('Mina Inspector'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Approve').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Approve').last);
    await tester.pumpAndSettle();
    expect(service.requestById('worker-pending').status, 'approved');

    await tester.tap(find.widgetWithText(ChoiceChip, 'Inspector'));
    await tester.pumpAndSettle();
    expect(find.text('Mina Inspector'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Reject'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Please reschedule.');
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.pumpAndSettle();

    final rejectedRequest = service.requestById('inspector-pending');
    expect(rejectedRequest.status, 'rejected');
    expect(rejectedRequest.reviewRemark, 'Please reschedule.');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Rejected'));
    await tester.pumpAndSettle();
    expect(find.text('Supervisor remark: Please reschedule.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Approve'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('supervisor navigation opens leave request management', (
    tester,
  ) async {
    final service = _FakeLeaveRequestService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SupervisorDashboardPage(
          profile: const EmployeeProfile(
            userId: 'supervisor-1',
            role: UserRole.supervisor,
            firstName: 'Sita',
            lastName: 'Supervisor',
          ),
          dashboard: const SupervisorDashboardSnapshot(
            tasks: [],
            workforce: [],
            assignments: [],
          ),
          isLoading: false,
          error: null,
          isSigningOut: false,
          signOutError: null,
          onRetry: _noOpAsync,
          onSignOut: _noOpAsync,
          service: null,
          leaveRequestService: service,
        ),
      ),
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave Requests'));
    await tester.pumpAndSettle();
    expect(find.byType(SupervisorLeaveRequestsPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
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

Future<void> _selectTomorrowAsSingleDay(WidgetTester tester) async {
  final today = DateUtils.dateOnly(DateTime.now());
  final tomorrow = today.add(const Duration(days: 1));
  await tester.tap(find.byKey(const Key('leave-date-picker')));
  await tester.pumpAndSettle();

  await _tapLeaveCalendarDate(tester, tomorrow, visibleMonth: today);
  await tester.tap(find.byKey(const Key('leave-date-done')));
  await tester.pumpAndSettle();
}

Future<void> _tapLeaveCalendarDate(
  WidgetTester tester,
  DateTime date, {
  required DateTime visibleMonth,
}) async {
  var currentMonth = DateTime(visibleMonth.year, visibleMonth.month);
  final targetMonth = DateTime(date.year, date.month);
  while (currentMonth.year < targetMonth.year ||
      (currentMonth.year == targetMonth.year &&
          currentMonth.month < targetMonth.month)) {
    await tester.tap(find.byKey(const Key('leave-calendar-next-month')));
    await tester.pumpAndSettle();
    currentMonth = DateTime(currentMonth.year, currentMonth.month + 1);
  }
  while (currentMonth.year > targetMonth.year ||
      (currentMonth.year == targetMonth.year &&
          currentMonth.month > targetMonth.month)) {
    await tester.tap(find.byKey(const Key('leave-calendar-previous-month')));
    await tester.pumpAndSettle();
    currentMonth = DateTime(currentMonth.year, currentMonth.month - 1);
  }

  await tester.tap(
    find.byKey(
      Key('leave-calendar-day-${date.year}-${date.month}-${date.day}'),
    ),
  );
  await tester.pumpAndSettle();
}

LeaveRequest _leaveRequest({
  required String id,
  required String userId,
  required String role,
  required String status,
  String reason = 'Personal work that needs time.',
  String? reviewRemark,
}) {
  final name = switch (role) {
    'worker' => 'Asha Worker',
    'crew_leader' => 'Ravi Leader',
    'inspector' => 'Mina Inspector',
    _ => 'Employee',
  };
  return LeaveRequest(
    id: id,
    userId: userId,
    startDate: DateTime(2026, 12, 30),
    endDate: DateTime(2026, 12, 31),
    totalDays: 2,
    reason: reason,
    status: status,
    createdAt: DateTime.now(),
    reviewedBy: status == 'pending' ? null : 'supervisor-1',
    reviewedAt: status == 'pending' ? null : DateTime.now(),
    reviewRemark: reviewRemark,
    employeeName: name,
    employeeMunicipalId: 'ID-$userId',
    employeeRole: role,
  );
}

Future<void> _noOpAsync() async {}

void _expectWelcomeCardAsset(WidgetTester tester, String assetName) {
  final imageFinder = find.byKey(const Key('welcome-card-background'));
  final image = tester.widget<Image>(imageFinder);
  expect(
    image.image,
    isA<AssetImage>().having(
      (asset) => asset.assetName,
      'assetName',
      assetName,
    ),
  );
  expect(image.fit, BoxFit.cover);
  final transform = tester.widget<Transform>(
    find.ancestor(of: imageFinder, matching: find.byType(Transform)).first,
  );
  expect(transform.transform.getMaxScaleOnAxis(), closeTo(1.05, 0.001));
  expect(
    tester.widget<Card>(find.byKey(const Key('welcome-card'))).clipBehavior,
    Clip.antiAlias,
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
    this.pendingProfile,
    this.profileError,
    this.taskError,
  });

  EmployeeDashboardData dashboard;
  final Completer<List<EmployeeTask>>? pendingTasks;
  final Completer<EmployeeProfile>? pendingProfile;
  final Object? profileError;
  final Object? taskError;
  String? requestedTaskId;
  int dashboardLoadCount = 0;

  @override
  Future<EmployeeProfile> loadEmployeeProfile() async {
    if (profileError != null) throw profileError!;
    if (pendingProfile != null) return pendingProfile!.future;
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

class _FakeSupervisorDashboardService implements SupervisorDashboardService {
  _FakeSupervisorDashboardService(this.snapshot);

  SupervisorDashboardSnapshot snapshot;
  TaskRecord? lastCreatedTask;

  @override
  Future<String> createEvidenceSignedUrl(String storagePath) {
    throw UnimplementedError();
  }

  @override
  Future<SupervisorDashboardSnapshot> loadDashboard() async => snapshot;

  @override
  Future<TaskRecord> createTask({
    required String title,
    required String department,
    required String taskType,
    required String address,
    required String priority,
    String? description,
    String? dueDate,
    String? instructions,
  }) async {
    final task = TaskRecord(
      taskId: 'TASK-CREATED-${snapshot.tasks.length}',
      title: title,
      department: department,
      taskType: taskType,
      address: address,
      priority: priority,
      description: description,
      instructions: instructions,
      dueDate: dueDate,
      status: 'created',
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    lastCreatedTask = task;
    snapshot = SupervisorDashboardSnapshot(
      tasks: [...snapshot.tasks, task],
      workforce: snapshot.workforce,
      assignments: snapshot.assignments,
    );
    return task;
  }

  @override
  Future<SupervisorTaskDetails> loadTaskDetails(String taskId) {
    throw UnimplementedError();
  }

  @override
  Future<void> saveAssignments({
    required String taskId,
    required List<String> workerIds,
    required String? crewLeaderId,
    required String? inspectorId,
  }) async {
    throw UnimplementedError();
  }
}

class _FakeLeaveRequestService implements LeaveRequestService {
  final List<LeaveRequest> requests = [];
  final StreamController<void> _employeeChanges =
      StreamController<void>.broadcast(sync: true);
  final StreamController<void> _supervisorChanges =
      StreamController<void>.broadcast(sync: true);
  int submissionCount = 0;

  void seed(LeaveRequest request) {
    requests.add(request);
  }

  LeaveRequest requestById(String id) =>
      requests.firstWhere((request) => request.id == id);

  @override
  Stream<List<LeaveRequest>> watchMyRequests(String userId) async* {
    List<LeaveRequest> forEmployee() =>
        requests.where((request) => request.userId == userId).toList();

    yield forEmployee();
    await for (final _ in _employeeChanges.stream) {
      yield forEmployee();
    }
  }

  @override
  Stream<void> watchSupervisorChanges() async* {
    yield null;
    await for (final _ in _supervisorChanges.stream) {
      yield null;
    }
  }

  @override
  Future<LeaveRequest> submitRequest({
    required String userId,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
  }) async {
    submissionCount++;
    final request = LeaveRequest(
      id: 'submitted-$submissionCount',
      userId: userId,
      startDate: startDate,
      endDate: endDate,
      totalDays: endDate.difference(startDate).inDays + 1,
      reason: reason,
      status: 'pending',
      createdAt: DateTime.now(),
    );
    requests.insert(0, request);
    _notifyChanged();
    return request;
  }

  @override
  Future<List<LeaveRequest>> loadSupervisorRequests() async =>
      List<LeaveRequest>.of(requests);

  @override
  Future<void> reviewRequest({
    required String requestId,
    required String status,
    String? reviewRemark,
  }) async {
    final index = requests.indexWhere((request) => request.id == requestId);
    if (index < 0) throw StateError('Request was not found.');
    final request = requests[index];
    if (request.status != 'pending') {
      throw StateError('Request has already been reviewed.');
    }
    requests[index] = LeaveRequest(
      id: request.id,
      userId: request.userId,
      startDate: request.startDate,
      endDate: request.endDate,
      totalDays: request.totalDays,
      reason: request.reason,
      status: status,
      createdAt: request.createdAt,
      reviewedBy: 'supervisor-1',
      reviewedAt: DateTime.now(),
      reviewRemark: status == 'rejected' ? reviewRemark : null,
      employeeName: request.employeeName,
      employeeMunicipalId: request.employeeMunicipalId,
      employeeRole: request.employeeRole,
    );
    _notifyChanged();
  }

  void _notifyChanged() {
    _employeeChanges.add(null);
    _supervisorChanges.add(null);
  }

  Future<void> dispose() async {
    await _employeeChanges.close();
    await _supervisorChanges.close();
  }
}
