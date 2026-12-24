import 'dart:async';

import 'package:flutter/material.dart';

import '../services/authentication_service.dart';
import 'login_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.authenticationService});

  final AuthenticationService authenticationService;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final StreamSubscription<void> _signedOutSubscription;
  bool _isSigningOut = false;
  bool _returningToLogin = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _signedOutSubscription = widget.authenticationService.signedOutEvents
        .listen((_) => _returnToLogin());
  }

  @override
  void dispose() {
    unawaited(_signedOutSubscription.cancel());
    super.dispose();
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
        builder: (_) =>
            LoginPage(authenticationService: widget.authenticationService),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Prawah Saarthi'),
        actions: [
          TextButton.icon(
            onPressed: _isSigningOut ? null : _signOut,
            icon: _isSigningOut
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.water_drop_outlined,
                  size: 56,
                  color: Color(0xFF087D68),
                ),
                const SizedBox(height: 16),
                Text(
                  'You’re signed in',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: const Color(0xFF173B4A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.authenticationService.userEmail ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF667780)),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 18),
                  Text(
                    _errorMessage!,
                    style: const TextStyle(color: Color(0xFFB42318)),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
