import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/providers/auth_controller.dart';
import '../features/feed/presentation/feed_page.dart';
import '../features/feed/presentation/hashtag_page.dart';
import '../features/feed/presentation/video_detail_page.dart';
import '../features/marketplace/presentation/marketplace_page.dart';
import '../features/notifications/presentation/notifications_page.dart';
import '../features/profile/presentation/profile_page.dart';
import '../features/upload/presentation/upload_page.dart';
import '../features/live/presentation/live_page.dart';
import 'providers.dart';

export 'providers.dart';

final appRouterProvider = Provider<GoRouter>(
  (ref) => GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomeShell()),
      GoRoute(
        path: '/v/:id',
        builder: (context, state) => VideoDetailPage(
          videoId: state.pathParameters['id']!,
          repository: ref.read(feedRepositoryProvider),
          socialRepository: ref.read(socialRepositoryProvider),
          userRepository: ref.read(userRepositoryProvider),
          accessToken: ref.read(authControllerProvider).asData?.value?.accessToken,
        ),
      ),
      GoRoute(
        path: '/hashtags/:name',
        builder: (context, state) => HashtagPage(
          tagName: state.pathParameters['name']!,
          repository: ref.read(feedRepositoryProvider),
          socialRepository: ref.read(socialRepositoryProvider),
          userRepository: ref.read(userRepositoryProvider),
          accessToken: ref.read(authControllerProvider).asData?.value?.accessToken,
        ),
      ),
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
  int _feedRefreshKey = 0;
  int _notificationRefreshKey = 0;
  int _profileRefreshKey = 0;

  void _goToHome({bool refreshFeed = false}) {
    setState(() {
      _selectedIndex = 0;
      if (refreshFeed) {
        _feedRefreshKey++;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _selectedIndex == 5 ? 5 : _selectedIndex,
      children: [
        _HomePage(key: ValueKey(_feedRefreshKey)),
        _CreatePage(onUploadSuccess: () => _goToHome(refreshFeed: true)),
        _NotificationsPage(key: ValueKey(_notificationRefreshKey)),
        _ProfilePage(key: ValueKey(_profileRefreshKey)),
        const _MarketplaceTab(),
        const _LiveTab(),
      ],
    ),
    bottomNavigationBar: _MokiNavBar(
      selectedIndex: _selectedIndex,
      onSelected: (index) {
        setState(() {
          _selectedIndex = index;
          if (index == 2) {
            _notificationRefreshKey++;
          } else if (index == 3) {
            _profileRefreshKey++;
          }
        });
      },
    ),
  );
}

class _MokiNavBar extends StatelessWidget {
  const _MokiNavBar({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  Widget _item(IconData icon, IconData activeIcon, String label, int index) {
    final selected = selectedIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => onSelected(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 26,
              color: selected ? Colors.white : const Color(0xFF8A8A8A),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : const Color(0xFF8A8A8A),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Colors.black,
      border: Border(top: BorderSide(color: Color(0xFF1F1F1F), width: 0.5)),
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            _item(Icons.home_outlined, Icons.home_rounded, 'Beranda', 0),
            _item(
              Icons.storefront_outlined,
              Icons.storefront_rounded,
              'Pasar',
              4,
            ),
            _item(Icons.wifi_tethering_outlined, Icons.wifi_tethering, 'Live', 5),
            Expanded(
              child: InkWell(
                onTap: () => onSelected(1),
                child: Center(
                  child: Container(
                    width: 46,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFFC6F432),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: Colors.black,
                      size: 26,
                    ),
                  ),
                ),
              ),
            ),
            _item(
              Icons.notifications_none_rounded,
              Icons.notifications_rounded,
              'Notifikasi',
              2,
            ),
            _item(Icons.person_outline_rounded, Icons.person_rounded, 'Profil', 3),
          ],
        ),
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
  const _CreatePage({this.onUploadSuccess});

  final VoidCallback? onUploadSuccess;

  @override
  Widget build(BuildContext context, WidgetRef ref) => UploadPage(
    service: ref.watch(uploadServiceProvider),
    feedRepository: ref.watch(feedRepositoryProvider),
    accessToken: ref.watch(authControllerProvider).asData?.value?.accessToken,
    onUploadSuccess: onUploadSuccess,
  );
}

class _LiveTab extends ConsumerWidget {
  const _LiveTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) => LivePage(
    repository: ref.watch(liveRepositoryProvider),
    accessToken: ref.watch(authControllerProvider).asData?.value?.accessToken,
  );
}

class _MarketplaceTab extends ConsumerWidget {
  const _MarketplaceTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) => MarketplacePage(
    repository: ref.watch(marketplaceRepositoryProvider),
    userRepository: ref.watch(userRepositoryProvider),
    accessToken: ref.watch(authControllerProvider).asData?.value?.accessToken,
  );
}

class _NotificationsPage extends ConsumerWidget {
  const _NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => NotificationsPage(
    repository: ref.watch(notificationRepositoryProvider),
    feedRepository: ref.watch(feedRepositoryProvider),
    socialRepository: ref.watch(socialRepositoryProvider),
    userRepository: ref.watch(userRepositoryProvider),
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
      feedRepository: ref.watch(feedRepositoryProvider),
      accessToken: session.accessToken,
      onLogout: () => ref.read(authControllerProvider.notifier).signOut(),
      onDeleteAccount: () async {
        await ref
            .read(userRepositoryProvider)
            .deleteAccount(session.accessToken);
        // Also end the Zitadel browser session so the deleted account
        // isn't silently logged in again.
        await ref.read(authControllerProvider.notifier).signOut();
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
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_circle_outline_rounded, size: 52, color: Colors.white),
              ),
              const SizedBox(height: 20),
              const Text(
                'Masuk ke MokiBox',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Tonton dan bagikan video pendek.',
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
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.login_rounded, size: 20),
                label: Text(
                  auth.isLoading ? 'Menghubungkan...' : 'Masuk',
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
    const bananaGold = Color(0xFFC6F432);
    const jungleDark = Color(0xFF000000);
    const jungleCard = Color(0xFF121212);

    return ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: bananaGold,
        primary: bananaGold,
        secondary: const Color(0xFFFF3B5C),
        surface: jungleCard,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: jungleDark,
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.black,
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
        fillColor: const Color(0xFF1A1A1A),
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
          foregroundColor: Colors.black,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFF333333)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF1A1A1A),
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
