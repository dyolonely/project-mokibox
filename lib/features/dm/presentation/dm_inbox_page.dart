import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/media/avatar_helper.dart';
import '../../auth/providers/auth_controller.dart';
import '../../feed/data/feed_repository.dart';
import '../../feed/models/video.dart';
import '../models/dm_models.dart';
import '../providers/dm_controller.dart';
import 'dm_chat_page.dart';

class DmInboxPage extends ConsumerStatefulWidget {
  const DmInboxPage({super.key});

  @override
  ConsumerState<DmInboxPage> createState() => _DmInboxPageState();
}

class _DmInboxPageState extends ConsumerState<DmInboxPage> {
  final _filterController = TextEditingController();
  String _filterQuery = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(dmControllerProvider.notifier).ensureReady(forcePoll: true);
      }
    });
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  void _openChat(DmConversation conv) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DmChatPage(
          peerUserId: conv.peerUserId,
          peerHint: UserSummary(
            id: conv.peerUserId,
            username: conv.peerUsername,
            displayName: conv.peerDisplayName,
            avatarUrl: conv.peerAvatarUrl,
            isPrivate: false,
          ),
        ),
      ),
    );
  }

  Future<void> _acceptInvite(DmInvite invite) async {
    try {
      await ref.read(dmControllerProvider.notifier).acceptInvite(invite.roomId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_inviteError(e, 'Gagal menerima undangan'))),
        );
      }
    }
  }

  Future<void> _declineInvite(DmInvite invite) async {
    try {
      await ref.read(dmControllerProvider.notifier).declineInvite(invite.roomId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_inviteError(e, 'Gagal menolak undangan'))),
        );
      }
    }
  }

  String _inviteError(Object e, String prefix) =>
      e is StateError ? e.message : '$prefix. Periksa koneksi lalu coba lagi.';

  Future<void> _openNewChatSheet() async {
    final token = ref.read(authControllerProvider).asData?.value?.accessToken;
    if (token == null || token.isEmpty) return;

    final selected = await showModalBottomSheet<UserSummary>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _NewChatUserPickerSheet(accessToken: token),
    );
    if (!mounted || selected == null) return;

    final myId = ref.read(dmControllerProvider).myUserId;
    if (myId != null && selected.id == myId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak bisa memulai chat dengan diri sendiri.')),
      );
      return;
    }

    // DmChatPage memanggil POST /api/chat/dm sendiri (startChat) dan
    // menampilkan error-nya; jangan dipanggil dua kali di sini.
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DmChatPage(
          peerUserId: selected.id,
          peerHint: selected,
          startChat: true,
        ),
      ),
    );
  }

  void _showMatrixSessionSheet(DmState dm) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.hub_rounded,
                    color: Color(0xFFC6F432),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Sesi Chat Matrix',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Pesan langsung dikirim dan disinkronkan melalui server Matrix Tuwunel dengan login Zitadel SSO.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 14),
              _KeyInfoRow(label: 'Matrix User ID', value: dm.myMxid ?? 'Belum terhubung'),
              const SizedBox(height: 8),
              _KeyInfoRow(
                label: 'Homeserver',
                value: dm.homeserverUrl ?? 'https://chat.mokibox.my.id',
              ),
              const SizedBox(height: 8),
              _KeyInfoRow(label: 'Device ID', value: dm.myDeviceId ?? '-'),
              const SizedBox(height: 16),
              if (dm.needsMatrixLogin || !dm.isReady)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await ref
                          .read(dmControllerProvider.notifier)
                          .connectMatrix();
                    },
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Hubungkan via Zitadel'),
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await ref
                          .read(dmControllerProvider.notifier)
                          .disconnectMatrix();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Sesi Matrix diputuskan.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Putuskan Koneksi Matrix'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dm = ref.watch(dmControllerProvider);
    final query = _filterQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? dm.conversations
        : dm.conversations.where((c) {
            final name = c.peerDisplayName?.toLowerCase() ?? '';
            final username = c.peerUsername.toLowerCase();
            final last = c.lastMessageText.toLowerCase();
            return name.contains(query) ||
                username.contains(query) ||
                last.contains(query);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pesan Langsung',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
            ),
            Row(
              children: [
                Icon(
                  dm.isReady ? Icons.hub_rounded : Icons.sync_problem_rounded,
                  size: 11,
                  color: dm.isReady ? const Color(0xFFC6F432) : Colors.orangeAccent,
                ),
                const SizedBox(width: 4),
                Text(
                  dm.myMxid ?? 'Matrix · chat.mokibox.my.id',
                  style: const TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Info sesi Matrix',
            onPressed: () => _showMatrixSessionSheet(dm),
            icon: const Icon(Icons.hub_outlined),
          ),
          IconButton(
            tooltip: 'Perbarui pesan',
            onPressed: dm.isPolling
                ? null
                : () => ref.read(dmControllerProvider.notifier).pollInbox(),
            icon: dm.isPolling
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: dm.isAuthenticated
          ? FloatingActionButton.extended(
              backgroundColor: const Color(0xFFC6F432),
              foregroundColor: Colors.black,
              onPressed: _openNewChatSheet,
              icon: const Icon(Icons.edit_square),
              label: const Text(
                'Chat Baru',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            )
          : null,
      body: !dm.isAuthenticated
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Masuk terlebih dahulu untuk menggunakan Pesan Langsung terenkripsi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: () =>
                  ref.read(dmControllerProvider.notifier).pollInbox(),
              child: Column(
                children: [
                  if (dm.isInitializing && !dm.isReady)
                    const LinearProgressIndicator(
                      minHeight: 2,
                      color: Color(0xFFC6F432),
                    ),
                  if (dm.needsMatrixLogin && !dm.isInitializing)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF151A12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFC6F432).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.hub_rounded,
                                color: Color(0xFFC6F432),
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Hubungkan Chat Matrix',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Masuk sekali lewat Zitadel SSO untuk mengirim & menerima pesan Matrix di chat.mokibox.my.id.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: () => ref
                                .read(dmControllerProvider.notifier)
                                .connectMatrix(),
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: const Text('Hubungkan via Zitadel'),
                          ),
                        ],
                      ),
                    ),
                  if (dm.errorMessage != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B1618),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.redAccent,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              dm.errorMessage ??
                                  'Layanan chat Matrix sedang tidak tersedia.',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          TextButton(
                            onPressed: () => ref
                                .read(dmControllerProvider.notifier)
                                .ensureReady(forcePoll: true),
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  if (dm.invites.isNotEmpty)
                    _InviteSection(
                      invites: dm.invites,
                      onAccept: _acceptInvite,
                      onDecline: _declineInvite,
                    ),
                  if (dm.conversations.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                      child: TextField(
                        controller: _filterController,
                        onChanged: (v) => setState(() => _filterQuery = v),
                        decoration: InputDecoration(
                          hintText: 'Cari percakapan...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _filterQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _filterController.clear();
                                    setState(() => _filterQuery = '');
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: filtered.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 90),
                              Icon(
                                Icons.forum_outlined,
                                size: 64,
                                color: Colors.white.withValues(alpha: 0.25),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                dm.conversations.isEmpty
                                    ? 'Belum ada pesan'
                                    : 'Percakapan tidak ditemukan',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 36),
                                child: Text(
                                  'Kirim pesan langsung lewat server Matrix ke pengguna MokiBox atau penjual di Pasar.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white60,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),
                              if (dm.conversations.isEmpty)
                                Center(
                                  child: FilledButton.icon(
                                    onPressed: _openNewChatSheet,
                                    icon: const Icon(Icons.chat_bubble_outline),
                                    label: const Text('Mulai Chat Baru'),
                                  ),
                                ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 88),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              indent: 76,
                              color: Color(0xFF1E1E1E),
                            ),
                            itemBuilder: (context, index) {
                              final conv = filtered[index];
                              return _ConversationTile(
                                conversation: conv,
                                onTap: () => _openChat(conv),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Permintaan chat masuk: peer hanya berstatus `invite` sampai menerima.
class _InviteSection extends StatelessWidget {
  const _InviteSection({
    required this.invites,
    required this.onAccept,
    required this.onDecline,
  });

  final List<DmInvite> invites;
  final Future<void> Function(DmInvite) onAccept;
  final Future<void> Function(DmInvite) onDecline;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: const Color(0xFF151A12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFC6F432).withValues(alpha: 0.35),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 260),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 6),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
              child: Text(
                'Permintaan chat (${invites.length})',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: Color(0xFFC6F432),
                ),
              ),
            ),
            for (final invite in invites)
              ListTile(
                dense: true,
                leading: MokiAvatar(
                  avatarUrl: invite.peerAvatarUrl,
                  radius: 20,
                  fallbackText: invite.displayLabel,
                ),
                title: Text(
                  invite.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Ingin mengirim pesan kepadamu',
                  style: TextStyle(fontSize: 12, color: Colors.white60),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Tolak',
                      onPressed: () => onDecline(invite),
                      icon: const Icon(Icons.close, color: Colors.redAccent),
                    ),
                    IconButton.filled(
                      tooltip: 'Terima',
                      onPressed: () => onAccept(invite),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFC6F432),
                        foregroundColor: Colors.black,
                      ),
                      icon: const Icon(Icons.check),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation, required this.onTap});

  final DmConversation conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasUnread = conversation.unreadCount > 0;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: MokiAvatar(
        avatarUrl: conversation.peerAvatarUrl,
        radius: 25,
        fallbackText: conversation.displayLabel,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              conversation.displayLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w600,
                fontSize: 15,
              ),
            ),
          ),
          if (conversation.isBlockedByMe)
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'Diblokir',
                style: TextStyle(fontSize: 10, color: Colors.redAccent),
              ),
            ),
          const SizedBox(width: 8),
          Text(
            _formatTimestamp(conversation.lastMessageAt),
            style: TextStyle(
              fontSize: 11.5,
              color: hasUnread ? const Color(0xFFC6F432) : Colors.white54,
              fontWeight: hasUnread ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                conversation.lastMessageText.isEmpty
                    ? (conversation.peerUsername.isNotEmpty
                          ? '@${conversation.peerUsername}'
                          : 'Mulai obrolan Matrix')
                    : conversation.lastMessageText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: hasUnread ? Colors.white : Colors.white60,
                  fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (hasUnread)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFC6F432),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  conversation.unreadCount > 99
                      ? '99+'
                      : '${conversation.unreadCount}',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime dt) {
    if (dt.millisecondsSinceEpoch == 0) return '';
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Baru';
    if (diff.inDays == 0 && dt.day == now.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays == 0 ? 1 : diff.inDays}h';
    }
    return '${dt.day}/${dt.month}';
  }
}

