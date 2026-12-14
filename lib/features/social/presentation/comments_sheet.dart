import 'package:flutter/material.dart';

import '../../../core/media/avatar_helper.dart';
import '../../profile/data/user_repository.dart';
import '../../profile/presentation/profile_page.dart';
import '../data/social_repository.dart';
import '../models/social_models.dart';

class CommentsSheet extends StatefulWidget {
  const CommentsSheet({
    required this.repository,
    required this.videoId,
    required this.accessToken,
    this.userRepository,
    super.key,
  });

  final SocialRepository repository;
  final UserRepository? userRepository;
  final String videoId;
  final String accessToken;

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final _input = TextEditingController();
  final _focusNode = FocusNode();
  final _comments = <Comment>[];
  String? _nextCursor;
  Comment? _replyTarget;
  bool _loading = true;
  bool _submitting = false;
  int _newCommentsCount = 0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  /// Mengelompokkan komentar dan balasannya seperti sistem TikTok:
  /// Balasan selalu diletakkan di BAWAH komentar induknya secara berurutan.
  List<Comment> _organizeComments(List<Comment> rawComments) {
    if (rawComments.isEmpty) return [];

    final topLevel = <Comment>[];
    final repliesByParent = <String, List<Comment>>{};

    for (final comment in rawComments) {
      if (comment.parentId == null) {
        topLevel.add(comment);
      } else {
        repliesByParent.putIfAbsent(comment.parentId!, () => []).add(comment);
      }
    }

    final organized = <Comment>[];
    for (final parent in topLevel) {
      organized.add(parent);
      final replies = repliesByParent[parent.id];
      if (replies != null) {
        // Balasan diurutkan kronologis (terlama ke terbaru mengalir ke bawah)
        replies.sort((a, b) {
          if (a.createdAt == null || b.createdAt == null) return 0;
          return a.createdAt!.compareTo(b.createdAt!);
        });
        organized.addAll(replies);
      }
    }

    // Jika ada balasan yang parent-nya belum termuat di batch ini, letakkan di akhir
    final addedIds = organized.map((c) => c.id).toSet();
    for (final comment in rawComments) {
      if (!addedIds.contains(comment.id)) {
        organized.add(comment);
      }
    }

    return organized;
  }

