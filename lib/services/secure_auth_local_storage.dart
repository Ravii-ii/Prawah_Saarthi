import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureAuthLocalStorage extends LocalStorage {
  SecureAuthLocalStorage({required this.sessionKey});

  static const _secureStorage = FlutterSecureStorage();

  final String sessionKey;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() => _secureStorage.read(key: sessionKey);

  @override
  Future<void> removePersistedSession() =>
      _secureStorage.delete(key: sessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _secureStorage.write(key: sessionKey, value: persistSessionString);
}
