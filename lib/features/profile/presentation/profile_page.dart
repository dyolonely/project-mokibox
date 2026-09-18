import 'package:flutter/material.dart';

import '../../feed/models/video.dart';
import '../../social/models/social_models.dart';
import '../data/user_repository.dart';
import '../models/user_profile.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    required this.repository,
    required this.accessToken,
    required this.onDeleteAccount,
    super.key,
  });

  final UserRepository repository;
  final String? accessToken;
  final Future<void> Function() onDeleteAccount;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  UserProfile? _profile;
  List<Video> _videos = [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await widget.repository.getMe(token);
      final videos = await widget.repository.getVideos(
        userId: profile.id,
        accessToken: token,
      );
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _videos = videos.data;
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

  Future<void> _editProfile() async {
    final profile = _profile;
    final token = widget.accessToken;
    if (profile == null || token == null || token.isEmpty) return;
    final result = await showDialog<UserProfile>(
      context: context,
      builder: (context) => _EditProfileDialog(
        profile: profile,
        repository: widget.repository,
        accessToken: token,
      ),
    );
    if (result != null && mounted) setState(() => _profile = result);
  }

  Future<void> _showConnections(bool followers) async {
    final profile = _profile;
    final token = widget.accessToken;
    if (profile == null || token == null || token.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => _ConnectionsSheet(
        repository: widget.repository,
        profileId: profile.id,
        accessToken: token,
        followers: followers,
      ),
    );
  }

  Future<void> _deleteVideo(Video video) async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus video?'),
        content: const Text(
          'Video akan dihapus dari profil dan tidak dapat dipulihkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.deleteVideo(
        videoId: video.id,
        accessToken: token,
      );
      if (mounted) {
        setState(() => _videos.removeWhere((item) => item.id == video.id));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Video gagal dihapus.')));
      }
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus akun lokal?'),
        content: const Text(
          'Data akun MokiBox lokal akan dihapus. Akun Zitadel tidak ikut dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus akun'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.onDeleteAccount();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Akun gagal dihapus.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.accessToken == null || widget.accessToken!.isEmpty) {
      return const _ProfileMessage(
        icon: Icons.lock_outline,
        title: 'Login diperlukan',
        message: 'Login untuk melihat profil dan video kamu.',
      );
    }
    if (_loading) {
      return const _ProfileMessage(
        icon: Icons.hourglass_top,
        title: 'Memuat profil...',
        message: '',
      );
    }
    if (_error != null) {
      return _ProfileMessage(
        icon: Icons.cloud_off,
        title: 'Profil belum dapat dimuat',
        message: 'Periksa koneksi lalu coba lagi.',
        action: FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba lagi'),
        ),
      );
    }
    final profile = _profile!;
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _ProfileHeader(
              profile: profile,
              onEdit: _editProfile,
              onFollowers: () => _showConnections(true),
              onFollowing: () => _showConnections(false),
              onDeleteAccount: _confirmDeleteAccount,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            sliver: _videos.isEmpty
                ? const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(48),
                      child: Center(child: Text('Belum ada video.')),
                    ),
                  )
                : SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 4,
                          mainAxisSpacing: 4,
                          childAspectRatio: .72,
                        ),
                    itemCount: _videos.length,
                    itemBuilder: (context, index) => _VideoTile(
                      video: _videos[index],
                      onDelete: () => _deleteVideo(_videos[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.onEdit,
    required this.onFollowers,
    required this.onFollowing,
    required this.onDeleteAccount,
  });

  final UserProfile profile;
  final VoidCallback onEdit;
  final VoidCallback onFollowers;
  final VoidCallback onFollowing;
  final Future<void> Function() onDeleteAccount;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
    child: Column(
      children: [
        CircleAvatar(
          radius: 44,
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          backgroundImage: profile.avatarUrl == null
              ? null
              : NetworkImage(profile.avatarUrl!),
          child: profile.avatarUrl == null
              ? const Icon(Icons.person, size: 42)
              : null,
        ),
        const SizedBox(height: 12),
        Text(
          profile.displayName ?? profile.username,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        Text(
          '@${profile.username}',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        if (profile.bio?.isNotEmpty == true) ...[
          const SizedBox(height: 8),
          Text(profile.bio!, textAlign: TextAlign.center),
        ],
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StatButton(
              value: profile.followerCount ?? 0,
              label: 'Pengikut',
              onPressed: onFollowers,
            ),
            _StatButton(
              value: profile.followingCount ?? 0,
              label: 'Mengikuti',
              onPressed: onFollowing,
            ),
            _StatButton(value: 0, label: 'Video', onPressed: null),
          ],
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit profil'),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: onDeleteAccount,
          icon: const Icon(Icons.delete_forever_outlined),
          label: const Text('Hapus akun lokal'),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
        ),
        const SizedBox(height: 12),
        const Divider(),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Video kamu',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}

class _StatButton extends StatelessWidget {
  const _StatButton({required this.value, required this.label, this.onPressed});

  final int value;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Text(
            '$value',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          Text(label),
        ],
      ),
    ),
  );
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({required this.video, required this.onDelete});

  final Video video;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (video.thumbnailUrl != null)
          Image.network(video.thumbnailUrl!, fit: BoxFit.cover)
        else
          ColoredBox(
            color: Colors.black12,
            child: Icon(
              video.status == 'READY'
                  ? Icons.video_library_outlined
                  : Icons.hourglass_top,
            ),
          ),
        Positioned(
          left: 6,
          bottom: 6,
          child: Text(
            '${video.viewsCount} tayangan',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              shadows: [Shadow(blurRadius: 3)],
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (value) {
              if (value == 'delete') onDelete();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'delete', child: Text('Hapus video')),
            ],
          ),
        ),
      ],
    ),
  );
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({
    required this.profile,
    required this.repository,
    required this.accessToken,
  });

  final UserProfile profile;
  final UserRepository repository;
  final String accessToken;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final _displayName = TextEditingController(
    text: widget.profile.displayName ?? '',
  );
  late final _bio = TextEditingController(text: widget.profile.bio ?? '');
  late final _avatarUrl = TextEditingController(
    text: widget.profile.avatarUrl ?? '',
  );
  late bool _isPrivate = widget.profile.isPrivate;
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final result = await widget.repository.updateMe(
        accessToken: widget.accessToken,
        displayName: _displayName.text.trim(),
        bio: _bio.text.trim(),
        avatarUrl: _avatarUrl.text.trim(),
        isPrivate: _isPrivate,
      );
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profil gagal disimpan.')));
      }
    }
  }

  @override
  void dispose() {
    _displayName.dispose();
    _bio.dispose();
    _avatarUrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit profil'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _displayName,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Nama tampilan'),
          ),
          TextField(
            controller: _bio,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Bio'),
          ),
          TextField(
            controller: _avatarUrl,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'URL avatar'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Akun privat'),
            value: _isPrivate,
            onChanged: (value) => setState(() => _isPrivate = value),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Simpan'),
      ),
    ],
  );
}

