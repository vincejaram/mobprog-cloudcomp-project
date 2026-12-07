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
    //use live streak galing aws pag loaded na, fallback sa local chatRoom
    int effectiveStreak = chatRoom.currentStreak;
    if (streakData != null) {
      effectiveStreak = streakData!.currentStreak;
    }

    //3 days muna bago  streak
    bool isUnlocked = false;
    if (effectiveStreak >= 3){
      isUnlocked = true;
    }

    int freezeBalance = 1;
    int restoreBalance = 1;
    if (streakData != null) {
      freezeBalance = streakData!.freezeBalance;
      restoreBalance = streakData!.restoreBalance;
    }

    //setting status text at kulay sa ilalim ng pangalan ng buddy
    Color streakColor = Colors.grey;
    var statusText = 'Day $qualStreak/3 to start streak';
    if (qualStreak == 0) {
      statusText = '3 days to start streak';
    }

    if (isUnlocked == true) {
      if (chatRoom.bothVerifiedToday == true || streakData?.streakStatus == 'active') {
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

    var streakCounterLabel = '$effectiveStreak/3';
    if (isUnlocked == true){
      streakCounterLabel = '$effectiveStreak';
    }

    //icon gamit instead of 🔥 emoji para mag-change color (grey pag inactive, amber/orange pag active)
    Color fireIconColor = Colors.grey;
    if (isUnlocked == true) {
      fireIconColor = streakColor;
    }

    //disabled yung restore pag active pa or wala pang 3 days, ma-unlock lang pag nag-end na
    bool canRestore = false;
    if (streakData != null && streakData!.canUseRestore == true) {
      canRestore = true;
    }

    var restoreTooltip = 'Streak Restore (only available when a streak ends)';
    Color restoreIconColor = Colors.grey;
    if (canRestore == true){
      restoreTooltip = 'Restore ended streak ($restoreBalance left)';
      restoreIconColor = Colors.teal;
    }

    //disable muna freeze/restore buttons habang nag-loload pa api call
    VoidCallback? activeFreezeCallback;
    if (isStreakActionLoading == false) {
      activeFreezeCallback = onFreezePressed;
    }

    VoidCallback? activeRestoreCallback;
    if (isStreakActionLoading == false && canRestore == true) {
      activeRestoreCallback = onRestorePressed;
    }

    var streakCounterLabel = '$effectiveStreak/3';
    if (isUnlocked == true){
      streakCounterLabel = '$effectiveStreak';
    }

    //icon gamit instead of 🔥 emoji para mag-change color (grey pag inactive, amber/orange pag active)
    Color fireIconColor = Colors.grey;
    if (isUnlocked == true) {
      fireIconColor = streakColor;
    }

    //disabled yung restore pag active pa or wala pang 3 days, ma-unlock lang pag nag-end na
    bool canRestore = false;
    if (streakData != null && streakData!.canUseRestore == true) {
      canRestore = true;
    }

    var restoreTooltip = 'Streak Restore (only available when a streak ends)';
    Color restoreIconColor = Colors.grey;
    if (canRestore == true){
      restoreTooltip = 'Restore ended streak ($restoreBalance left)';
      restoreIconColor = Colors.teal;
    }

    //disable muna freeze/restore buttons habang nag-loload pa api call
    VoidCallback? activeFreezeCallback;
    if (isStreakActionLoading == false) {
      activeFreezeCallback = onFreezePressed;
    }

    VoidCallback? activeRestoreCallback;
    if (isStreakActionLoading == false && canRestore == true) {
      activeRestoreCallback = onRestorePressed;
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
            style: TextStyle(fontSize: 15),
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
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_fire_department,
                  size: 18,
                  color: fireIconColor,
                ),
                SizedBox(width: 2),
                Text(
                  streakCounterLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: fireIconColor,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Streak Freeze ($freezeBalance left)',
          onPressed: activeFreezeCallback,
          icon: Badge(
            label: Text('$freezeBalance'),
            child: Icon(Icons.ac_unit, size: 19, color: Colors.lightBlue),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: restoreTooltip,
          onPressed: activeRestoreCallback,
          icon: Badge(
            label: Text('$restoreBalance'),
            child: Icon(
              Icons.restore,
              size: 19,
              color: restoreIconColor,
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.notifications_active, size: 19),
          tooltip: 'Nudge buddy',
          onPressed: () {
            onNudgePressed();
          },
        ),
      ],
    );
  }

  @override
  Size get preferredSize => Size.fromHeight(kToolbarHeight);
}