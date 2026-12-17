import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/media/avatar_helper.dart';
import '../../auth/providers/auth_controller.dart';
import '../../feed/models/video.dart';
import '../../profile/presentation/profile_page.dart';
import '../data/chat_api_repository.dart';
import '../models/dm_models.dart';
import '../providers/dm_controller.dart';

class DmChatPage extends ConsumerStatefulWidget {
  const DmChatPage({
    required this.peerUserId,
    this.peerHint,
    this.listingId,
    this.listingTitle,
    this.startChat = false,
    super.key,
  });

  final String peerUserId;
  final UserSummary? peerHint;
  final String? listingId;
  final String? listingTitle;

  /// `true` bila halaman dibuka dari tombol "Chat" (profil, listing, pilih
  /// pengguna): minta server membuat/membuka room lewat POST /api/chat/dm.
  /// `false` untuk membuka percakapan yang sudah ada dari daftar chat.
  final bool startChat;

  @override
  ConsumerState<DmChatPage> createState() => _DmChatPageState();
}

class _DmChatPageState extends ConsumerState<DmChatPage> {
  final _textController = TextEditingController();
  late final DmController _dmController;
  bool _sending = false;
  bool _starting = false;
  ChatDmException? _startError;

  @override
  void initState() {
    super.initState();
    _dmController = ref.read(dmControllerProvider.notifier);
    Future.microtask(() async {
      if (!mounted) return;
      if (widget.startChat && widget.peerHint != null) {
        await _startChat();
      }
      if (!mounted) return;
      _dmController.setActiveConversation(widget.peerUserId);
      await _dmController.pollInbox(silent: true);
    });
  }

  Future<void> _startChat() async {
    final peer = widget.peerHint;
    if (peer == null || _starting) return;
    setState(() {
      _starting = true;
      _startError = null;
    });
    try {
      await _dmController.openOrCreateConversation(
        peer: peer,
        listingId: widget.listingId,
        listingTitle: widget.listingTitle,
      );
    } on ChatDmException catch (e) {
      if (mounted) setState(() => _startError = e);
    } catch (_) {
      if (mounted) {
        setState(
          () => _startError = const ChatDmException(
            ChatDmFailure.unknown,
            'Chat gagal dimulai. Coba lagi.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// Alasan 404/400 sengaja tidak dibedakan server; tidak ada gunanya mencoba
  /// mengirim pesan setelahnya.
  bool get _composerLocked => _startError != null && !_startError!.retryable;

  @override
  void dispose() {
    _textController.dispose();
    Future.microtask(() {
      try {
        _dmController.setActiveConversation(null);
      } catch (_) {}
    });
    super.dispose();
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _sending || _composerLocked) return;
    final dm = ref.read(dmControllerProvider);
    if (dm.needsMatrixLogin) {
      final ok = await _dmController.connectMatrix();
      if (!ok || !mounted) return;
    }
    _textController.clear();
    setState(() => _sending = true);
    try {
      await _dmController.sendMessage(
        recipientUserId: widget.peerUserId,
        text: text,
        recipientHint: widget.peerHint,
        listingId: widget.listingId,
        listingTitle: widget.listingTitle,
      );
    } catch (e) {
      if (mounted) {
        // Pesan gagal sebelum sempat dibuat (mis. room belum bisa dibuat):
        // kembalikan teks agar tidak hilang.
        if (_textController.text.isEmpty) _textController.text = text;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal mengirim: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _retryMessage(DmMessage message) async {
    await _dmController.sendMessage(
      recipientUserId: widget.peerUserId,
      text: message.text,
      recipientHint: widget.peerHint,
      listingId: message.listingId,
      listingTitle: message.listingTitle,
      retryClientMessageId: message.clientMessageId,
    );
  }

  void _openProfile() {
    final token = ref.read(authControllerProvider).asData?.value?.accessToken;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProfilePage(
          repository: ref.read(userRepositoryProvider),
          socialRepository: ref.read(socialRepositoryProvider),
          accessToken: token,
          userId: widget.peerUserId,
        ),
      ),
    );
  }

  Future<void> _toggleBlock(bool currentlyBlocked) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          currentlyBlocked ? 'Buka blokir DM?' : 'Blokir DM pengguna ini?',
        ),
        content: Text(
          currentlyBlocked
              ? 'Setelah dibuka, kalian dapat saling mengirim pesan di Matrix lagi.'
              : 'Pengguna ini akan masuk daftar abaikan (ignore) Matrix kamu sehingga pesannya tidak lagi ditampilkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(currentlyBlocked ? 'Buka Blokir' : 'Blokir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _dmController.setBlocked(
        widget.peerUserId,
        blocked: !currentlyBlocked,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              currentlyBlocked ? 'Blokir DM dibuka.' : 'Pengguna diblokir.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memproses blokir: $e')));
      }
    }
  }

