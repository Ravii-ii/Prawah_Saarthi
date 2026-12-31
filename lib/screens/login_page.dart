import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/authentication_service.dart';
import '../services/leave_request_service.dart';
import '../services/notification_service.dart';
import '../services/supervisor_dashboard_service.dart';
import '../services/task_dashboard_service.dart';
import '../services/task_report_service.dart';
import 'dashboard_page.dart';

class LoginPage extends StatefulWidget {
  LoginPage({
    super.key,
    this.authenticationService,
    this.taskDashboardService,
    this.supervisorDashboardService,
    this.leaveRequestService,
    this.notificationService,
    this.taskReportService,
    InternetConnection? internetConnection,
  }) : _internetConnection = internetConnection ?? InternetConnection();

  final AuthenticationService? authenticationService;
  final TaskDashboardService? taskDashboardService;
  final SupervisorDashboardService? supervisorDashboardService;
  final LeaveRequestService? leaveRequestService;
  final NotificationService? notificationService;
  final TaskReportService? taskReportService;
  final InternetConnection _internetConnection;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _municipalIdPattern = RegExp(
    r'^(WRK|INS|SUP|CL)-\d{3}$',
    caseSensitive: false,
  );

  final _formKey = GlobalKey<FormState>();
  final _identityController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isSubmitting = false;
  String? _submissionMessage;

  @override
  void initState() {
    super.initState();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  }

