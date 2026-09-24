import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/config/app_config.dart';
import '../core/network/api_client.dart';
import '../features/feed/data/feed_repository.dart';
import '../features/feed/presentation/feed_page.dart';
import '../features/auth/providers/auth_controller.dart';
import '../features/social/data/social_repository.dart';
import '../features/profile/data/user_repository.dart';
import '../features/profile/presentation/profile_page.dart';
import '../features/upload/data/upload_service.dart';
import '../features/upload/presentation/upload_page.dart';
import '../features/notifications/data/notification_repository.dart';
import '../features/notifications/presentation/notifications_page.dart';

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);
final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(
    ref.watch(appConfigProvider),
    onUnauthorized: () =>
        ref.read(authControllerProvider.notifier).refreshAccessToken(),
  ),
);
final feedRepositoryProvider = Provider<FeedRepository>(
  (ref) => FeedRepository(ref.watch(apiClientProvider)),
);
final socialRepositoryProvider = Provider<SocialRepository>(
  (ref) => SocialRepository(ref.watch(apiClientProvider)),
);
final userRepositoryProvider = Provider<UserRepository>(
  (ref) => UserRepository(ref.watch(apiClientProvider)),
);
final uploadServiceProvider = Provider<UploadService>(
  (ref) => UploadService(ref.watch(apiClientProvider)),
);
final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(ref.watch(apiClientProvider)),
);

final appRouterProvider = Provider<GoRouter>(
  (ref) => GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomeShell()),
    ],
  ),
);

class MokiBoxApp extends ConsumerWidget {
  const MokiBoxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'MokiBox',
    debugShowCheckedModeBanner: false,
    theme: MokiBoxTheme.light,
    routerConfig: ref.watch(appRouterProvider),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  int _profileRefreshKey = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _selectedIndex,
      children: [
        const _HomePage(),
        const _CreatePage(),
        const _NotificationsPage(),
        _ProfilePage(key: ValueKey(_profileRefreshKey)),
      ],
    ),
    bottomNavigationBar: Container(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: Color(0xFF1E2824), width: 1),
        ),
      ),
      child: NavigationBar(
        selectedIndex: _selectedIndex,
        backgroundColor: const Color(0xFF0F1513),
        indicatorColor: const Color(0xFFFFB800).withValues(alpha: 0.22),
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
            if (index == 3) {
              _profileRefreshKey++;
            }
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Text('🌴', style: TextStyle(fontSize: 20)),
            selectedIcon: Text('🌴', style: TextStyle(fontSize: 22)),
            label: 'Jelajah',
          ),
          NavigationDestination(
            icon: Text('🍌', style: TextStyle(fontSize: 20)),
            selectedIcon: Text('🍌', style: TextStyle(fontSize: 22)),
            label: 'Kotak Moki',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_none_rounded, color: Color(0xFF94A3B8)),
            selectedIcon: Icon(Icons.notifications_rounded, color: Color(0xFFFFB800)),
            label: 'Kabar Moki',
          ),
          NavigationDestination(
            icon: Text('🐵', style: TextStyle(fontSize: 20)),
            selectedIcon: Text('🐵', style: TextStyle(fontSize: 22)),
            label: 'Profil Moki',
          ),
        ],
      ),
    ),
  );
}

class _HomePage extends ConsumerWidget {
  const _HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return FeedPage(
      repository: ref.watch(feedRepositoryProvider),
      socialRepository: ref.watch(socialRepositoryProvider),
      userRepository: ref.watch(userRepositoryProvider),
      accessToken: auth.asData?.value?.accessToken,
    );
  }
}

class _CreatePage extends ConsumerWidget {
  const _CreatePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => UploadPage(
    service: ref.watch(uploadServiceProvider),
    accessToken: ref.watch(authControllerProvider).asData?.value?.accessToken,
  );
}

class _NotificationsPage extends ConsumerWidget {
  const _NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => NotificationsPage(
    repository: ref.watch(notificationRepositoryProvider),
    accessToken: ref.watch(authControllerProvider).asData?.value?.accessToken,
  );
}

class _ProfilePage extends ConsumerWidget {
  const _ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final session = auth.asData?.value;
    if (session == null) {
      return const _ProfilePageGate();
    }
    return ProfilePage(
      repository: ref.watch(userRepositoryProvider),
      socialRepository: ref.watch(socialRepositoryProvider),
      accessToken: session.accessToken,
      onDeleteAccount: () async {
        await ref
            .read(userRepositoryProvider)
            .deleteAccount(session.accessToken);
        await ref.read(authControllerProvider.notifier).clearLocalSession();
      },
    );
  }
}

class _ProfilePageGate extends ConsumerWidget {
  const _ProfilePageGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return ColoredBox(
      color: const Color(0xFF0F1513),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB800).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFFB800).withValues(alpha: 0.3)),
                ),
                child: const Text('🐵', style: TextStyle(fontSize: 48)),
              ),
              const SizedBox(height: 20),
              const Text(
                'Selamat Datang di MokiBox!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Komunitas video pendek si Moki yang seru dan lincah 🌴🍌',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (auth.hasError) ...[
                Text(
                  auth.error.toString(),
                  style: const TextStyle(color: Colors.redAccent),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: auth.isLoading
                    ? null
                    : () => ref.read(authControllerProvider.notifier).signIn(),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFFB800),
                  foregroundColor: const Color(0xFF0D1311),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Text('🍌', style: TextStyle(fontSize: 18)),
                label: Text(
                  auth.isLoading ? 'Menghubungkan...' : 'Masuk ke Sarang Moki',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MokiBoxTheme {
  static ThemeData get light {
    const bananaGold = Color(0xFFFFB800);
    const jungleDark = Color(0xFF0F1513);
    const jungleCard = Color(0xFF17201D);

    return ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: bananaGold,
        primary: bananaGold,
        secondary: const Color(0xFF10B981),
        surface: jungleCard,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: jungleDark,
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0F1513),
        indicatorColor: bananaGold.withValues(alpha: 0.2),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: bananaGold,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            );
          }
          return const TextStyle(
            color: Color(0xFF8E9B94),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1B2420),
        hintStyle: const TextStyle(color: Colors.white38),
        labelStyle: const TextStyle(color: Colors.white70),
        border: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: bananaGold, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: bananaGold,
          foregroundColor: const Color(0xFF0F1513),
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: bananaGold,
          side: const BorderSide(color: Color(0xFF2C3B34)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF1B2420),
        contentTextStyle: TextStyle(color: Colors.white),
        showCloseIcon: true,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        bodyLarge: TextStyle(
          color: Color(0xFFCBD5E1),
          height: 1.45,
        ),
        labelLarge: TextStyle(
          color: bananaGold,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
      useMaterial3: true,
    );
  }
}
