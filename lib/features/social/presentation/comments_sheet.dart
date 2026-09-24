import 'package:flutter/material.dart';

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
  final _comments = <Comment>[];
  String? _nextCursor;
  String? _replyTo;
  bool _loading = true;
  bool _submitting = false;
  int _newCommentsCount = 0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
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
        if (!append) _comments.clear();
        _comments.addAll(page.data);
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
      final comment = _replyTo == null
          ? await widget.repository.createComment(
              videoId: widget.videoId,
              content: content,
              accessToken: widget.accessToken,
            )
          : await widget.repository.reply(
              commentId: _replyTo!,
              content: content,
              accessToken: widget.accessToken,
            );
      if (!mounted) return;
      setState(() {
        _comments.insert(0, comment);
        _newCommentsCount++;
        _input.clear();
        _replyTo = null;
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

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: true,
    onPopInvokedWithResult: (didPop, _) {
      // Result handled if needed
    },
    child: SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Text('💬', style: TextStyle(fontSize: 18)),
                      SizedBox(width: 8),
                      Text(
                        'Bisikan Moki',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(_newCommentsCount),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildList()),
            if (_replyTo != null)
              ListTile(
                dense: true,
                title: const Text('Membalas bisikan Moki 🐒'),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _replyTo = null),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        hintText: 'Tulis bisikan di rimba... 🍌',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _submitting ? null : _submit,
                    icon: const Text('🍌', style: TextStyle(fontSize: 18)),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFFFB800),
                      foregroundColor: const Color(0xFF0F1513),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildList() {
    if (_loading && _comments.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFFFB800)));
    }
    if (_error != null && _comments.isEmpty) {
      return Center(
        child: FilledButton.icon(
          onPressed: _loadComments,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba lagi'),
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
          return TextButton(
            onPressed: () => _loadComments(append: true),
            child: const Text('Muat bisikan lagi 🐒'),
          );
        }
        final comment = _comments[index];
        final isReply = comment.parentId != null;
        return ListTile(
          contentPadding: EdgeInsets.only(left: isReply ? 44 : 16, right: 8),
          leading: GestureDetector(
            onTap: () => _openProfile(comment.user?.id ?? comment.userId),
            child: CircleAvatar(
              backgroundColor: const Color(0xFF17201D),
              backgroundImage: comment.user?.avatarUrl != null
                  ? NetworkImage(comment.user!.avatarUrl!)
                  : null,
              child: comment.user?.avatarUrl == null
                  ? const Text('🐵', style: TextStyle(fontSize: 16))
                  : null,
            ),
          ),
          title: GestureDetector(
            onTap: () => _openProfile(comment.user?.id ?? comment.userId),
            child: Text(
              '@${comment.user?.username ?? 'moki'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          subtitle: Text(comment.content),
          trailing: PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'reply') setState(() => _replyTo = comment.id);
              if (value == 'delete') _delete(comment);
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'reply', child: Text('Balas 🐒')),
              PopupMenuItem(
                value: 'delete',
                child: Text('Hapus bisikan sendiri'),
              ),
            ],
          ),
        );
      },
    );
  }
}