class _NewChatUserPickerSheet extends ConsumerStatefulWidget {
  const _NewChatUserPickerSheet({required this.accessToken});

  final String accessToken;

  @override
  ConsumerState<_NewChatUserPickerSheet> createState() =>
      _NewChatUserPickerSheetState();
}

class _NewChatUserPickerSheetState
    extends ConsumerState<_NewChatUserPickerSheet> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<UserSummary> _following = [];
  List<UserSummary> _searchResults = [];
  bool _loadingConnections = true;
  bool _searching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFollowing();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFollowing() async {
    try {
      final userRepo = ref.read(userRepositoryProvider);
      var myId = ref.read(dmControllerProvider).myUserId;
      if (myId == null || myId.isEmpty) {
        final me = await userRepo.getMe(widget.accessToken);
        myId = me.id;
      }
      final page = await userRepo.listConnections(
        userId: myId,
        accessToken: widget.accessToken,
        followers: false,
      );
      if (!mounted) return;
      setState(() {
        _following = page.data.map((e) => e.user).toList();
        _loadingConnections = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingConnections = false;
        _error = '$e';
      });
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _searchResults = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final result = await ref
            .read(feedRepositoryProvider)
            .search(
              accessToken: widget.accessToken,
              query: normalizeSearchQuery(q),
            );
        if (!mounted) return;
        setState(() {
          _searchResults = result.users;
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _searching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchCtrl.text.trim();
    final items = query.isNotEmpty ? _searchResults : _following;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (context, scrollController) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Mulai Pesan Baru',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Pilih pengguna dari daftar mengikuti atau cari username untuk memulai chat Matrix.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onQueryChanged,
              decoration: const InputDecoration(
                hintText: 'Cari username pengguna...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: (query.isEmpty ? _loadingConnections : _searching)
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        query.isNotEmpty
                            ? 'Pengguna "@$query" tidak ditemukan.'
                            : (_error != null
                                  ? 'Gagal memuat daftar mengikuti.'
                                  : 'Kamu belum mengikuti siapa pun. Cari username di atas.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white60),
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: scrollController,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final user = items[index];
                      return ListTile(
                        leading: MokiAvatar(
                          avatarUrl: user.avatarUrl,
                          radius: 20,
                          fallbackText: user.displayName ?? user.username,
                        ),
                        title: Text(
                          (user.displayName?.trim().isNotEmpty ?? false)
                              ? user.displayName!.trim()
                              : '@${user.username}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text('@${user.username}'),
                        trailing: const Icon(
                          Icons.send_rounded,
                          size: 18,
                          color: Color(0xFFC6F432),
                        ),
                        onTap: () => Navigator.pop(context, user),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _KeyInfoRow extends StatelessWidget {
  const _KeyInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          color: Colors.white54,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 2),
      SelectableText(
        value,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          color: Color(0xFFC6F432),
        ),
      ),
    ],
  );
}
