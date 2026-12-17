
import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../../core/config/app_config.dart';
import '../../../core/media/avatar_helper.dart';
import '../../../core/media/hls_controller.dart';
import '../../../core/network/api_error.dart';
import '../../dm/presentation/dm_badge_button.dart';
import '../../dm/presentation/dm_chat_page.dart';
import '../../feed/data/feed_repository.dart';
import '../../feed/models/video.dart';
import '../../feed/presentation/video_share_sheet.dart';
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
    this.feedRepository,
    this.userId,
    this.onDeleteAccount,
    this.onLogout,
    super.key,
  });

  final Future<void> Function()? onLogout;
  final UserRepository repository;
  final SocialRepository? socialRepository;
  final FeedRepository? feedRepository;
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
        _videos = videos.data.map(_withPlaylistFallback).toList();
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

  /// Endpoint daftar video profil bisa tidak menyertakan URL playlist HLS.
  /// Jika kosong dan video sudah siap, bentuk URL dari ID video.
  Video _withPlaylistFallback(Video v) {
    final url = v.hlsPlaylistUrl;
    if (url != null && url.trim().isNotEmpty) return v;
    const notReady = {'PROCESSING', 'PENDING', 'UPLOADING', 'FAILED', 'DELETED'};
    if (v.id.isEmpty || notReady.contains(v.status.toUpperCase())) return v;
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
      hlsPlaylistUrl: '/api/videos/${v.id}/playlist.m3u8',
      likedByMe: v.likedByMe,
      isOwner: v.isOwner,
      user: v.user,
      hashtags: v.hashtags,
      canDownload: v.canDownload,
      allowDownload: v.allowDownload,
      shareUrl: v.shareUrl,
    );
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
    if (result != null && mounted) {
      setState(() => _profile = result);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil berhasil diperbarui! '),
          backgroundColor: Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _changeUsername() async {
    final profile = _profile;
    final token = widget.accessToken;
    if (profile == null || token == null || token.isEmpty) return;
    final updated = await showDialog<UserProfile>(
      context: context,
      builder: (context) => _ChangeUsernameDialog(
        profile: profile,
        repository: widget.repository,
        accessToken: token,
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _profile = profile.copyWith(
          username: updated.username,
          usernameChangedAt: updated.usernameChangedAt ?? DateTime.now(),
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Username berhasil diubah ke @${updated.username}'),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _togglePrivacyQuick() async {
    final profile = _profile;
    final token = widget.accessToken;
    if (profile == null || token == null || token.isEmpty) return;
    final nextPrivate = !profile.isPrivate;
    setState(() => _profile = profile.copyWith(isPrivate: nextPrivate));
    try {
      final updated = await widget.repository.updateMe(
        accessToken: token,
        isPrivate: nextPrivate,
      );
      if (!mounted) return;
      setState(() {
        _profile = profile.copyWith(
          isPrivate: updated.isPrivate,
          displayName: updated.displayName,
          bio: updated.bio,
          avatarUrl: updated.avatarUrl,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isPrivate
                ? 'Akun sekarang bersifat privat'
                : 'Akun sekarang bersifat publik',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _profile = profile);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengubah privasi akun: $e')),
      );
    }
  }

  Future<void> _openAvatarPickerSheet() async {
    final profile = _profile;
    final token = widget.accessToken;
    if (profile == null || token == null || token.isEmpty) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => _AvatarPickerSheet(
        currentAvatarUrl: profile.avatarUrl,
        onPickImage: (source) async {
          Navigator.pop(context);
          await _pickAndUploadAvatar(source);
        },
        onRemove: profile.avatarUrl != null && profile.avatarUrl!.isNotEmpty
            ? () async {
                Navigator.pop(context);
                await _saveAvatarUrl('');
              }
            : null,
      ),
    );
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) return;
    try {
      final picked = await _pickAndCropAvatar(source);
      if (picked == null || !mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFFC6F432),
                ),
              ),
              SizedBox(width: 12),
              Text('Memperbarui foto profil Moki...'),
            ],
          ),
          duration: Duration(seconds: 4),
        ),
      );

      // Coba upload ke endpoint storage backend terlebih dahulu
      final newAvatarUrl = await widget.repository.uploadAvatar(
        file: picked,
        accessToken: token,
      );
      if (newAvatarUrl == null || newAvatarUrl.isEmpty) {
        throw Exception('Server tidak mengembalikan URL foto.');
      }

      await _saveAvatarUrl(newAvatarUrl, showSuccessMessage: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto profil berhasil diperbarui! ')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memperbarui foto: $e')),
      );
    }
  }

  Future<void> _saveAvatarUrl(String url, {bool showSuccessMessage = true}) async {
    final token = widget.accessToken;
    if (token == null || token.isEmpty) return;
    try {
      final updated = await widget.repository.updateMe(
        accessToken: token,
        avatarUrl: url,
      );
      if (!mounted) return;
      setState(() => _profile = updated);
      if (showSuccessMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              url.isEmpty
                  ? 'Foto profil dihapus (kembali ke default) '
                  : 'Foto profil berhasil diperbarui!',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan foto: $e')),
      );
    }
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
        return v.copyWith(user: profileUser);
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
          feedRepository: widget.feedRepository,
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
        secondaryAction: widget.onLogout == null
            ? null
            : OutlinedButton.icon(
                onPressed: () => widget.onLogout!(),
                icon: const Icon(Icons.logout),
                label: const Text('Logout'),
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
                onChangeUsername: _changeUsername,
                onTogglePrivacy: _togglePrivacyQuick,
                onEditAvatar: _openAvatarPickerSheet,
                onFollow: _toggleFollow,
                onFollowers: () => _showConnections(true),
                onFollowing: () => _showConnections(false),
                onMessage: isSelf
                    ? null
                    : () {
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(
                            builder: (_) => DmChatPage(
                              startChat: true,
                              peerUserId: profile.id,
                              peerHint: UserSummary(
                                id: profile.id,
                                username: profile.username,
                                displayName: profile.displayName,
                                avatarUrl: profile.avatarUrl,
                                isPrivate: profile.isPrivate,
                              ),
                            ),
                          ),
                        );
                      },
                onDeleteAccount: widget.onDeleteAccount != null
                    ? _confirmDeleteAccount
                    : null,
                onLogout: widget.onLogout,
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(0, 2, 0, 24),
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
                        crossAxisSpacing: 2,
                        mainAxisSpacing: 2,
                        childAspectRatio: .75,
                      ),
                      itemCount: _videos.length,
                      itemBuilder: (context, index) => _VideoTile(
                        video: _videos[index],
                        isSelf: isSelf,
                        onTap: () => _openVideo(index),
                        onShare: widget.feedRepository == null
                            ? null
                            : () => showVideoShareSheet(
                                context,
                                video: _videos[index],
                                repository: widget.feedRepository!,
                                accessToken: widget.accessToken,
                                onVideoUpdated: (updated) {
                                  if (mounted) {
                                    setState(() => _videos[index] = updated);
                                  }
                                },
                              ),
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
    required this.onChangeUsername,
    required this.onTogglePrivacy,
    required this.onEditAvatar,
    required this.onFollow,
    required this.onFollowers,
    required this.onFollowing,
    this.onMessage,
    this.onDeleteAccount,
    this.onLogout,
  });

  final Future<void> Function()? onLogout;

  final UserProfile profile;
  final bool isSelf;
  final VoidCallback onEdit;
  final VoidCallback onChangeUsername;
  final VoidCallback onTogglePrivacy;
  final VoidCallback onEditAvatar;
  final VoidCallback onFollow;
  final VoidCallback onFollowers;
  final VoidCallback onFollowing;
  final VoidCallback? onMessage;
  final Future<void> Function()? onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    final name = (profile.displayName != null &&
            profile.displayName!.trim().isNotEmpty)
        ? profile.displayName!.trim()
        : profile.username;
    final following = profile.isFollowing == true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        children: [
          GestureDetector(
            onTap: isSelf ? onEditAvatar : null,
            child: MokiAvatar(
              avatarUrl: profile.avatarUrl,
              radius: 48,
              fallbackText: profile.displayName ?? profile.username,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (profile.isPrivate) ...[
                const Icon(Icons.lock_outline, size: 16, color: Color(0xFFC6F432)),
                const SizedBox(width: 4),
              ],
              Text(
                '@${profile.username}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              if (isSelf) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Ganti username',
                  onPressed: onChangeUsername,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
          if (isSelf) ...[
            const SizedBox(height: 4),
            ActionChip(
              avatar: Icon(
                profile.isPrivate ? Icons.lock_outline : Icons.public,
                size: 16,
              ),
              label: Text(
                profile.isPrivate ? 'Akun Privat' : 'Akun Publik',
                style: const TextStyle(fontSize: 12),
              ),
              onPressed: onTogglePrivacy,
              visualDensity: VisualDensity.compact,
            ),
          ],
          if (name != profile.username) ...[
            const SizedBox(height: 2),
            Text(
              name,
              style: const TextStyle(color: Colors.white60, fontSize: 13),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _StatButton(
                value: profile.followingCount ?? 0,
                label: 'Mengikuti',
                onPressed: onFollowing,
              ),
              Container(width: 1, height: 22, color: Colors.white12),
              _StatButton(
                value: profile.followerCount ?? 0,
                label: 'Pengikut',
                onPressed: onFollowers,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (isSelf)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: onEdit,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(150, 44),
                  ),
                  child: const Text('Edit profil'),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 44,
                  width: 44,
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF333333)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const DmBadgeButton(),
                ),
                if (onLogout != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => onLogout!(),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Icon(Icons.logout_rounded, size: 20),
                  ),
                ],
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton(
                  onPressed: onFollow,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(140, 44),
                    backgroundColor: following
                        ? const Color(0xFF2A2A2A)
                        : const Color(0xFFC6F432),
                    foregroundColor: following ? Colors.white : Colors.black,
                  ),
                  child: Text(following ? 'Mengikuti' : 'Ikuti'),
                ),
                if (onMessage != null) ...[
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: onMessage,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(110, 44),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                    label: const Text('Pesan'),
                  ),
                ],
              ],
            ),
          if (profile.bio?.isNotEmpty == true) ...[
            const SizedBox(height: 14),
            Text(
              profile.bio!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, height: 1.35),
            ),
          ],
          if (isSelf && onDeleteAccount != null)
            TextButton(
              onPressed: onDeleteAccount,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text(
                'Hapus akun lokal',
                style: TextStyle(fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: Colors.white12),
          Align(
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.white, width: 2),
                ),
              ),
              child: const Icon(Icons.grid_on_rounded, size: 22),
            ),
          ),
        ],
      ),
    );
  }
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
    this.onShare,
  });

  final Video video;
  final bool isSelf;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final thumb = video.thumbnailUrl;
    final hasThumb = thumb != null && thumb.trim().isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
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
                      if (value == 'share') onShare?.call();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (context) => [
                      if (onShare != null)
                        const PopupMenuItem(
                          value: 'share',
                          child: Text('Bagikan & izin unduh'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Hapus video'),
                      ),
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
  late String _currentUsername = widget.profile.username;
  late DateTime? _usernameChangedAt = widget.profile.usernameChangedAt;
  late bool _isPrivate = widget.profile.isPrivate;
  late bool _defaultAllowDownload = widget.profile.defaultAllowDownload;
  bool _saving = false;

  Future<void> _openChangeUsername() async {
    final updated = await showDialog<UserProfile>(
      context: context,
      builder: (_) => _ChangeUsernameDialog(
        profile: widget.profile.copyWith(
          username: _currentUsername,
          usernameChangedAt: _usernameChangedAt,
        ),
        repository: widget.repository,
        accessToken: widget.accessToken,
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _currentUsername = updated.username;
        _usernameChangedAt = updated.usernameChangedAt ?? DateTime.now();
      });
    }
  }

  Future<void> _save() async {
    final newDisplayName = _displayName.text.trim();
    final newBio = _bio.text.trim();
    final newAvatarUrl = _avatarUrl.text.trim();

    setState(() => _saving = true);
    try {
      final result = await widget.repository.updateMe(
        accessToken: widget.accessToken,
        displayName: newDisplayName.isNotEmpty ? newDisplayName : null,
        bio: newBio != (widget.profile.bio ?? '') && newBio.isNotEmpty ? newBio : null,
        avatarUrl: newAvatarUrl != (widget.profile.avatarUrl ?? '') && newAvatarUrl.isNotEmpty
            ? newAvatarUrl
            : null,
        isPrivate: _isPrivate != widget.profile.isPrivate ? _isPrivate : null,
        defaultAllowDownload:
            _defaultAllowDownload != widget.profile.defaultAllowDownload
            ? _defaultAllowDownload
            : null,
      );

      final effectiveProfile = result.copyWith(
        username: _currentUsername,
        usernameChangedAt: _usernameChangedAt,
        displayName: newDisplayName.isNotEmpty ? newDisplayName : null,
        bio: newBio.isNotEmpty ? newBio : result.bio,
        avatarUrl: newAvatarUrl.isNotEmpty ? newAvatarUrl : result.avatarUrl,
        isPrivate: _isPrivate,
        defaultAllowDownload: _defaultAllowDownload,
      );

      if (mounted) Navigator.of(context).pop(effectiveProfile);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        var message = 'Profil gagal disimpan.';
        if (e is ApiError) {
          message = 'Gagal: ${e.message}';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _changeAvatar() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF121212),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => _AvatarPickerSheet(
        currentAvatarUrl: _avatarUrl.text,
        onPickImage: (source) async {
          Navigator.pop(sheetContext);
          await _pickImageForDialog(source);
        },
        onRemove: _avatarUrl.text.trim().isNotEmpty
            ? () {
                Navigator.pop(sheetContext);
                setState(() => _avatarUrl.text = '');
              }
            : null,
      ),
    );
  }

  Future<void> _pickImageForDialog(ImageSource source) async {
    try {
      final picked = await _pickAndCropAvatar(source);
      if (picked == null || !mounted) return;

      setState(() => _saving = true);
      final uploadedUrl = await widget.repository.uploadAvatar(
        file: picked,
        accessToken: widget.accessToken,
      );
      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        throw Exception('Server tidak mengembalikan URL foto.');
      }

      if (mounted) {
        setState(() {
          _avatarUrl.text = uploadedUrl;
          _saving = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih gambar: $e')),
        );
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
    title: const Text('Edit Profil Moki '),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: GestureDetector(
              onTap: _saving ? null : _changeAvatar,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomRight,
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFFC6F432), Color(0xFF10B981)],
                      ),
                    ),
                    child: MokiAvatar(
                      avatarUrl: _avatarUrl.text.trim().isEmpty
                          ? null
                          : _avatarUrl.text.trim(),
                      radius: 46,
                      fallbackText: _displayName.text.isNotEmpty
                          ? _displayName.text
                          : widget.profile.username,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFC6F432),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF121212),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.camera_alt_rounded,
                      size: 16,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _saving ? null : _changeAvatar,
            icon: const Icon(Icons.photo_camera_rounded, size: 16),
            label: const Text('Ganti / Upload Foto'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFC6F432),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.alternate_email_rounded),
            title: Text('@$_currentUsername'),
            subtitle: const Text('Username (maks. 1x per 7 hari)'),
            trailing: TextButton(
              onPressed: _saving ? null : _openChangeUsername,
              child: const Text('Ubah'),
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _displayName,
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nama tampilan (Display Name)',
              hintText: 'Tulis nama panggilanmu...',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
          ),
          TextField(
            controller: _bio,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Bio'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Akun privat'),
            subtitle: const Text('Hanya pengikut yang dapat melihat video kamu'),
            value: _isPrivate,
            onChanged: (value) => setState(() => _isPrivate = value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Izinkan unduh video baru'),
            subtitle: const Text('Pengaturan default untuk unggahan berikutnya'),
            value: _defaultAllowDownload,
            onChanged: (value) => setState(() => _defaultAllowDownload = value),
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

class _ChangeUsernameDialog extends StatefulWidget {
  const _ChangeUsernameDialog({
    required this.profile,
    required this.repository,
    required this.accessToken,
  });

  final UserProfile profile;
  final UserRepository repository;
  final String accessToken;

  @override
  State<_ChangeUsernameDialog> createState() => _ChangeUsernameDialogState();
}

class _ChangeUsernameDialogState extends State<_ChangeUsernameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.profile.username);
  bool _saving = false;
  String? _error;

  String? _validateUsername(String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value.length < 3 || value.length > 30) {
      return 'Panjang username harus 3–30 karakter';
    }
    if (!RegExp(r'^[a-z0-9._]+$').hasMatch(value)) {
      return 'Hanya huruf kecil a-z, angka 0-9, titik, atau garis bawah';
    }
    if (value.startsWith('.') ||
        value.endsWith('.') ||
        value.contains('..')) {
      return 'Tidak boleh diawali/diakhiri titik atau titik berurutan';
    }
    if (value.startsWith('deleted_')) {
      return 'Prefix deleted_ tidak diizinkan';
    }
    if (value == widget.profile.username.toLowerCase()) {
      return 'Username baru harus berbeda dari yang sekarang';
    }
    return null;
  }

  String _formatCooldown(DateTime nextAllowed) {
    final diff = nextAllowed.difference(DateTime.now());
    if (diff.inDays >= 1) return '${diff.inDays} hari lagi';
    if (diff.inHours >= 1) return '${diff.inHours} jam lagi';
    return '${diff.inMinutes.clamp(1, 59)} menit lagi';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await widget.repository.updateMyUsername(
        accessToken: widget.accessToken,
        username: _controller.text.trim().toLowerCase(),
      );
      if (mounted) Navigator.of(context).pop(updated);
    } on ApiError catch (e) {
      if (!mounted) return;
      final msg = switch (e.code) {
        'USERNAME_TAKEN' => 'Username sudah dipakai pengguna lain.',
        'USERNAME_CHANGE_COOLDOWN' =>
          'Username baru bisa diganti sekali setiap 7 hari. ${e.message}',
        _ => e.message,
      };
      setState(() {
        _saving = false;
        _error = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal mengubah username: $e';
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nextChange = widget.profile.nextUsernameChangeAt;
    final inCooldown =
        nextChange != null && nextChange.isAfter(DateTime.now());
    return AlertDialog(
      title: const Text('Ganti Username'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Username hanya bisa diganti maksimal 1 kali setiap 7 hari.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            if (inCooldown) ...[
              const SizedBox(height: 8),
              Text(
                'Cooldown aktif: dapat diganti ${_formatCooldown(nextChange)}.',
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _controller,
              maxLength: 30,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Username baru',
                prefixText: '@',
              ),
              validator: _validateUsername,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: (_saving || inCooldown) ? null : _submit,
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
                leading: MokiAvatar(
                  avatarUrl: user.avatarUrl,
                  radius: 20,
                  fallbackText: user.displayName ?? user.username,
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
    this.secondaryAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Widget? secondaryAction;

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
          if (secondaryAction != null) ...[
            const SizedBox(height: 12),
            secondaryAction!,
          ],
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
    this.feedRepository,
    super.key,
  });

  final List<Video> videos;
  final int initialIndex;
  final String? accessToken;
  final SocialRepository? socialRepository;
  final UserRepository? userRepository;
  final FeedRepository? feedRepository;

  @override
  State<ProfileVideoViewerPage> createState() => _ProfileVideoViewerPageState();
}

class _ProfileVideoViewerPageState extends State<ProfileVideoViewerPage>
    with WidgetsBindingObserver {
  late final PageController _pageController;
  late final List<Video> _videos;
  final _players = <int, VideoPlayerController>{};
  final _playerListeners = <int, VoidCallback>{};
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

  void _disposePlayer(int index) {
    final listener = _playerListeners.remove(index);
    final player = _players.remove(index);
    if (player != null) {
      if (listener != null) {
        player.removeListener(listener);
      }
      player.dispose();
    }
  }

  Future<void> _prepareAround(int index) async {
    if (index >= 0 && index < _videos.length) {
      await _initializePlayer(index);
    }
    for (final candidate in [index - 1, index + 1]) {
      if (candidate >= 0 && candidate < _videos.length) {
        _initializePlayer(candidate);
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
    final baseUrl = AppConfig.fromEnvironment().apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.startsWith('/')) {
      return '$baseUrl$trimmed';
    }
    return '$baseUrl/$trimmed';
  }

  Future<void> _initializePlayer(int index, {bool isRetry = false}) async {
    if (_initializing.contains(index)) return;
    if (!isRetry &&
        (_players.containsKey(index) || _errors.containsKey(index))) {
      return;
    }
    final url = _resolveVideoUrl(_videos[index].hlsPlaylistUrl);
    if (url == null) {
      return;
    }

    if (isRetry) {
      _disposePlayer(index);
      _errors.remove(index);
    }

    _initializing.add(index);
    VideoPlayerController? controller;
    try {
      controller = await createHlsController(
        url,
        accessToken: widget.accessToken,
      );

      void listener() {
        if (!mounted) return;
        final ctrl = _players[index];
        if (ctrl != null && ctrl.value.hasError) {
          ctrl.pause();
          final errorDesc = ctrl.value.errorDescription ??
              'ExoPlaybackException: Source error';
          debugPrint(
              '[MokiBox] Profile Video $index ExoPlayer error: $errorDesc');
          if (_errors[index] != errorDesc) {
            if (mounted) {
              setState(() {
                _errors[index] = errorDesc;
              });
            }
          }
        }
      }

      controller.addListener(listener);
      _playerListeners[index] = listener;

      await controller.initialize();
      controller.setLooping(true);
      controller.setVolume(_isMuted ? 0 : 1);
      if (!mounted) {
        controller.removeListener(listener);
        _playerListeners.remove(index);
        await controller.dispose();
        return;
      }
      _players[index] = controller;
      if (index == _activeIndex) {
        controller.play();
      }
      setState(() {});
    } catch (e) {
      if (controller != null) {
        final l = _playerListeners.remove(index);
        if (l != null) controller.removeListener(l);
        await controller.dispose();
      }
      if (mounted) {
        String errorMsg;
        if (e is ApiError && e.statusCode == 429) {
          errorMsg = e.message;
        } else if (e.toString().contains('429')) {
          errorMsg =
              'Terlalu banyak permintaan (429). Silakan coba lagi nanti.';
        } else {
          errorMsg = 'Gagal memuat video: $e';
        }
        setState(() {
          _errors[index] = errorMsg;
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
      _disposePlayer(key);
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
    for (final index in _players.keys.toList()) {
      _disposePlayer(index);
    }
    _playerListeners.clear();
    _players.clear();
    _errors.clear();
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
              onRetry: () => _initializePlayer(index, isRetry: true),
              onLike: () => _toggleLike(index),
              onComment: () => _openComments(index),
              onShare: widget.feedRepository == null
                  ? null
                  : () => showVideoShareSheet(
                      context,
                      video: _videos[index],
                      repository: widget.feedRepository!,
                      accessToken: widget.accessToken,
                      onVideoUpdated: (updated) {
                        if (mounted) {
                          setState(() => _videos[index] = updated);
                        }
                      },
                    ),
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
    this.onShare,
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
  final VoidCallback? onShare;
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
    final effectiveError = error ??
        (controller?.value.hasError == true
            ? (controller!.value.errorDescription ??
                'ExoPlaybackException: Source error')
            : null);
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (video.thumbnailUrl != null && video.thumbnailUrl!.isNotEmpty)
            Image.network(
              video.thumbnailUrl!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  const ColoredBox(color: Colors.black),
            ),
          if (controller?.value.isInitialized == true && effectiveError == null)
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
          if (controller == null &&
              video.hlsPlaylistUrl != null &&
              effectiveError == null)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (effectiveError != null)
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
                    Text(
                      effectiveError,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFC6F432),
                        foregroundColor: Colors.black,
                      ),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text(
                        'Coba lagi',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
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
                    MokiAvatar(
                      radius: 16,
                      avatarUrl: video.user?.avatarUrl,
                      fallbackText: video.user?.username,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      (video.user?.displayName?.trim().isNotEmpty ?? false)
                          ? video.user!.displayName!.trim()
                          : '@${video.user?.username ?? 'user'}',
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
                  '$userName  |  ${video.likesCount} suka  |  ${video.commentsCount} komentar',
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
                if (onShare != null)
                  _ViewerButton(
                    icon: Icons.share_rounded,
                    label: 'Bagikan',
                    tooltip: 'Bagikan & Unduh',
                    onPressed: onShare!,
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

class _AvatarPickerSheet extends StatelessWidget {
  const _AvatarPickerSheet({
    required this.currentAvatarUrl,
    required this.onPickImage,
    this.onRemove,
  });

  final String? currentAvatarUrl;
  final void Function(ImageSource source) onPickImage;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Ganti Foto Profil',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFC6F432).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.photo_library_rounded,
                  color: Color(0xFFC6F432),
                ),
              ),
              title: const Text('Pilih dari Galeri'),
              subtitle: const Text('Upload gambar foto dari HP Anda'),
              onTap: () => onPickImage(ImageSource.gallery),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  color: Color(0xFF10B981),
                ),
              ),
              title: const Text('Ambil Foto Kamera'),
              subtitle: const Text('Gunakan kamera langsung'),
              onTap: () => onPickImage(ImageSource.camera),
            ),
            if (onRemove != null)
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                ),
                title: const Text(
                  'Hapus Foto Profil',
                  style: TextStyle(color: Colors.redAccent),
                ),
                subtitle: const Text('Kembalikan ke avatar default Moki'),
                onTap: onRemove,
              ),
          ],
        ),
      ),
    );
  }
}

/// Pilih foto lalu crop persegi (1:1) seperti TikTok sebelum diunggah.
Future<XFile?> _pickAndCropAvatar(ImageSource source) async {
  final picked = await ImagePicker().pickImage(source: source);
  if (picked == null) return null;
  final cropped = await ImageCropper().cropImage(
    sourcePath: picked.path,
    aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
    maxWidth: 512,
    maxHeight: 512,
    compressFormat: ImageCompressFormat.jpg,
    compressQuality: 85,
    uiSettings: [
      AndroidUiSettings(
        toolbarTitle: 'Potong Foto Profil',
        toolbarColor: Colors.black,
        toolbarWidgetColor: Colors.white,
        activeControlsWidgetColor: const Color(0xFFC6F432),
        backgroundColor: Colors.black,
        cropStyle: CropStyle.circle,
        initAspectRatio: CropAspectRatioPreset.square,
        lockAspectRatio: true,
        hideBottomControls: true,
      ),
      IOSUiSettings(
        title: 'Potong Foto Profil',
        aspectRatioLockEnabled: true,
        cropStyle: CropStyle.circle,
      ),
    ],
  );
  if (cropped == null) return null;
  return XFile(cropped.path, mimeType: 'image/jpeg');
}