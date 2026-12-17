import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionManager {
  const SessionManager(this._storage);

  static const accessTokenKey = 'mokibox.access_token';
  static const refreshTokenKey = 'mokibox.refresh_token';
  static const idTokenKey = 'mokibox.id_token';
  static const expiryKey = 'mokibox.access_token_expiry';

  final FlutterSecureStorage _storage;

  Future<String?> readAccessToken() => _storage.read(key: accessTokenKey);

  Future<SessionTokens?> readSession() async {
    final accessToken = await _storage.read(key: accessTokenKey);
    if (accessToken == null || accessToken.isEmpty) return null;
    return SessionTokens(
      accessToken: accessToken,
      refreshToken: await _storage.read(key: refreshTokenKey),
      idToken: await _storage.read(key: idTokenKey),
      expiresAt: DateTime.tryParse(await _storage.read(key: expiryKey) ?? ''),
    );
  }

  Future<void> saveAccessToken(String token) {
    return _storage.write(key: accessTokenKey, value: token);
  }

  Future<void> saveSession(SessionTokens session) async {
    await _storage.write(key: accessTokenKey, value: session.accessToken);
    await _writeOptional(refreshTokenKey, session.refreshToken);
    await _writeOptional(idTokenKey, session.idToken);
    await _writeOptional(expiryKey, session.expiresAt?.toIso8601String());
  }

  Future<void> clear() async {
    await _storage.delete(key: accessTokenKey);
    await _storage.delete(key: refreshTokenKey);
    await _storage.delete(key: idTokenKey);
    await _storage.delete(key: expiryKey);
  }

  Future<void> _writeOptional(String key, String? value) {
    if (value == null || value.isEmpty) return _storage.delete(key: key);
    return _storage.write(key: key, value: value);
  }
}

class SessionTokens {
  const SessionTokens({
    required this.accessToken,
    this.refreshToken,
    this.idToken,
    this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final String? idToken;
  final DateTime? expiresAt;
}
