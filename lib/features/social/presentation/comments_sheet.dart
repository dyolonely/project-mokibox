import 'package:flutter/material.dart';

import '../data/social_repository.dart';
import '../models/social_models.dart';

class CommentsSheet extends StatefulWidget {
  const CommentsSheet({
    required this.repository,
    required this.videoId,
    required this.accessToken,
    super.key,
  });

  final SocialRepository repository;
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
        _input.clear();
        _replyTo = null;
        _submitting = false;
      });
      if (context.mounted) Navigator.of(context).pop(true);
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

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Komentar',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(child: _buildList()),
          if (_replyTo != null)
            ListTile(
              dense: true,
              title: const Text('Membalas komentar'),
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
                      hintText: 'Tulis komentar...',
                      counterText: '',
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _submitting ? null : _submit,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _buildList() {
    if (_loading && _comments.isEmpty) {
      return const Center(child: CircularProgressIndicator());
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
      return const Center(child: Text('Belum ada komentar.'));
    }
    return ListView.builder(
      itemCount: _comments.length + (_nextCursor == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == _comments.length) {
          return TextButton(
            onPressed: () => _loadComments(append: true),
            child: const Text('Muat komentar lagi'),
          );
        }
        final comment = _comments[index];
        final isReply = comment.parentId != null;
        return ListTile(
          contentPadding: EdgeInsets.only(left: isReply ? 44 : 16, right: 8),
          title: Text(
            '@${comment.user?.username ?? 'user'}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(comment.content),
          trailing: PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'reply') setState(() => _replyTo = comment.id);
              if (value == 'delete') _delete(comment);
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'reply', child: Text('Balas')),
              PopupMenuItem(
                value: 'delete',
                child: Text('Hapus komentar sendiri'),
              ),
            ],
          ),
        );
      },
    );
  }
}
