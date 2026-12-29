import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/dashboard_page.dart';
import 'screens/login_page.dart';
import 'services/authentication_service.dart';
import 'services/leave_request_service.dart';
import 'services/secure_auth_local_storage.dart';
import 'services/supervisor_dashboard_service.dart';
import 'services/task_dashboard_service.dart';
import 'supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AuthenticationService? authenticationService;
  TaskDashboardService? taskDashboardService;
  SupervisorDashboardService? supervisorDashboardService;
  LeaveRequestService? leaveRequestService;
  if (isSupabaseConfigured) {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureAuthLocalStorage(
          sessionKey: 'prawah_saarthi.supabase.session',
        ),
      ),
      debug: false,
    );
    final client = Supabase.instance.client;
    authenticationService = SupabaseAuthenticationService(client);
    taskDashboardService = SupabaseTaskDashboardService(client);
    supervisorDashboardService = SupabaseSupervisorDashboardService(client);
    leaveRequestService = SupabaseLeaveRequestService(client);
  }

  runApp(
    MyApp(
      authenticationService: authenticationService,
      taskDashboardService: taskDashboardService,
      supervisorDashboardService: supervisorDashboardService,
      leaveRequestService: leaveRequestService,
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    this.authenticationService,
    this.taskDashboardService,
    this.supervisorDashboardService,
    this.leaveRequestService,
  });

  final AuthenticationService? authenticationService;
  final TaskDashboardService? taskDashboardService;
  final SupervisorDashboardService? supervisorDashboardService;
  final LeaveRequestService? leaveRequestService;

  @override
  Widget build(BuildContext context) {
    const brandColor = Color(0xFF087D68);

    return MaterialApp(
      title: 'Prawah Saarthi',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: brandColor),
        scaffoldBackgroundColor: const Color(0xFFF4F8F8),
        useMaterial3: true,
      ),
      home: authenticationService?.isAuthenticated == true
          ? DashboardPage(
              authenticationService: authenticationService!,
              taskDashboardService: taskDashboardService,
              supervisorDashboardService: supervisorDashboardService,
              leaveRequestService: leaveRequestService,
            )
          : LoginPage(
              authenticationService: authenticationService,
              taskDashboardService: taskDashboardService,
              supervisorDashboardService: supervisorDashboardService,
              leaveRequestService: leaveRequestService,
            ),
    );
  }
}
