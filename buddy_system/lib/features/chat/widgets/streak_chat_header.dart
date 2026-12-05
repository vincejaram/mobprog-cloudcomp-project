import 'package:flutter/material.dart';
import '../../../models/chat.dart';
import '../services/streak_proof_service.dart';

class StreakChatHeader extends StatelessWidget implements PreferredSizeWidget {
  final StreakChatRoom chatRoom;
  final StreakData? streakData;
  final bool isStreakActionLoading;
  final VoidCallback onNudgePressed;
  final VoidCallback? onFreezePressed;
  final VoidCallback? onRestorePressed;

  const StreakChatHeader({
    super.key,
    required this.chatRoom,
    this.streakData,
    this.isStreakActionLoading = false,
    required this.onNudgePressed,
    this.onFreezePressed,
    this.onRestorePressed,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveStreak = streakData?.currentStreak ?? chatRoom.currentStreak;
    final bool isUnlocked = effectiveStreak >= 3;
    final int freezeBalance = streakData?.freezeBalance ?? 1;
    final int restoreBalance = streakData?.restoreBalance ?? 1;

    Color streakColor = Colors.grey;
    String statusText = effectiveStreak == 0
        ? '3 days to start streak'
        : 'Day $effectiveStreak/3 to start streak';

    if (isUnlocked) {
      if (chatRoom.bothVerifiedToday || streakData?.streakStatus == 'active') {
        streakColor = Colors.deepOrange;
        statusText = 'Streak active ($effectiveStreak days)!';
      } else {
        streakColor = Colors.amber.shade700;
        statusText = 'Waiting for daily proofs';
      }
    }

    return AppBar(
      centerTitle: false,
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            chatRoom.buddyName,
            style: const TextStyle(fontSize: 15),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            statusText,
            style: TextStyle(fontSize: 11, color: streakColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      actions: [
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              isUnlocked ? '🔥 $effectiveStreak' : '🔥 $effectiveStreak/3',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isUnlocked ? streakColor : Colors.grey,
                fontSize: 13,
              ),
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Streak Freeze ($freezeBalance left)',
          onPressed: isStreakActionLoading ? null : onFreezePressed,
          icon: Badge(
            label: Text('$freezeBalance'),
            child: const Icon(Icons.ac_unit, size: 19, color: Colors.lightBlue),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: (streakData?.canUseRestore ?? false)
              ? 'Restore ended streak ($restoreBalance left)'
              : 'Streak Restore (only available when a streak ends)',
          onPressed: (isStreakActionLoading || !(streakData?.canUseRestore ?? false))
              ? null
              : onRestorePressed,
          icon: Badge(
            label: Text('$restoreBalance'),
            child: Icon(
              Icons.restore,
              size: 19,
              color: (streakData?.canUseRestore ?? false)
                  ? Colors.teal
                  : Colors.grey,
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.notifications_active, size: 19),
          tooltip: 'Nudge buddy',
          onPressed: onNudgePressed,
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}