  @override
  void dispose() {
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      ),
    );
    _identityController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateIdentity(String? value) {
    final identity = value?.trim() ?? '';
    if (identity.isEmpty) {
      return 'Please enter your Email / Municipal ID.';
    }

    if (_emailPattern.hasMatch(identity) ||
        _municipalIdPattern.hasMatch(identity)) {
      return null;
    }

    return 'Enter a valid email address or Municipal ID '
        '(e.g. WRK-001, INS-001, SUP-001, or CL-001).';
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    _identityController.text = _identityController.text.trim();
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() {
        _submissionMessage = null;
      });
      return;
    }

    final authenticationService = widget.authenticationService;
    if (authenticationService == null) {
      setState(() {
        _submissionMessage =
            'Supabase is not configured. Check supabase_config.json.';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _submissionMessage = null;
    });

    try {
      final hasInternet = await widget._internetConnection.hasInternetAccess;
      if (!mounted) return;

      if (!hasInternet) {
        setState(() {
          _submissionMessage = 'No internet connection. Please try again.';
        });
        return;
      }

      await authenticationService.signIn(
        _identityController.text,
        _passwordController.text,
      );
      if (!mounted) return;

      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (_) => DashboardPage(
            authenticationService: authenticationService,
            taskDashboardService: widget.taskDashboardService,
            supervisorDashboardService: widget.supervisorDashboardService,
            leaveRequestService: widget.leaveRequestService,
            notificationService: widget.notificationService,
            taskReportService: widget.taskReportService,
          ),
        ),
      );
    } on AuthRetryableFetchException {
      _showSubmissionError('No internet connection. Please try again.');
    } on AuthException catch (error) {
      final statusCode = error.statusCode;
      _showSubmissionError(
        statusCode == '400' || statusCode == '401'
            ? 'Invalid Email / Municipal ID or Password.'
            : 'Authentication server error. Please try again later.',
      );
    } on FunctionException catch (error) {
      _showSubmissionError(
        error.status == 401
            ? 'Invalid Email / Municipal ID or Password.'
            : error.status == 0
            ? 'No internet connection. Please try again.'
            : error.status == 404
            ? 'Work ID sign-in is not deployed yet.'
            : 'Authentication server error. Please try again later.',
      );
    } on TimeoutException {
      _showSubmissionError('No internet connection. Please try again.');
    } on PlatformException {
      _showSubmissionError(
        'Could not securely save your session. Please try again.',
      );
    } on FormatException {
      _showSubmissionError(
        'Authentication server error. Please try again later.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  void _showSubmissionError(String message) {
    if (!mounted) return;
    setState(() {
      _submissionMessage = message;
    });
  }

  void _clearSubmissionMessage() {
    if (_submissionMessage == null) return;
    setState(() {
      _submissionMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final safeAreaTop = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(
            child: Image(
              key: Key('login-background'),
              image: AssetImage('assets/images/login_background.png'),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
          Scaffold(
            backgroundColor: Colors.transparent,
            resizeToAvoidBottomInset: true,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final logoTopSpacing =
                      (MediaQuery.sizeOf(context).width * 0.42 -
                              safeAreaTop -
                              16 -
                              57.5)
                          .clamp(0.0, double.infinity)
                          .toDouble();
                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 32).clamp(
                          0,
                          double.infinity,
                        ),
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(height: logoTopSpacing),
                              Center(
                                child: Container(
                                  key: const Key('login-logo-frame'),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(34),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.3,
                                      ),
                                      width: 1.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.18,
                                        ),
                                        blurRadius: 22,
                                        offset: const Offset(0, 9),
                                      ),
                                    ],
                                  ),
                                  child: Container(
                                    width: 92,
                                    height: 92,
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(
                                        color: const Color(0xFFCFF5DF)
                                            .withValues(alpha: 0.5),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: Image.asset(
                                        'assets/images/prawah_saarthi_logo.png',
                                        fit: BoxFit.contain,
                                        semanticLabel: 'Prawah Sarthi logo',
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Prawah Sarthi',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'PT Serif',
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  fontStyle: FontStyle.italic,
                                  height: 1.1,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Municipal Field Operations',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFFCFF5DF),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 24),
                              Container(
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.18,
                                      ),
                                      blurRadius: 30,
                                      offset: const Offset(0, 14),
                                    ),
                                  ],
                                ),
                                child: Form(
                                  key: _formKey,
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'Welcome back',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              color: const Color(0xFF173B4A),
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 5),
                                      const Text(
                                        'Sign in with your registered account.',
                                        style: TextStyle(
                                          color: Color(0xFF667780),
                                          height: 1.4,
                                        ),
                                      ),
                                      const SizedBox(height: 20),
                                      const _FieldLabel('Email / Municipal ID'),
                                      const SizedBox(height: 8),
                                      TextFormField(
                                        key: const Key('identity-field'),
                                        controller: _identityController,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        validator: _validateIdentity,
                                        onChanged: (_) =>
                                            _clearSubmissionMessage(),
                                        decoration: _inputDecoration(
                                          hint: 'Email address or Municipal ID',
                                          icon: Icons.badge_outlined,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      const _FieldLabel('Password'),
                                      const SizedBox(height: 8),
                                      TextFormField(
                                        key: const Key('password-field'),
                                        controller: _passwordController,
                                        obscureText: !_isPasswordVisible,
                                        textInputAction: TextInputAction.done,
                                        validator: _validatePassword,
                                        onChanged: (_) =>
                                            _clearSubmissionMessage(),
                                        onFieldSubmitted: (_) => _submit(),
                                        decoration:
                                            _inputDecoration(
                                              hint: 'Enter your password',
                                              icon: Icons.lock_outline,
                                            ).copyWith(
                                              suffixIcon: IconButton(
                                                key: const Key(
                                                  'toggle-password-visibility',
                                                ),
                                                tooltip: _isPasswordVisible
                                                    ? 'Hide password'
                                                    : 'Show password',
                                                onPressed: () {
                                                  setState(() {
                                                    _isPasswordVisible =
                                                        !_isPasswordVisible;
                                                  });
                                                },
                                                icon: Icon(
                                                  _isPasswordVisible
                                                      ? Icons
                                                            .visibility_off_outlined
                                                      : Icons
                                                            .visibility_outlined,
                                                  color: const Color(
                                                    0xFF667780,
                                                  ),
                                                ),
                                              ),
                                            ),
                                      ),
                                      if (_submissionMessage != null) ...[
                                        const SizedBox(height: 16),
                                        _ErrorMessage(
                                          message: _submissionMessage!,
                                        ),
                                      ],
                                      const SizedBox(height: 22),
                                      SizedBox(
                                        height: 54,
                                        child: FilledButton(
                                          key: const Key('login-button'),
                                          onPressed: _isSubmitting
                                              ? null
                                              : _submit,
                                          style: FilledButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFF2A5D4C,
                                            ),
                                            foregroundColor: Colors.white,
                                            disabledBackgroundColor:
                                                const Color(0xFF7FAFA4),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                          ),
                                          child: _isSubmitting
                                              ? const SizedBox(
                                                  width: 22,
                                                  height: 22,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2.5,
                                                        color: Colors.white,
                                                      ),
                                                )
                                              : const Text(
                                                  'Sign In',
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              const Text(
                                'For authorized Prawah Sarthi municipal personnel\n'
                                'For password assistance, contact your supervisor or administrator.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFFCFF5DF),
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, color: const Color(0xFF71818A), size: 21),
      filled: true,
      fillColor: const Color(0xFFF9FBFB),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDCE5E6)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFDCE5E6)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFF087D68), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFB42318)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Color(0xFFB42318), width: 1.5),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: Color(0xFF243E49),
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3F1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF4C7C2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 19, color: Color(0xFFB42318)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF912018),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