  void _showMatrixInfoDialog(DmState dm, DmConversation? conv) {
    final peerHandle = conv?.peerMxid ?? '-';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.hub_rounded, color: Color(0xFFC6F432), size: 20),
            SizedBox(width: 8),
            Text('Info Chat Matrix'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Percakapan ini menggunakan protokol Matrix melalui server Tuwunel.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 14),
              const Text(
                'Akun Matrix Kamu',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
              const SizedBox(height: 4),
              SelectableText(
                'MXID: ${dm.myMxid ?? 'Belum terhubung'}\nDevice: ${dm.myDeviceId ?? '-'}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: Color(0xFFC6F432),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Room ${conv?.displayLabel ?? 'Lawan Bicara'}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
              SelectableText(
                'MXID: $peerHandle\nRoom: ${conv?.roomId ?? 'Belum dibuat'}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dm = ref.watch(dmControllerProvider);
    final conv = dm.conversationFor(widget.peerUserId);
    final messages = dm.messagesFor(widget.peerUserId);
    final displayName =
        conv?.displayLabel ??
        ((widget.peerHint?.displayName?.trim().isNotEmpty ?? false)
            ? widget.peerHint!.displayName!.trim()
            : '@${widget.peerHint?.username ?? 'pengguna'}');
    final username = conv?.peerUsername.isNotEmpty == true
        ? conv!.peerUsername
        : (widget.peerHint?.username ?? '');
    final avatarUrl = conv?.peerAvatarUrl ?? widget.peerHint?.avatarUrl;
    final blocked = conv?.isBlockedByMe ?? false;
    final activeListingTitle = widget.listingTitle ?? conv?.listingTitle;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        titleSpacing: 0,
        title: InkWell(
          onTap: _openProfile,
          child: Row(
            children: [
              MokiAvatar(
                avatarUrl: avatarUrl,
                radius: 18,
                fallbackText: displayName,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Row(
                      children: [
                        if (username.isNotEmpty) ...[
                          Flexible(
                            child: Text(
                              '@$username · ',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white60,
                              ),
                            ),
                          ),
                        ],
                        const Icon(
                          Icons.hub_rounded,
                          size: 11,
                          color: Color(0xFFC6F432),
                        ),
                        const SizedBox(width: 3),
                        const Text(
                          'Matrix',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFFC6F432),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'info':
                  _showMatrixInfoDialog(dm, conv);
                case 'profile':
                  _openProfile();
                case 'sync':
                  await _dmController.pollInbox();
                case 'block':
                  await _toggleBlock(blocked);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'info',
                child: Text('Info Chat Matrix'),
              ),
              const PopupMenuItem(
                value: 'profile',
                child: Text('Lihat Profil'),
              ),
              const PopupMenuItem(
                value: 'sync',
                child: Text('Sinkronkan Pesan'),
              ),
              PopupMenuItem(
                value: 'block',
                child: Text(
                  blocked ? 'Buka Blokir DM' : 'Blokir DM',
                  style: TextStyle(
                    color: blocked ? Colors.white : Colors.redAccent,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (activeListingTitle != null && activeListingTitle.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFF151A12),
              child: Row(
                children: [
                  const Icon(
                    Icons.storefront_rounded,
                    size: 16,
                    color: Color(0xFFC6F432),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Terkait iklan: $activeListingTitle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_starting) const LinearProgressIndicator(minHeight: 2),
          if (_startError != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: const Color(0xFF1A1214),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: Colors.orangeAccent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _startError!.message,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  if (_startError!.retryable)
                    TextButton(
                      onPressed: _starting ? null : _startChat,
                      child: const Text('Coba lagi'),
                    ),
                ],
              ),
            ),
          if (dm.needsMatrixLogin && !dm.isInitializing)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: const Color(0xFF151A12),
              child: Row(
                children: [
                  const Icon(
                    Icons.hub_rounded,
                    size: 18,
                    color: Color(0xFFC6F432),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Hubungkan akun Matrix via Zitadel untuk mulai chat.',
                      style: TextStyle(fontSize: 12.5, color: Colors.white70),
                    ),
                  ),
                  FilledButton(
                    onPressed: () => _dmController.connectMatrix(),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('Hubungkan'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFC6F432,
                              ).withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.hub_outlined,
                              color: Color(0xFFC6F432),
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Obrolan Matrix',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Pesan langsung dikirim melalui server Matrix Tuwunel (chat.mokibox.my.id).',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[messages.length - 1 - index];
                      return _MessageBubble(
                        message: message,
                        onRetry: message.status == DmMessageStatus.failed
                            ? () => _retryMessage(message)
                            : null,
                      );
                    },
                  ),
          ),
          if (blocked)
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: const Color(0xFF1A1214),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Kamu memblokir DM dari pengguna ini.',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _toggleBlock(true),
                      child: const Text('Buka Blokir'),
                    ),
                  ],
                ),
              ),
            )
          else
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                decoration: const BoxDecoration(
                  color: Colors.black,
                  border: Border(
                    top: BorderSide(color: Color(0xFF1F1F1F), width: 0.6),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        enabled: !_composerLocked,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        decoration: InputDecoration(
                          hintText: 'Tulis pesan Matrix...',
                          filled: true,
                          fillColor: const Color(0xFF1A1A1A),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: const BorderSide(
                              color: Color(0xFFC6F432),
                              width: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: (_sending || _composerLocked) ? null : _send,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFC6F432),
                        foregroundColor: Colors.black,
                        minimumSize: const Size(44, 44),
                      ),
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, this.onRetry});

  final DmMessage message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final outgoing = message.isOutgoing;
    final isFailed = message.status == DmMessageStatus.failed;
    final bgColor = message.isUndecryptable
        ? const Color(0xFF282018)
        : outgoing
        ? const Color(0xFFC6F432)
        : const Color(0xFF1A1A1A);
    final fgColor = message.isUndecryptable
        ? Colors.orangeAccent
        : outgoing
        ? Colors.black
        : Colors.white;

    return Align(
      alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(outgoing ? 18 : 4),
              bottomRight: Radius.circular(outgoing ? 4 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: outgoing
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (message.listingTitle != null &&
                  message.listingTitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '🏷️ ${message.listingTitle}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: outgoing ? Colors.black87 : const Color(0xFFC6F432),
                    ),
                  ),
                ),
              Text(
                message.text,
                style: TextStyle(
                  color: fgColor,
                  fontSize: 14.5,
                  height: 1.35,
                  fontStyle: message.isUndecryptable
                      ? FontStyle.italic
                      : FontStyle.normal,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatTime(message.sentAt),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: outgoing ? Colors.black54 : Colors.white54,
                    ),
                  ),
                  if (outgoing) ...[
                    const SizedBox(width: 4),
                    Icon(
                      switch (message.status) {
                        DmMessageStatus.sending => Icons.schedule_rounded,
                        DmMessageStatus.sent => Icons.done_all_rounded,
                        DmMessageStatus.failed => Icons.error_outline_rounded,
                        DmMessageStatus.received => Icons.done_rounded,
                      },
                      size: 13,
                      color: isFailed ? Colors.red[800] : Colors.black54,
                    ),
                  ],
                ],
              ),
              if (isFailed) ...[
                const SizedBox(height: 4),
                InkWell(
                  onTap: onRetry,
                  child: Text(
                    '${message.errorMessage ?? 'Gagal kirim.'} Ketuk untuk ulangi.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.red[900],
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}
