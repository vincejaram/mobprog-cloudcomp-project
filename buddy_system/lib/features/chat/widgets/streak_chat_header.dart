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
    final qualStreak = streakData?.qualificationStreak ?? 0;
    final bool isUnlocked =
        streakData?.isStreakUnlocked ?? (effectiveStreak > 0);
    final int freezeBalance = streakData?.freezeBalance ?? 0;
    final int restoreBalance = streakData?.restoreBalance ?? 0;
    final bool canFreeze = streakData?.canUseFreeze ?? false;
    final bool canRestore = streakData?.canUseRestore ?? false;

    Color streakColor = Colors.grey;
    String statusText = qualStreak == 0
        ? '3 days to start streak'
        : 'Day $qualStreak/3 to start streak';

    if (isUnlocked) {
      if (chatRoom.bothVerifiedToday || streakData?.streakStatus == 'active') {
        streakColor = Colors.deepOrange;
        statusText = 'Streak active ($effectiveStreak days)!';
      } else {
        streakColor = Colors.amber.shade700;
        statusText = 'Waiting for daily proofs';
      }
    } else if ((streakData?.brokenStreak ?? 0) > 0) {
      streakColor = Colors.teal;
      statusText =
          'Streak broken (${streakData!.brokenStreak}d) — Restore available';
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
              isUnlocked ? '🔥 $effectiveStreak' : '🔥 $qualStreak/3',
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
          tooltip: canFreeze
              ? 'Streak Freeze ($freezeBalance left)'
              : 'Streak Freeze (only available the day after a missed day)',
          onPressed:
              (isStreakActionLoading || !canFreeze) ? null : onFreezePressed,
          icon: Badge(
            label: Text('$freezeBalance'),
            child: Icon(
              Icons.ac_unit,
              size: 19,
              color: canFreeze ? Colors.lightBlue : Colors.grey,
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: canRestore
              ? 'Restore ended streak ($restoreBalance left)'
              : 'Streak Restore (only available when a streak ends)',
          onPressed:
              (isStreakActionLoading || !canRestore) ? null : onRestorePressed,
          icon: Badge(
            label: Text('$restoreBalance'),
            child: Icon(
              Icons.restore,
              size: 19,
              color: canRestore ? Colors.teal : Colors.grey,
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