class _ConnectionsSheet extends StatefulWidget {
  const _ConnectionsSheet({
    required this.repository,
    required this.profileId,
    required this.accessToken,
    required this.followers,
  });

  final UserRepository repository;
  final String profileId;
  final String accessToken;
  final bool followers;

  @override
  State<_ConnectionsSheet> createState() => _ConnectionsSheetState();
}

class _ConnectionsSheetState extends State<_ConnectionsSheet> {
  List<FollowListItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final page = await widget.repository.listConnections(
        userId: widget.profileId,
        accessToken: widget.accessToken,
        followers: widget.followers,
      );
      if (mounted) {
        setState(() {
          _items = page.data;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .6,
    child: _loading
        ? const Center(child: CircularProgressIndicator())
        : _items.isEmpty
        ? Center(
            child: Text(
              widget.followers
                  ? 'Belum ada pengikut.'
                  : 'Belum mengikuti siapa pun.',
            ),
          )
        : ListView.builder(
            itemCount: _items.length,
            itemBuilder: (context, index) {
              final user = _items[index].user;
              return ListTile(
                leading: CircleAvatar(
                  backgroundImage: user.avatarUrl == null
                      ? null
                      : NetworkImage(user.avatarUrl!),
                  child: user.avatarUrl == null
                      ? const Icon(Icons.person)
                      : null,
                ),
                title: Text(user.displayName ?? user.username),
                subtitle: Text('@${user.username}'),
              );
            },
          ),
  );
}

class _ProfileMessage extends StatelessWidget {
  const _ProfileMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 20),
          Text(
            title,
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    ),
  );
}
