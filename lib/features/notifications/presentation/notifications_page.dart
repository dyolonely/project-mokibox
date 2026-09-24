import 'package:flutter/material.dart';

import '../data/notification_repository.dart';
import '../models/notification.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    required this.repository,
    required this.accessToken,
    super.key,
  });

  final NotificationRepository repository;
  final String? accessToken;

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

  int get _unreadCount => _items.where((item) => !item.isRead).length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) return;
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

  @override
  Widget build(BuildContext context) {
    if (widget.accessToken == null || widget.accessToken!.isEmpty) {
      return const _NotificationMessage(
        title: 'Login diperlukan',
        message: 'Login untuk melihat notifikasi.',
        icon: Icons.lock_outline,
      );
    }
    if (_loading) {
      return const _NotificationMessage(
        title: 'Memuat notifikasi...',
        message: '',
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
                const Text('Notifikasi'),
                if (_unreadCount > 0) ...[
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 10,
                    child: Text(
                      '$_unreadCount',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: _markingRead ? null : _markAllRead,
                child: const Text('Tandai dibaca'),
              ),
            ],
          ),
          if (_items.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: _NotificationMessage(
                title: 'Belum ada notifikasi',
                message: 'Aktivitas sosial kamu akan muncul di sini.',
                icon: Icons.notifications_none,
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
                return _NotificationTile(item: _items[index]);
              },
            ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item});

  final NotificationItem item;

  @override
  Widget build(BuildContext context) {
    final username = item.payload['username']?.toString();
    final text = switch (item.type) {
      'like' =>
        username == null
            ? 'Seseorang memberi pisang 🍌 pada videomu.'
            : '@$username memberi pisang 🍌 pada videomu.',
      'comment' =>
        username == null
            ? 'Seseorang meninggalkan bisikan 💬 di videomu.'
            : '@$username meninggalkan bisikan 💬 di videomu.',
      'follow' =>
        username == null
            ? 'Seseorang menjadi Rekan Moki 🐒 baru.'
            : '@$username menjadi Rekan Moki 🐒 baru.',
      _ => 'Ada kabar baru dari rimba MokiBox 🌴.',
    };
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFF17201D),
        child: Text(
          item.type == 'like'
              ? '🍌'
              : item.type == 'follow'
              ? '🐒'
              : '💬',
          style: const TextStyle(fontSize: 18),
        ),
      ),
      title: Text(
        text,
        style: TextStyle(
          fontWeight: item.isRead ? FontWeight.normal : FontWeight.w800,
        ),
      ),
      subtitle: Text(_formatDate(item.createdAt)),
      tileColor: item.isRead
          ? null
          : const Color(0xFFFFB800).withValues(alpha: .12),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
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
