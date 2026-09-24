import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../feed/models/video.dart';
import '../../social/data/social_repository.dart';
import '../../social/models/social_models.dart';
import '../../social/presentation/comments_sheet.dart';
import '../data/user_repository.dart';
import '../models/user_profile.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    required this.repository,
    required this.accessToken,
    this.socialRepository,
    this.userId,
    this.onDeleteAccount,
    super.key,
  });

  final UserRepository repository;
  final SocialRepository? socialRepository;
  final String? accessToken;
  final String? userId;
  final Future<void> Function()? onDeleteAccount;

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

  @override
  void didUpdateWidget(covariant ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accessToken != widget.accessToken ||
        oldWidget.userId != widget.userId) {
      _load();
    }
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
      final isOtherUser = widget.userId != null && widget.userId!.isNotEmpty;
      UserProfile profile = isOtherUser
          ? await widget.repository.getProfile(
              userId: widget.userId!,
              accessToken: token,
            )
          : await widget.repository.getMe(token);

      // If viewing self, also fetch via getProfile(userId) to ensure latest follower and following counts
      if (!isOtherUser && profile.id.isNotEmpty) {
        try {
          final fullProfile = await widget.repository.getProfile(
            userId: profile.id,
            accessToken: token,
          );
          profile = profile.copyWith(
            followerCount: fullProfile.followerCount ?? profile.followerCount,
            followingCount: fullProfile.followingCount ?? profile.followingCount,
            isFollowing: fullProfile.isFollowing ?? profile.isFollowing,
            displayName: fullProfile.displayName ?? profile.displayName,
            bio: fullProfile.bio ?? profile.bio,
            avatarUrl: fullProfile.avatarUrl ?? profile.avatarUrl,
          );
        } catch (_) {
          // If getProfile for own user id fails, keep getMe profile
        }
      }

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

  Future<void> _toggleFollow() async {
    final profile = _profile;
    final token = widget.accessToken;
    final socialRepo = widget.socialRepository;
    if (profile == null || token == null || token.isEmpty || socialRepo == null) {
      return;
    }
    final nextFollowing = !(profile.isFollowing ?? false);
    final currentFollowers = profile.followerCount ?? 0;
    final nextFollowerCount = currentFollowers + (nextFollowing ? 1 : -1);

    setState(() {
      _profile = profile.copyWith(
        isFollowing: nextFollowing,
        followerCount: nextFollowerCount < 0 ? 0 : nextFollowerCount,
      );
    });

    try {
      final result = await socialRepo.setFollow(
        userId: profile.id,
        accessToken: token,
        following: nextFollowing,
      );
      if (mounted && _profile?.id == profile.id) {
        setState(() {
          _profile = _profile?.copyWith(
            isFollowing: result.isFollowing,
            followerCount: result.isFollowing
                ? currentFollowers + 1
                : (currentFollowers > 0 ? currentFollowers - 1 : 0),
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _profile = profile);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Status follow gagal diperbarui.')),
        );
      }
    }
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
        socialRepository: widget.socialRepository,
        profileId: profile.id,
        accessToken: token,
        followers: followers,
      ),
    );
    if (mounted) {
      _load();
    }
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
    if (widget.onDeleteAccount == null) return;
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
      await widget.onDeleteAccount!();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Akun gagal dihapus.')));
      }
    }
  }

  void _openVideo(int index) {
    final profileUser = _profile != null
        ? UserSummary(
            id: _profile!.id,
            username: _profile!.username,
            displayName: _profile!.displayName,
            avatarUrl: _profile!.avatarUrl,
            isPrivate: _profile!.isPrivate,
          )
        : null;

    final enrichedVideos = _videos.map((v) {
      if (v.user == null && profileUser != null) {
        return Video(
          id: v.id,
          userId: v.userId,
          title: v.title,
          description: v.description,
          durationSeconds: v.durationSeconds,
          status: v.status,
          retryCount: v.retryCount,
          likesCount: v.likesCount,
          viewsCount: v.viewsCount,
          commentsCount: v.commentsCount,
          createdAt: v.createdAt,
          thumbnailUrl: v.thumbnailUrl,
          hlsPlaylistUrl: v.hlsPlaylistUrl,
          likedByMe: v.likedByMe,
          isOwner: v.isOwner,
          user: profileUser,
        );
      }
      return v;
    }).toList();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ProfileVideoViewerPage(
          videos: enrichedVideos,
          initialIndex: index,
          accessToken: widget.accessToken,
          socialRepository: widget.socialRepository,
          userRepository: widget.repository,
        ),
      ),
    ).then((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (widget.accessToken == null || widget.accessToken!.isEmpty) {
      body = const _ProfileMessage(
        icon: Icons.lock_outline,
        title: 'Login diperlukan',
        message: 'Login untuk melihat profil dan video.',
      );
    } else if (_loading) {
      body = const _ProfileMessage(
        icon: Icons.hourglass_top,
        title: 'Memuat profil...',
        message: '',
      );
    } else if (_error != null) {
      body = _ProfileMessage(
        icon: Icons.cloud_off,
        title: 'Profil belum dapat dimuat',
        message: 'Periksa koneksi lalu coba lagi.',
        action: FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba lagi'),
        ),
      );
    } else {
      final profile = _profile!;
      final isSelf = widget.userId == null;
      body = RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _ProfileHeader(
                profile: profile,
                isSelf: isSelf,
                onEdit: _editProfile,
                onFollow: _toggleFollow,
                onFollowers: () => _showConnections(true),
                onFollowing: () => _showConnections(false),
                onDeleteAccount: widget.onDeleteAccount != null
                    ? _confirmDeleteAccount
                    : null,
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
                        isSelf: isSelf,
                        onTap: () => _openVideo(index),
                        onDelete: () => _deleteVideo(_videos[index]),
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    if (Navigator.canPop(context)) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_profile != null ? '@${_profile!.username}' : 'Profil'),
        ),
        body: body,
      );
    }
    return body;
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.isSelf,
    required this.onEdit,
    required this.onFollow,
    required this.onFollowers,
    required this.onFollowing,
    this.onDeleteAccount,
  });

  final UserProfile profile;
  final bool isSelf;
  final VoidCallback onEdit;
  final VoidCallback onFollow;
  final VoidCallback onFollowers;
  final VoidCallback onFollowing;
  final Future<void> Function()? onDeleteAccount;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFFFFB800), Color(0xFF10B981)],
            ),
          ),
          child: CircleAvatar(
            radius: 44,
            backgroundColor: const Color(0xFF17201D),
            backgroundImage: profile.avatarUrl == null
                ? null
                : NetworkImage(profile.avatarUrl!),
            child: profile.avatarUrl == null
                ? const Text('🐵', style: TextStyle(fontSize: 42))
                : null,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              profile.displayName ?? profile.username,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFFB800).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFFFB800).withValues(alpha: 0.4),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🍌', style: TextStyle(fontSize: 11)),
                  SizedBox(width: 4),
                  Text(
                    'Moki Sultan',
                    style: TextStyle(
                      color: Color(0xFFFFB800),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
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
              label: 'Rekan Moki',
              onPressed: onFollowers,
            ),
            _StatButton(
              value: profile.followingCount ?? 0,
              label: 'Moki Diikuti',
              onPressed: onFollowing,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (isSelf) ...[
          OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Text('🍌', style: TextStyle(fontSize: 16)),
            label: const Text('Edit Profil Moki'),
          ),
          if (onDeleteAccount != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onDeleteAccount,
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Hapus akun lokal'),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ] else ...[
          FilledButton.icon(
            onPressed: onFollow,
            icon: Text(
              (profile.isFollowing == true) ? '🐒' : '🍌',
              style: const TextStyle(fontSize: 16),
            ),
            label: Text(
              (profile.isFollowing == true) ? 'Rekan Moki' : 'Ikuti Moki',
            ),
          ),
        ],
        const SizedBox(height: 12),
        const Divider(),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            isSelf ? 'Video kamu' : 'Video',
            style: const TextStyle(fontWeight: FontWeight.w800),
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
  const _VideoTile({
    required this.video,
    required this.isSelf,
    required this.onTap,
    required this.onDelete,
  });

  final Video video;
  final bool isSelf;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final thumb = video.thumbnailUrl;
    final hasThumb = thumb != null && thumb.trim().isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasThumb)
                Image.network(
                  thumb,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => _fallbackTile(),
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return _fallbackTile(isLoading: true);
                  },
                )
              else
                _fallbackTile(),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xCC000000),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 6,
                bottom: 6,
                right: 6,
                child: Row(
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${video.viewsCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        shadows: [Shadow(blurRadius: 3)],
                      ),
                    ),
                    const Spacer(),
                    if (video.likesCount > 0) ...[
                      const Icon(
                        Icons.favorite,
                        size: 11,
                        color: Colors.redAccent,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${video.likesCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          shadows: [Shadow(blurRadius: 3)],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isSelf)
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
        ),
      ),
    );
  }

  Widget _fallbackTile({bool isLoading = false}) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2C3437), Color(0xFF15191B)],
      ),
    ),
    child: Center(
      child: isLoading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white54,
              ),
            )
          : Icon(
              video.status == 'READY' || video.hlsPlaylistUrl != null
                  ? Icons.play_circle_outline_rounded
                  : Icons.hourglass_top_rounded,
              color: Colors.white70,
              size: 32,
            ),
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
    this.socialRepository,
  });

  final UserRepository repository;
  final SocialRepository? socialRepository;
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

  void _openProfile(String userId) {
    if (userId.isEmpty) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => ProfilePage(
          repository: widget.repository,
          socialRepository: widget.socialRepository,
          accessToken: widget.accessToken,
          userId: userId,
        ),
      ),
    );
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
                onTap: () => _openProfile(user.id),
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

