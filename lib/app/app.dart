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

  static const _pages = [
    _HomePage(),
    _CreatePage(),
    _NotificationsPage(),
    _ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(index: _selectedIndex, children: _pages),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (index) => setState(() => _selectedIndex = index),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.add_box_outlined),
          selectedIcon: Icon(Icons.add_box),
          label: 'Create',
        ),
        NavigationDestination(
          icon: Icon(Icons.notifications_none),
          selectedIcon: Icon(Icons.notifications),
          label: 'Notifikasi',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Profil',
        ),
      ],
    ),
  );
}

class _HomePage extends ConsumerWidget {
  const _HomePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return FeedPage(
      repository: ref.watch(feedRepositoryProvider),
      socialRepository: ref.watch(socialRepositoryProvider),
      accessToken: auth.asData?.value?.accessToken,
    );
  }
}

class _CreatePage extends ConsumerWidget {
  const _CreatePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) => UploadPage(
    service: ref.watch(uploadServiceProvider),
    accessToken: ref.watch(authControllerProvider).asData?.value?.accessToken,
  );
}

class _NotificationsPage extends ConsumerWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) => NotificationsPage(
    repository: ref.watch(notificationRepositoryProvider),
    accessToken: ref.watch(authControllerProvider).asData?.value?.accessToken,
  );
}

class _ProfilePage extends ConsumerWidget {
  const _ProfilePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final session = auth.asData?.value;
    if (session == null) {
      return const _ProfilePageGate();
    }
    return ProfilePage(
      repository: ref.watch(userRepositoryProvider),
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
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (auth.hasError) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(auth.error.toString(), textAlign: TextAlign.center),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: auth.isLoading
                ? null
                : () => ref.read(authControllerProvider.notifier).signIn(),
            icon: const Icon(Icons.login),
            label: Text(
              auth.isLoading ? 'Menghubungkan...' : 'Login dengan Zitadel',
            ),
          ),
        ],
      ),
    );
  }
}

class MokiBoxTheme {
  static ThemeData get light {
    const ink = Color(0xFF17211B);
    const lime = Color(0xFFB7E35A);
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: lime,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: const Color(0xFFF4F5EE),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Color(0xFFF4F5EE),
        indicatorColor: lime,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide(color: lime, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          color: ink,
          fontWeight: FontWeight.w800,
          letterSpacing: 0,
        ),
        bodyLarge: TextStyle(
          color: Color(0xFF536057),
          height: 1.45,
          letterSpacing: 0,
        ),
        labelLarge: TextStyle(
          color: Color(0xFF536057),
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
        ),
      ),
      useMaterial3: true,
    );
  }
}
