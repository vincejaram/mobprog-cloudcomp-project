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
    Color streakColor = Colors.grey;
    String statusText = 'Waiting for daily proofs';

    if (chatRoom.bothVerifiedToday == true) {
      streakColor = Colors.deepOrange;
      statusText = 'Streak active today!';
    }

    return AppBar(
      title: Row(
        children: [
          CircleAvatar(
            child: Text(chatRoom.buddyName[0]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chatRoom.buddyName,
                  style: const TextStyle(fontSize: 16),
                ),
                Text(
                  statusText,
                  style: TextStyle(fontSize: 12, color: streakColor),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Row(
          children: [
            Icon(Icons.local_fire_department, color: streakColor),
            Text(
              chatRoom.currentStreak.toString(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: streakColor,
                fontSize: 16,
              ),
            ),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.notifications_active),
          onPressed: onNudgePressed,
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}