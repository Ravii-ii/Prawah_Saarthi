import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class AuthenticationService {
  bool get isAuthenticated;

  String? get userEmail;

  String? get userId;

  String? get userDisplayName;

  String? get roleClaim;

  Stream<void> get signedOutEvents;

  Future<void> signIn(String identity, String password);

  Future<void> signOut();
}

class SupabaseAuthenticationService implements AuthenticationService {
  SupabaseAuthenticationService(this._client);

  static const _workIdFunction = 'login-with-municipal-id';

  final SupabaseClient _client;
  String? _municipalDisplayName;
  String? _municipalRoleClaim;

  @override
  bool get isAuthenticated => _client.auth.currentSession != null;

  @override
  String? get userEmail => _client.auth.currentUser?.email;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  String? get userDisplayName {
    final municipalDisplayName = _municipalDisplayName;
    if (municipalDisplayName != null && municipalDisplayName.isNotEmpty) {
      return municipalDisplayName;
    }

    final user = _client.auth.currentUser;
    final metadata = user?.userMetadata;
    final firstName = metadata?['first_name'];
    final lastName = metadata?['last_name'];
    if (firstName is String || lastName is String) {
      final name = [
        if (firstName is String) firstName.trim(),
        if (lastName is String) lastName.trim(),
      ].where((part) => part.isNotEmpty).join(' ');
      if (name.isNotEmpty) return name;
    }

    for (final key in ['full_name', 'display_name', 'name']) {
      final value = metadata?[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }

    final email = user?.email;
    if (email == null || email.isEmpty) return null;
    return email.split('@').first;
  }

  @override
  String? get roleClaim {
    final municipalRoleClaim = _municipalRoleClaim;
    if (municipalRoleClaim != null) return municipalRoleClaim;
    final claim = _client.auth.currentUser?.appMetadata['role'];
    return claim is String ? claim : null;
  }

  @override
  Stream<void> get signedOutEvents => _client.auth.onAuthStateChange
      .where((state) => state.event == AuthChangeEvent.signedOut)
      .map((_) {});

  @override
  Future<void> signIn(String identity, String password) async {
    _municipalDisplayName = null;
    _municipalRoleClaim = null;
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
    final role = data['role'];
    _municipalRoleClaim = role is String ? role : null;
    final firstName = data['first_name'];
    final lastName = data['last_name'];
    if (firstName is String || lastName is String) {
      final name = [
        if (firstName is String) firstName.trim(),
        if (lastName is String) lastName.trim(),
      ].where((part) => part.isNotEmpty).join(' ');
      _municipalDisplayName = name.isEmpty ? null : name;
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    _municipalDisplayName = null;
    _municipalRoleClaim = null;
  }
}
