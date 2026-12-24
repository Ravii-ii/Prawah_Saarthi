import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class AuthenticationService {
  bool get isAuthenticated;

  String? get userEmail;

  Stream<void> get signedOutEvents;

  Future<void> signIn(String identity, String password);

  Future<void> signOut();
}

class SupabaseAuthenticationService implements AuthenticationService {
  SupabaseAuthenticationService(this._client);

  static const _workIdFunction = 'login-with-municipal-id';

  final SupabaseClient _client;

  @override
  bool get isAuthenticated => _client.auth.currentSession != null;

  @override
  String? get userEmail => _client.auth.currentUser?.email;

  @override
  Stream<void> get signedOutEvents => _client.auth.onAuthStateChange
      .where((state) => state.event == AuthChangeEvent.signedOut)
      .map((_) {});

  @override
  Future<void> signIn(String identity, String password) async {
    if (identity.contains('@')) {
      final response = await _client.auth.signInWithPassword(
        email: identity,
        password: password,
      );
      if (response.session == null) {
        throw const FormatException(
          'Supabase returned no authenticated session.',
        );
      }
      return;
    }

    final response = await _client.functions.invoke(
      _workIdFunction,
      body: {'municipal_id': identity.toUpperCase(), 'password': password},
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException(
        'Work ID sign-in returned an invalid response.',
      );
    }

    final accessToken = data['access_token'];
    final refreshToken = data['refresh_token'];
    if (accessToken is! String || refreshToken is! String) {
      throw const FormatException(
        'Work ID sign-in returned an invalid session.',
      );
    }

    await _client.auth.setSession(refreshToken, accessToken: accessToken);
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}
