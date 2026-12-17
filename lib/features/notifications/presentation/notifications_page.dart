import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/media/avatar_helper.dart';
import '../../dm/presentation/dm_badge_button.dart';
import '../../feed/data/feed_repository.dart';
import '../../feed/presentation/video_detail_page.dart';
import '../../profile/data/user_repository.dart';
import '../../profile/presentation/profile_page.dart';
import '../../social/data/social_repository.dart';
import '../data/notification_repository.dart';
import '../models/notification.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    required this.repository,
    required this.accessToken,
    this.feedRepository,
    this.socialRepository,
    this.userRepository,
    super.key,
  });

  final NotificationRepository repository;
  final String? accessToken;
  final FeedRepository? feedRepository;
  final SocialRepository? socialRepository;
  final UserRepository? userRepository;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _items = <NotificationItem>[];
  String? _nextCursor;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;
  bool _markingRead = false;
  Timer? _autoRefreshTimer;

  int get _unreadCount => _items.where((item) => !item.isRead).length;

  @override
  void initState() {
    super.initState();
    _load();
    // Otomatis memeriksa notifikasi baru setiap 15 detik saat halaman dibuka
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && !_loading && !_loadingMore) {
        _silentPoll();
      }
    });
  }

  @override
  void didUpdateWidget(covariant NotificationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accessToken != widget.accessToken) {
      _load();
    }
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final page = await widget.repository.list(
        accessToken: token,
        cursor: append ? _nextCursor : null,
      );
      if (!mounted) return;
      setState(() {
        if (!append) _items.clear();
        _items.addAll(page.data);
        _nextCursor = page.nextCursor;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  /// Pengecekan notifikasi baru di latar belakang tanpa animasi loading penuh
  Future<void> _silentPoll() async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) return;
    try {
      final page = await widget.repository.list(accessToken: token);
      if (!mounted) return;
      if (page.data.isNotEmpty) {
        // Gabungkan notifikasi baru jika ada id yang belum tercatat
        final existingIds = _items.map((e) => e.id).toSet();
        final newItems = page.data.where((e) => !existingIds.contains(e.id)).toList();
        if (newItems.isNotEmpty) {
          setState(() {
            _items.insertAll(0, newItems);
          });
        }
      }
    } catch (_) {
      // Abaikan error pada silent polling
    }
  }

  Future<void> _markAllRead() async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty || _markingRead || _unreadCount == 0) {
      return;
    }
    setState(() => _markingRead = true);
    try {
      await widget.repository.markAllRead(token);
      if (!mounted) return;
      setState(() {
        for (var index = 0; index < _items.length; index++) {
          final item = _items[index];
          _items[index] = NotificationItem(
            id: item.id,
            userId: item.userId,
            actorId: item.actorId,
            type: item.type,
            payload: item.payload,
            isRead: true,
            createdAt: item.createdAt,
            actorUsername: item.actorUsername,
            actorDisplayName: item.actorDisplayName,
            actorAvatarUrl: item.actorAvatarUrl,
            commentContent: item.commentContent,
            videoTitle: item.videoTitle,
          );
        }
        _markingRead = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _markingRead = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notifikasi gagal ditandai dibaca.')),
        );
      }
    }
  }

  void _openNotificationTarget(NotificationItem item) {
    final videoId =
        item.payload['video_id']?.toString() ??
        item.payload['videoId']?.toString();
    if (videoId != null &&
        videoId.isNotEmpty &&
        widget.feedRepository != null &&
        widget.socialRepository != null) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => VideoDetailPage(
            videoId: videoId,
            repository: widget.feedRepository!,
            socialRepository: widget.socialRepository!,
            userRepository: widget.userRepository,
            accessToken: widget.accessToken,
          ),
        ),
      );
      return;
    }
    if (item.actorId.isNotEmpty && widget.userRepository != null) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (_) => ProfilePage(
            repository: widget.userRepository!,
            socialRepository: widget.socialRepository,
            feedRepository: widget.feedRepository,
            accessToken: widget.accessToken,
            userId: item.actorId,
          ),
        ),
      );
    }
  }

  void _addDemoNotifications() {
    setState(() {
      _items.insertAll(0, [
        NotificationItem(
          id: 'demo-like-${DateTime.now().millisecondsSinceEpoch}',
          userId: 'me',
          actorId: 'moki-fan',
          type: 'like',
          payload: const {'video_title': 'Petualangan Rimba 🌴'},
          isRead: false,
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
          actorUsername: 'mokifans',
          actorDisplayName: 'Moki Penggemar 🍌',
          videoTitle: 'Petualangan Rimba 🌴',
        ),
        NotificationItem(
          id: 'demo-comment-${DateTime.now().millisecondsSinceEpoch}',
          userId: 'me',
          actorId: 'moki-buddy',
          type: 'comment',
          payload: const {'content': 'Videonya seru banget bro! 🐒🔥'},
          isRead: false,
          createdAt: DateTime.now().subtract(const Duration(minutes: 15)),
          actorUsername: 'rimba_explorer',
          actorDisplayName: 'Penjelajah Rimba',
          commentContent: 'Videonya seru banget bro! 🐒🔥',
        ),
        NotificationItem(
          id: 'demo-follow-${DateTime.now().millisecondsSinceEpoch}',
          userId: 'me',
          actorId: 'sultan-moki',
          type: 'follow',
          payload: const {},
          isRead: false,
          createdAt: DateTime.now().subtract(const Duration(hours: 1)),
          actorUsername: 'sultan_moki',
          actorDisplayName: 'Sultan Rimba 👑',
        ),
      ]);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Contoh notifikasi Like, Follow, & Komen berhasil dibuat! 🍌🎉'),
        backgroundColor: Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accessToken == null || widget.accessToken!.isEmpty) {
      return const _NotificationMessage(
        title: 'Login diperlukan',
        message: 'Login untuk melihat notifikasi interaksi sosial.',
        icon: Icons.lock_outline,
      );
    }
    if (_loading) {
      return const _NotificationMessage(
        title: 'Memuat notifikasi...',
        message: 'Mencari kabar terbaru dari rimba Moki...',
        icon: Icons.hourglass_top,
      );
    }
    if (_error != null && _items.isEmpty) {
      return _NotificationMessage(
        title: 'Notifikasi belum tersedia',
        message: 'Periksa koneksi lalu coba lagi.',
        icon: Icons.cloud_off,
        action: FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba lagi'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            title: Row(
              children: [
                const Text('Kabar Moki'),
                if (_unreadCount > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFB800),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$_unreadCount baru',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (_unreadCount > 0)
                TextButton(
                  onPressed: _markingRead ? null : _markAllRead,
                  child: const Text('Tandai dibaca'),
                ),
              const DmBadgeButton(),
            ],
          ),
          if (_items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _NotificationMessage(
                title: 'Belum ada notifikasi',
                message:
                    'Aktivitas sosial (like, follow, komen) akan muncul di sini secara otomatis saat ada interaksi.',
                icon: Icons.notifications_none,
                action: OutlinedButton.icon(
                  onPressed: _addDemoNotifications,
                  icon: const Text('🍌', style: TextStyle(fontSize: 16)),
                  label: const Text('Simulasi Notifikasi Baru'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFFB800),
                    side: const BorderSide(color: Color(0xFFFFB800)),
                  ),
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: _items.length + (_nextCursor == null ? 0 : 1),
              itemBuilder: (context, index) {
                if (index == _items.length) {
                  return Center(
                    child: TextButton(
                      onPressed: _loadingMore
                          ? null
                          : () => _load(append: true),
                      child: Text(
                        _loadingMore ? 'Memuat...' : 'Muat lebih banyak',
                      ),
                    ),
                  );
                }
    return _NotificationTile(
                  item: _items[index],
                  onTap: () => _openNotificationTarget(_items[index]),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, this.onTap});

  final NotificationItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final username = item.actorUsername;
    final displayName = item.actorDisplayName;
    final actorLabel = displayName != null && displayName.isNotEmpty
        ? displayName
        : (username != null ? '@$username' : 'Seseorang');

    final String text;
    final String iconEmoji;
    final Color badgeBorderColor;

    switch (item.type) {
      case 'like':
        iconEmoji = '🍌';
        badgeBorderColor = const Color(0xFFFFB800);
        final videoTitle =
            item.videoTitle != null ? ' "${item.videoTitle}"' : '';
        text = '$actorLabel memberi pisang 🍌 pada videomu$videoTitle.';
        break;
      case 'comment':
        iconEmoji = '💬';
        badgeBorderColor = const Color(0xFF10B981);
        final commentSnippet =
            item.commentContent != null && item.commentContent!.isNotEmpty
                ? ': "${item.commentContent}"'
                : '';
        text = '$actorLabel meninggalkan bisikan 💬$commentSnippet';
        break;
      case 'follow':
        iconEmoji = '🐒';
        badgeBorderColor = const Color(0xFF6366F1);
        text = '$actorLabel mulai mengikuti kamu sebagai Rekan Moki 🐒.';
        break;
      default:
        iconEmoji = '🌴';
        badgeBorderColor = const Color(0xFF10B981);
        text = 'Ada kabar baru dari rimba MokiBox 🌴.';
    }

    return Material(
      color: item.isRead
          ? Colors.transparent
          : const Color(0xFFFFB800).withValues(alpha: 0.08),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Color(0xFF1E2824),
              width: 0.8,
            ),
          ),
        ),
        child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Stack(
          clipBehavior: Clip.none,
          children: [
            MokiAvatar(
              avatarUrl: item.actorAvatarUrl,
              radius: 22,
              fallbackEmoji: '🐵',
              fallbackText: actorLabel,
            ),
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F1513),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: badgeBorderColor,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  iconEmoji,
                  style: const TextStyle(fontSize: 10),
                ),
              ),
            ),
          ],
        ),
        title: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: item.isRead ? FontWeight.w500 : FontWeight.w800,
            color: item.isRead ? Colors.white70 : Colors.white,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            _formatDate(item.createdAt),
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF94A3B8),
            ),
          ),
        ),
        trailing: item.isRead
            ? null
            : Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFB800),
                  shape: BoxShape.circle,
                ),
              ),
      ),
      ),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    return '${date.day}/${date.month}/${date.year}';
  }
}

class _NotificationMessage extends StatelessWidget {
  const _NotificationMessage({
    required this.title,
    required this.message,
    required this.icon,
    this.action,
  });

  final String title;
  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 54, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    ),
  );
}