class ProfileVideoViewerPage extends StatefulWidget {
  const ProfileVideoViewerPage({
    required this.videos,
    required this.initialIndex,
    required this.accessToken,
    this.socialRepository,
    this.userRepository,
    super.key,
  });

  final List<Video> videos;
  final int initialIndex;
  final String? accessToken;
  final SocialRepository? socialRepository;
  final UserRepository? userRepository;

  @override
  State<ProfileVideoViewerPage> createState() => _ProfileVideoViewerPageState();
}

class _ProfileVideoViewerPageState extends State<ProfileVideoViewerPage>
    with WidgetsBindingObserver {
  late final PageController _pageController;
  late final List<Video> _videos;
  final _players = <int, VideoPlayerController>{};
  final _initializing = <int>{};
  final _errors = <int, String>{};
  final _likeBusy = <String>{};
  final _followStates = <String, bool>{};
  late int _activeIndex;
  bool _isMuted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _videos = List.of(widget.videos);
    _activeIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _activeIndex);
    _prepareAround(_activeIndex);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _playActive();
    } else {
      _pauseAll();
    }
  }

  Future<void> _prepareAround(int index) async {
    for (final candidate in [index - 1, index, index + 1]) {
      if (candidate >= 0 && candidate < _videos.length) {
        await _initializePlayer(candidate);
      }
    }
    _disposeOutsideWindow(index);
    _playActive();
  }

  String? _resolveVideoUrl(String? rawUrl) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    const baseUrl = 'https://mokiboxapi.binery.my.id';
    if (trimmed.startsWith('/')) {
      return '$baseUrl$trimmed';
    }
    return '$baseUrl/$trimmed';
  }

  Future<void> _initializePlayer(int index) async {
    if (_players.containsKey(index) || _initializing.contains(index)) return;
    final url = _resolveVideoUrl(_videos[index].hlsPlaylistUrl);
    if (url == null) {
      return;
    }
    _initializing.add(index);
    _errors.remove(index);
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      controller.setLooping(true);
      controller.setVolume(_isMuted ? 0 : 1);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _players[index] = controller;
      setState(() {});
    } catch (e) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _errors[index] = 'Gagal memuat format stream: $e';
        });
      }
    } finally {
      _initializing.remove(index);
    }
  }

  void _disposeOutsideWindow(int index) {
    final stale = _players.keys
        .where((key) => (key - index).abs() > 1)
        .toList();
    for (final key in stale) {
      _players.remove(key)?.dispose();
      _errors.remove(key);
    }
  }

  void _onPageChanged(int index) {
    _pauseAll();
    setState(() => _activeIndex = index);
    _prepareAround(index);
  }

  void _pauseAll() {
    for (final player in _players.values) {
      player.pause();
    }
  }

  void _playActive() {
    _players[_activeIndex]?.play();
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    for (final player in _players.values) {
      player.setVolume(_isMuted ? 0 : 1);
    }
  }

  Future<void> _toggleLike(int index) async {
    final token = widget.accessToken;
    final socialRepo = widget.socialRepository;
    if (token == null ||
        token.isEmpty ||
        socialRepo == null ||
        _likeBusy.contains(_videos[index].id)) {
      return;
    }
    final current = _videos[index];
    final nextLiked = !current.likedByMe;
    _likeBusy.add(current.id);
    setState(
      () => _videos[index] = current.copyWith(
        likedByMe: nextLiked,
        likesCount: current.likesCount + (nextLiked ? 1 : -1),
      ),
    );
    try {
      final result = await socialRepo.setLike(
        videoId: current.id,
        accessToken: token,
        liked: nextLiked,
      );
      if (!mounted) return;
      setState(
        () => _videos[index] = _videos[index].copyWith(
          likedByMe: result.liked,
          likesCount: result.likesCount,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _videos[index] = current);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Like gagal diperbarui.')));
    } finally {
      _likeBusy.remove(current.id);
    }
  }

  Future<void> _toggleFollow(int index) async {
    final token = widget.accessToken;
    final socialRepo = widget.socialRepository;
    final user = _videos[index].user;
    if (token == null || token.isEmpty || user == null || socialRepo == null) {
      return;
    }
    final following = !(_followStates[user.id] ?? false);
    setState(() => _followStates[user.id] = following);
    try {
      final result = await socialRepo.setFollow(
        userId: user.id,
        accessToken: token,
        following: following,
      );
      if (mounted) setState(() => _followStates[user.id] = result.isFollowing);
    } catch (_) {
      if (!mounted) return;
      setState(() => _followStates[user.id] = !following);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Status follow gagal diperbarui.')),
      );
    }
  }

  Future<void> _openComments(int index) async {
    final token = widget.accessToken;
    final socialRepo = widget.socialRepository;
    if (token == null || token.isEmpty || socialRepo == null) return;
    final result = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (context) => CommentsSheet(
        repository: socialRepo,
        userRepository: widget.userRepository,
        videoId: _videos[index].id,
        accessToken: token,
      ),
    );
    if (!mounted) return;
    if (result is int && result > 0) {
      setState(
        () => _videos[index] = _videos[index].copyWith(
          commentsCount: _videos[index].commentsCount + result,
        ),
      );
    } else if (result == true) {
      setState(
        () => _videos[index] = _videos[index].copyWith(
          commentsCount: _videos[index].commentsCount + 1,
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    for (final player in _players.values) {
      player.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            itemCount: _videos.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) => _ViewerItem(
              video: _videos[index],
              controller: _players[index],
              error: _errors[index],
              isActive: index == _activeIndex,
              isMuted: _isMuted,
              onToggleMute: _toggleMute,
              onRetry: () => _initializePlayer(index),
              onLike: () => _toggleLike(index),
              onComment: () => _openComments(index),
              onFollow: () => _toggleFollow(index),
              isLiked: _videos[index].likedByMe,
              isFollowing: _followStates[_videos[index].user?.id] ?? false,
            ),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            child: CircleAvatar(
              backgroundColor: Colors.black54,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewerItem extends StatelessWidget {
  const _ViewerItem({
    required this.video,
    required this.controller,
    this.error,
    required this.isActive,
    required this.isMuted,
    required this.onToggleMute,
    required this.onRetry,
    required this.onLike,
    required this.onComment,
    required this.onFollow,
    required this.isLiked,
    required this.isFollowing,
  });

  final Video video;
  final VideoPlayerController? controller;
  final String? error;
  final bool isActive;
  final bool isMuted;
  final VoidCallback onToggleMute;
  final VoidCallback onRetry;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onFollow;
  final bool isLiked;
  final bool isFollowing;

  void _togglePlayPause() {
    if (controller == null || !controller!.value.isInitialized) return;
    if (controller!.value.isPlaying) {
      controller!.pause();
    } else {
      controller!.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final userName =
        video.user?.displayName ?? video.user?.username ?? 'MokiBox';
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
            Image.network(
              video.thumbnailUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black),
            ),
          if (controller?.value.isInitialized == true)
            Center(
              child: AspectRatio(
                aspectRatio: controller!.value.aspectRatio,
                child: VideoPlayer(controller!),
              ),
            ),
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _togglePlayPause,
              child: const SizedBox.expand(),
            ),
          ),
          if (controller == null && video.hlsPlaylistUrl != null && error == null)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.orangeAccent,
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Gagal memuat video',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            ),
          if (video.hlsPlaylistUrl == null && error == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.hourglass_top_rounded,
                      color: Color(0xFFB7E35A),
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      video.status == 'PROCESSING'
                          ? 'Video sedang diproses server...'
                          : 'Video belum siap diputar',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Status: ${video.status}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (controller?.value.isInitialized == true)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller!,
              builder: (context, value, _) {
                if (!value.isPlaying) {
                  return Center(
                    child: GestureDetector(
                      onTap: _togglePlayPause,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          size: 56,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xCC000000),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 72,
            bottom: 30,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundImage: video.user?.avatarUrl != null
                          ? NetworkImage(video.user!.avatarUrl!)
                          : null,
                      child: video.user?.avatarUrl == null
                          ? const Icon(
                              Icons.person,
                              size: 18,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '@${video.user?.username ?? 'user'}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                if (video.title?.isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(
                    video.title!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  '$userName  ·  ${video.likesCount} suka  ·  ${video.commentsCount} komentar',
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            bottom: 30,
            child: Column(
              children: [
                _ViewerButton(
                  icon: isLiked ? Icons.favorite : Icons.favorite_border,
                  label: '${video.likesCount}',
                  color: isLiked ? Colors.redAccent : Colors.white,
                  tooltip: isLiked ? 'Unlike video' : 'Like video',
                  onPressed: onLike,
                ),
                _ViewerButton(
                  icon: Icons.mode_comment_outlined,
                  label: '${video.commentsCount}',
                  tooltip: 'Buka komentar',
                  onPressed: onComment,
                ),
                if (video.user != null)
                  _ViewerButton(
                    icon: isFollowing
                        ? Icons.person_remove_outlined
                        : Icons.person_add_outlined,
                    label: isFollowing ? 'Diikuti' : 'Ikuti',
                    tooltip: isFollowing
                        ? 'Berhenti mengikuti'
                        : 'Ikuti kreator',
                    onPressed: onFollow,
                  ),
                IconButton.filled(
                  onPressed: controller == null ? onRetry : onToggleMute,
                  tooltip: controller == null
                      ? 'Coba muat video lagi'
                      : (isMuted ? 'Nyalakan suara' : 'Matikan suara'),
                  icon: Icon(
                    controller == null
                        ? Icons.refresh
                        : (isMuted ? Icons.volume_off : Icons.volume_up),
                  ),
                  color: Colors.white,
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
          if (controller?.value.isInitialized == true)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                controller!,
                allowScrubbing: false,
                colors: const VideoProgressColors(
                  playedColor: Color(0xFFB7E35A),
                  bufferedColor: Colors.white54,
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ViewerButton extends StatelessWidget {
  const _ViewerButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.tooltip,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String tooltip;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      children: [
        IconButton(
          onPressed: onPressed,
          tooltip: tooltip,
          icon: Icon(icon, color: color, size: 30),
        ),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
