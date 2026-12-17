import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../core/network/api_client.dart';
import '../features/auth/providers/auth_controller.dart';
import '../features/dm/data/chat_api_repository.dart';
import '../features/feed/data/feed_repository.dart';
import '../features/marketplace/data/marketplace_repository.dart';
import '../features/live/data/live_repository.dart';
import '../features/notifications/data/notification_repository.dart';
import '../features/profile/data/user_repository.dart';
import '../features/social/data/social_repository.dart';
import '../features/upload/data/upload_service.dart';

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

final marketplaceRepositoryProvider = Provider<MarketplaceRepository>(
  (ref) => MarketplaceRepository(ref.watch(apiClientProvider)),
);

final liveRepositoryProvider = Provider<LiveRepository>(
  (ref) => LiveRepository(ref.watch(apiClientProvider)),
);

final chatApiRepositoryProvider = Provider<ChatApiRepository>(
  (ref) => ChatApiRepository(ref.watch(apiClientProvider)),
);
