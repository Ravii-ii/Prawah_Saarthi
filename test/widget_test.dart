import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:prawah_sarthi/screens/login_page.dart';

void main() {
  testWidgets(
    'login validates required fields and toggles password visibility',
    (tester) async {
      final internetConnection = _testInternetConnection();
      await tester.pumpWidget(
        MaterialApp(home: LoginPage(internetConnection: internetConnection)),
      );

      expect(find.text('Prawah Saarthi'), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('password-field')),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isTrue,
      );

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
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('password-field')),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isFalse,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await internetConnection.dispose();
    },
  );

  testWidgets('login trims identity and does not fake a successful sign-in', (
    tester,
  ) async {
    final internetConnection = _testInternetConnection();
    await tester.pumpWidget(
      MaterialApp(home: LoginPage(internetConnection: internetConnection)),
    );

    await tester.enterText(find.byKey(const Key('identity-field')), 'invalid');
    await tester.enterText(find.byKey(const Key('password-field')), '  pass  ');
    await tester.ensureVisible(find.byKey(const Key('login-button')));
    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pump();

    expect(
      find.text('Enter a valid email address or Municipal ID (e.g. WRK-001).'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('identity-field')),
      '  WRK-001  ',
    );
    await tester.pump();
    expect(
      find.text('Enter a valid email address or Municipal ID (e.g. WRK-001).'),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('login-button')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Sign-in is not configured yet.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('identity-field')))
          .controller!
          .text,
      'WRK-001',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('password-field')))
          .controller!
          .text,
      '  pass  ',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await internetConnection.dispose();
  });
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
