import 'package:flutter/material.dart';
import '../models/chat.dart';

class StreakChatHeader extends StatelessWidget implements PreferredSizeWidget {
  final StreakChatRoom chatRoom;
  final VoidCallback onNudgePressed;

  const StreakChatHeader({
    super.key,
    required this.chatRoom,
    required this.onNudgePressed,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLit = chatRoom.bothVerifiedToday;

    return AppBar(
      titleSpacing: 0,
      title: Row(
        children: [
          CircleAvatar(
            backgroundColor: Colors.deepOrange.shade100,
            child: Text(
              chatRoom.buddyName[0],
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(chatRoom.buddyName, style: const TextStyle(fontSize: 16)),
                Text(
                  isLit ? 'Streak active today!' : 'Waiting for daily proofs',
                  style: TextStyle(
                    fontSize: 12,
                    color: isLit ? Colors.amber.shade700 : Colors.grey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        // Streak Counter Badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isLit ? Colors.deepOrange.withOpacity(0.15) : Colors.grey.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isLit ? Colors.deepOrange : Colors.grey,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.local_fire_department,
                size: 18,
                color: isLit ? Colors.deepOrange : Colors.grey,
              ),
              const SizedBox(width: 4),
              Text(
                '${chatRoom.currentStreak}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isLit ? Colors.deepOrange : Colors.grey,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Nudge Buddy',
          icon: const Icon(Icons.notifications_active_outlined),
          onPressed: onNudgePressed,
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}