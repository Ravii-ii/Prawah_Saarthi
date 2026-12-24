import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:prawah_sarthi/screens/dashboard_page.dart';
import 'package:prawah_sarthi/screens/login_page.dart';
import 'package:prawah_sarthi/services/authentication_service.dart';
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
    final authenticationService = _FakeAuthenticationService();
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
    expect(authenticationService.lastIdentity, 'WRK-001');
    expect(authenticationService.lastPassword, '  pass  ');

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await authenticationService.dispose();
    await internetConnection.dispose();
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
  _FakeAuthenticationService({this.rejectSignIn = false});

  final bool rejectSignIn;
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
