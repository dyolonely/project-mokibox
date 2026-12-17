import 'package:flutter_appauth/flutter_appauth.dart';

import '../../../core/config/app_config.dart';
import '../../../core/storage/session_manager.dart';

class AuthService {
  AuthService({required this._config, required this._sessions});

  final AppConfig _config;
  final SessionManager _sessions;
  final FlutterAppAuth _appAuth = const FlutterAppAuth();

  Future<SessionTokens> signIn() async {
    _validateOidcConfig();
    final response = await _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        _config.zitadelNativeClientId,
        _config.zitadelRedirectUri,
        issuer: _config.zitadelIssuerUrl,
        scopes: _scopes,
      ),
    );
    final accessToken = response.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw const AuthException('Zitadel tidak mengembalikan access token.');
    }
    final session = SessionTokens(
      accessToken: accessToken,
      refreshToken: response.refreshToken,
      idToken: response.idToken,
      expiresAt: response.accessTokenExpirationDateTime,
    );
    await _sessions.saveSession(session);
    return session;
  }

  Future<SessionTokens?> restore() async {
    final session = await _sessions.readSession();
    if (session == null || !_needsRefresh(session)) return session;
    final refreshed = await refresh(session);
    if (refreshed == null) await _sessions.clear();
    return refreshed;
  }

  Future<SessionTokens?> refresh(SessionTokens session) async {
    if (session.refreshToken == null || session.refreshToken!.isEmpty) {
      return null;
    }

    try {
      final response = await _appAuth.token(
        TokenRequest(
          _config.zitadelNativeClientId,
          _config.zitadelRedirectUri,
          issuer: _config.zitadelIssuerUrl,
          refreshToken: session.refreshToken,
          scopes: _scopes,
        ),
      );
      final accessToken = response.accessToken;
      if (accessToken == null || accessToken.isEmpty) {
        throw const AuthException(
          'Refresh token tidak mengembalikan access token.',
        );
      }
      final refreshed = SessionTokens(
        accessToken: accessToken,
        refreshToken: response.refreshToken ?? session.refreshToken,
        idToken: response.idToken ?? session.idToken,
        expiresAt: response.accessTokenExpirationDateTime,
      );
      await _sessions.saveSession(refreshed);
      return refreshed;
    } on Exception {
      return null;
    }
  }

  void _validateOidcConfig() {
    if (_config.zitadelNativeClientId.isEmpty ||
        _config.zitadelApiClientId.isEmpty ||
        _config.oidcApiProjectId.isEmpty ||
        !_config.zitadelIssuerUrl.startsWith('https://')) {
      throw const AuthException(
        'Konfigurasi login belum lengkap. Isi OIDC_CLIENT_ID, '
        'OIDC_API_CLIENT_ID, OIDC_API_PROJECT_ID, dan HTTPS issuer saat build.',
      );
    }
  }

  bool _needsRefresh(SessionTokens session) {
    final expiresAt = session.expiresAt;
    return expiresAt != null &&
        expiresAt.isBefore(
          DateTime.now().toUtc().add(const Duration(minutes: 1)),
        );
  }

  List<String> get _scopes => [
    'openid',
    'profile',
    'offline_access',
    'urn:zitadel:iam:org:project:id:${_config.oidcApiProjectId}:aud',
  ];

  Future<void> signOut({String? idToken}) async {
    try {
      if (idToken != null && idToken.isNotEmpty) {
        await _appAuth.endSession(
          EndSessionRequest(
            idTokenHint: idToken,
            postLogoutRedirectUrl: _config.zitadelRedirectUri,
            issuer: _config.zitadelIssuerUrl,
          ),
        );
      }
    } catch (_) {
      // Browser logout cancelled/failed: still clear the local session.
    } finally {
      await _sessions.clear();
    }
  }

  Future<void> clearLocalSession() => _sessions.clear();
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}
