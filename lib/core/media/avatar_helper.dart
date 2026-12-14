import 'dart:convert';
import 'package:flutter/material.dart';

/// Mengubah string [avatarUrl] (baik berupa HTTP/HTTPS URL maupun data URI Base64)
/// menjadi [ImageProvider] yang siap ditampilkan di Flutter.
ImageProvider? getAvatarImageProvider(String? avatarUrl) {
  if (avatarUrl == null || avatarUrl.trim().isEmpty) return null;
  final trimmed = avatarUrl.trim();
  if (trimmed.startsWith('data:image/')) {
    final commaIndex = trimmed.indexOf(',');
    if (commaIndex != -1) {
      try {
        final base64String = trimmed.substring(commaIndex + 1);
        final bytes = base64Decode(base64String);
        return MemoryImage(bytes);
      } catch (_) {
        return null;
      }
    }
  }
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return NetworkImage(trimmed);
  }
  return null;
}

/// Widget foto profil avatar MokiBox yang mendukung URL, Base64 data URI,
/// dan fallback emoji lucu.
class MokiAvatar extends StatelessWidget {
  const MokiAvatar({
    super.key,
    required this.avatarUrl,
    this.radius = 20,
    this.fallbackEmoji = '🐵',
    this.fallbackText,
    this.border,
  });

  final String? avatarUrl;
  final double radius;
  final String fallbackEmoji;
  final String? fallbackText;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    final imageProvider = getAvatarImageProvider(avatarUrl);
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF17201D),
      backgroundImage: imageProvider,
      child: imageProvider == null
          ? (fallbackText != null && fallbackText!.trim().isNotEmpty
              ? Text(
                  fallbackText!.trim().substring(0, 1).toUpperCase(),
                  style: TextStyle(
                    fontSize: radius * 0.9,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFFFB800),
                  ),
                )
              : Text(
                  fallbackEmoji,
                  style: TextStyle(fontSize: radius * 0.95),
                ))
          : null,
    );

    if (border == null) return avatar;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: border,
      ),
      child: avatar,
    );
  }
}
