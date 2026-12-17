import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/dm_controller.dart';
import 'dm_inbox_page.dart';

class DmBadgeButton extends ConsumerWidget {
  const DmBadgeButton({
    this.backgroundColor,
    this.iconColor = Colors.white,
    super.key,
  });

  final Color? backgroundColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(
      dmControllerProvider.select((state) => state.totalUnreadCount),
    );
    final isAuthenticated = ref.watch(
      dmControllerProvider.select((state) => state.isAuthenticated),
    );

    if (!isAuthenticated) {
      return const SizedBox.shrink();
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          tooltip: 'Pesan Langsung (DM)',
          onPressed: () {
            Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => const DmInboxPage()),
            );
          },
          style: backgroundColor != null
              ? IconButton.styleFrom(
                  backgroundColor: backgroundColor,
                  foregroundColor: iconColor,
                )
              : null,
          icon: Icon(Icons.chat_bubble_outline_rounded, color: iconColor),
        ),
        if (unread > 0)
          Positioned(
            right: 4,
            top: 4,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFC6F432),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.black, width: 1.2),
                ),
                child: Text(
                  unread > 99 ? '99+' : '$unread',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
