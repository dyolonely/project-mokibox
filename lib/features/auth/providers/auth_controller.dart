import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/config/app_config.dart';
import '../../../core/storage/session_manager.dart';
import '../data/auth_service.dart';

final authConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

final sessionManagerProvider = Provider<SessionManager>(
  (ref) => SessionManager(const FlutterSecureStorage()),
);

final authServiceProvider = Provider<AuthService>(
  (ref) => AuthService(
    config: ref.watch(authConfigProvider),
    sessions: ref.watch(sessionManagerProvider),
  ),
);

final authControllerProvider =
    AsyncNotifierProvider<AuthController, SessionTokens?>(AuthController.new);

class AuthController extends AsyncNotifier<SessionTokens?> {
  @override
  Future<SessionTokens?> build() {
    return ref.read(authServiceProvider).restore();
  }

  Future<void> signIn() async {
    state = const AsyncLoading();
    try {
      state = AsyncData(await ref.read(authServiceProvider).signIn());
    } on FlutterAppAuthUserCancelledException {
      // User closed the login page; just go back to the login screen.
      state = const AsyncData(null);
    } catch (error, stack) {
      state = AsyncError(error, stack);
    }
  }

  Future<void> signOut() async {
    final current = state.asData?.value;
    state = const AsyncLoading();
    try {
      await ref.read(authServiceProvider).signOut(idToken: current?.idToken);
    } catch (_) {
      await ref.read(authServiceProvider).clearLocalSession();
    }
    // Always end logged out so the user is never stuck.
    state = const AsyncData(null);
  }

  Future<void> clearLocalSession() async {
    await ref.read(authServiceProvider).clearLocalSession();
    state = const AsyncData(null);
  }

  Future<String?> refreshAccessToken() async {
    final current = state.asData?.value;
    if (current == null) return null;
    final refreshed = await ref.read(authServiceProvider).refresh(current);
    if (refreshed == null) {
      state = const AsyncData(null);
      return null;
    }
    state = AsyncData(refreshed);
    return refreshed.accessToken;
  }
}