  Future<void> _loadComments({bool append = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.repository.listComments(
        videoId: widget.videoId,
        accessToken: widget.accessToken,
        cursor: append ? _nextCursor : null,
      );
      if (!mounted) return;
      setState(() {
        final combined = append ? [..._comments, ...page.data] : page.data;
        _comments
          ..clear()
          ..addAll(_organizeComments(combined));
        _nextCursor = page.nextCursor;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    final content = _input.text.trim();
    if (content.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      final replyTarget = _replyTarget;
      final comment = replyTarget == null
          ? await widget.repository.createComment(
              videoId: widget.videoId,
              content: content,
              accessToken: widget.accessToken,
            )
          : await widget.repository.reply(
              commentId: replyTarget.id,
              content: content,
              accessToken: widget.accessToken,
            );
      if (!mounted) return;
      setState(() {
        if (replyTarget == null) {
          // Komentar utama baru: letakkan di paling atas list
          _comments.insert(0, comment);
        } else {
          // Balasan (Reply): letakkan di BAWAH komentar yang dibalas (seperti TikTok)
          // Cari ID root (jika membalas balasan lain, root-nya adalah parentId)
          final rootParentId = replyTarget.parentId ?? replyTarget.id;

          // Cari posisi parent comment di list
          final parentIndex = _comments.indexWhere((c) => c.id == rootParentId);

          if (parentIndex != -1) {
            // Cari posisi balasan terakhir dari thread parent ini
            int insertIndex = parentIndex + 1;
            while (insertIndex < _comments.length &&
                _comments[insertIndex].parentId == rootParentId) {
              insertIndex++;
            }
            _comments.insert(insertIndex, comment);
          } else {
            // Fallback: sisipkan tepat setelah target balasan
            final targetIndex =
                _comments.indexWhere((c) => c.id == replyTarget.id);
            if (targetIndex != -1) {
              _comments.insert(targetIndex + 1, comment);
            } else {
              _comments.add(comment);
            }
          }
        }
        _newCommentsCount++;
        _input.clear();
        _replyTarget = null;
        _submitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Komentar gagal dikirim.')));
    }
  }

  void _startReply(Comment comment) {
    setState(() {
      _replyTarget = comment;
    });
    _focusNode.requestFocus();
  }

  Future<void> _delete(Comment comment) async {
    try {
      await widget.repository.deleteComment(
        commentId: comment.id,
        accessToken: widget.accessToken,
      );
      if (!mounted) return;
      setState(() => _comments.removeWhere((item) => item.id == comment.id));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Komentar hanya dapat dihapus oleh pemiliknya.'),
        ),
      );
    }
  }

  void _openProfile(String? userId) {
    if (userId == null || userId.isEmpty || widget.userRepository == null) {
      return;
    }
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => ProfilePage(
          repository: widget.userRepository!,
          socialRepository: widget.repository,
          accessToken: widget.accessToken,
          userId: userId,
        ),
      ),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}j';
    if (diff.inDays < 7) return '${diff.inDays}h';
    return '${date.day}/${date.month}';
  }

  @override
  void dispose() {
    _input.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: true,
    onPopInvokedWithResult: (didPop, _) {
      // Result handled if needed
    },
    child: Padding(
      // Lift the sheet above the keyboard so the input stays visible.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .78,
        child: Column(
          children: [
            // Handle bar dekoratif
            Container(
              margin: const EdgeInsets.only(top: 8),
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Text('💬', style: TextStyle(fontSize: 18)),
                      const SizedBox(width: 8),
                      Text(
                        'Bisikan Moki (${_comments.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () =>
                        Navigator.of(context).pop(_newCommentsCount),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFF1E2824)),
            Expanded(child: _buildList()),
            if (_replyTarget != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                color: const Color(0xFF17201D),
                child: Row(
                  children: [
                    const Icon(
                      Icons.reply_rounded,
                      size: 16,
                      color: Color(0xFFFFB800),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Membalas @${_replyTarget!.user?.username ?? 'moki'}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFFFB800),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _replyTarget = null),
                      child: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      focusNode: _focusNode,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: _replyTarget != null
                            ? 'Balas @${_replyTarget!.user?.username ?? 'moki'}... 🍌'
                            : 'Tulis bisikan di rimba... 🍌',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Text('🍌', style: TextStyle(fontSize: 18)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    ),
  );

  Widget _buildList() {
    if (_loading && _comments.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _comments.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Gagal memuat bisikan Moki 🐒'),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _loadComments,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }
    if (_comments.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('🐵', style: TextStyle(fontSize: 36)),
            SizedBox(height: 8),
            Text('Belum ada bisikan Moki di video ini. 🍌'),
          ],
        ),
      );
    }
    return ListView.builder(
      itemCount: _comments.length + (_nextCursor == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == _comments.length) {
          return Center(
            child: TextButton(
              onPressed: () => _loadComments(append: true),
              child: const Text('Muat bisikan lagi 🐒'),
            ),
          );
        }
        final comment = _comments[index];
        final isReply = comment.parentId != null;
        return Padding(
          padding: EdgeInsets.only(
            left: isReply ? 50 : 16,
            right: 16,
            top: 6,
            bottom: 6,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => _openProfile(comment.user?.id ?? comment.userId),
                child: MokiAvatar(
                  radius: isReply ? 14 : 18,
                  avatarUrl: comment.user?.avatarUrl,
                  fallbackEmoji: '🐵',
                  fallbackText: comment.user?.username,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () =>
                              _openProfile(comment.user?.id ?? comment.userId),
                          child: Text(
                            '@${comment.user?.username ?? 'moki'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (isReply) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_right_rounded,
                            size: 16,
                            color: Color(0xFF94A3B8),
                          ),
                          const Text(
                            'balasan',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      comment.content,
                      style: const TextStyle(fontSize: 14, color: Colors.white),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(
                          _formatDate(comment.createdAt),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(width: 16),
                        GestureDetector(
                          onTap: () => _startReply(comment),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.reply_rounded,
                                size: 14,
                                color: Color(0xFFFFB800),
                              ),
                              SizedBox(width: 3),
                              Text(
                                'Balas',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFFB800),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          iconSize: 16,
                          icon: const Icon(
                            Icons.more_horiz,
                            color: Color(0xFF94A3B8),
                          ),
                          onSelected: (value) {
                            if (value == 'reply') _startReply(comment);
                            if (value == 'delete') _delete(comment);
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'reply',
                              child: Text('Balas 💬'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Hapus komentar sendiri'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
