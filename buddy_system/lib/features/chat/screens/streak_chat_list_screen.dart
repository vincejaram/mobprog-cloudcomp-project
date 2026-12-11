import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/services/world_time_service.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
import '../../friends/providers/friends_provider.dart';
import '../../proof/services/streak_proof_service.dart';
import 'streak_chat_screen.dart';

class StreakChatListScreen extends StatefulWidget {
  final CameraDescription? camera;

  const StreakChatListScreen({super.key, required this.camera});

  @override
  State<StreakChatListScreen> createState() => _StreakChatListScreenState();
}

class _StreakChatListScreenState extends State<StreakChatListScreen> {
  final StreakProofService _chatService = StreakProofService();
  String? _loadedForUserUuid;
  bool _isInitialSyncing = false;
  String? _openingBuddyUuid;

  // Cache latest message, datetime, and full live StreakData per buddyUuid
  final Map<String, String> _lastMessageByBuddy = {};
  final Map<String, DateTime> _lastMessageTimeByBuddy = {};
  final Map<String, StreakData> _liveStreakDataByBuddy = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userUuid = context.watch<AuthProvider>().currentUser?.uuid;
    if (userUuid != null &&
        userUuid.isNotEmpty &&
        _loadedForUserUuid != userUuid) {
      _loadedForUserUuid = userUuid;
      _lastMessageByBuddy.clear();
      _lastMessageTimeByBuddy.clear();
      _liveStreakDataByBuddy.clear();

      final friendsProvider = context.read<FriendsProvider>();
      Future.microtask(() async {
        if (!mounted) return;
        setState(() => _isInitialSyncing = true);
        try {
          await friendsProvider.loadFriends(userUuid);
          if (mounted) {
            await _refreshChatSummaries(userUuid);
          }
        } finally {
          if (mounted) {
            setState(() => _isInitialSyncing = false);
          }
        }
      });
    }
  }

  String _formatRecentDateTime(DateTime dt) {
    final local = dt.toLocal();
    final now = WorldTimeService.currentManilaTime;
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(local.year, local.month, local.day);
    final diff = today.difference(msgDay).inDays;

    int hour12 = local.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final mins = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    final timePart = '$hour12:$mins $period';

    if (diff == 0) {
      return timePart;
    }
    if (diff == 1) {
      return 'Yesterday • $timePart';
    }

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[local.month - 1]} ${local.day} • $timePart';
  }

  String _formatLastMessagePreview({
    required ChatMessage msg,
    required String currentUserUuid,
  }) {
    final isMe = msg.senderId == currentUserUuid;
    final senderPrefix = isMe ? 'You: ' : '';

    final trimmedText = msg.text.trim();
    if (trimmedText.isNotEmpty) {
      return '$senderPrefix$trimmedText';
    }

    final hasProof =
        msg.proofStatus != ProofStatus.none ||
        (msg.proofImageKey != null && msg.proofImageKey!.isNotEmpty) ||
        (msg.imagePath != null && msg.imagePath!.isNotEmpty);

    if (hasProof) {
      final taskLabel =
          (msg.taskTitle != null && msg.taskTitle!.trim().isNotEmpty)
              ? ' for "${msg.taskTitle!.trim()}"'
              : '';
      return '${senderPrefix}Sent task proof$taskLabel';
    }

    return '${senderPrefix}Sent a message';
  }

  // Fetch latest message + full StreakData (including qualificationStreak) per accepted buddy
  Future<void> _refreshChatSummaries(String currentUserUuid) async {
    if (currentUserUuid.isEmpty) return;

    final accepted = context
        .read<FriendsProvider>()
        .acceptedFriends
        .where((f) => f.friendUuid.isNotEmpty && f.friendUuid != currentUserUuid)
        .toList();

    for (final friend in accepted) {
      try {
        final msgs = await _chatService.fetchStreakMessages(
          userUuid: currentUserUuid,
          buddyUuid: friend.friendUuid,
          limit: 20,
        );
        if (msgs.isNotEmpty && mounted) {
          msgs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
          final latest = msgs.last;

          setState(() {
            _lastMessageByBuddy[friend.friendUuid] = _formatLastMessagePreview(
              msg: latest,
              currentUserUuid: currentUserUuid,
            );
            _lastMessageTimeByBuddy[friend.friendUuid] = latest.timestamp;
          });
        }
      } catch (_) {}

      try {
        final streak = await _chatService.fetchStreak(
          currentUserUuid,
          buddyUuid: friend.friendUuid,
        );
        if (mounted) {
          setState(() {
            _liveStreakDataByBuddy[friend.friendUuid] = streak;
          });
        }
      } catch (_) {}
    }
  }

  Future<void> openChatRoom(StreakChatRoom room, String currentUserUuid) async {
    if (_openingBuddyUuid != null || currentUserUuid.isEmpty) return;
    setState(() => _openingBuddyUuid = room.buddyUuid);

    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => StreakChatScreen(
            chatRoom: room,
            camera: widget.camera,
          ),
        ),
      );

      if (mounted) {
        await context.read<FriendsProvider>().loadFriends(currentUserUuid);
        if (mounted) {
          await _refreshChatSummaries(currentUserUuid);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _openingBuddyUuid = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserUuid =
        context.watch<AuthProvider>().currentUser?.uuid ?? '';

    final friendsProvider = context.watch<FriendsProvider>();
    final isStaleProviderData =
        friendsProvider.loadedForUserUuid != null &&
        friendsProvider.loadedForUserUuid != currentUserUuid;

    final accepted = (currentUserUuid.isEmpty || isStaleProviderData)
        ? <dynamic>[]
        : friendsProvider.acceptedFriends
              .where(
                (f) =>
                    f.friendUuid.isNotEmpty && f.friendUuid != currentUserUuid,
              )
              .toList();
    final bool isLoading =
        friendsProvider.isLoadingFriends ||
        _isInitialSyncing ||
        isStaleProviderData;

    final Map<String, String> profilePicByBuddy = {
      for (final friend in accepted) friend.friendUuid: friend.profilePicUrl,
    };

    final todayManila = WorldTimeService.currentManilaTime;
    final todayStr =
        '${todayManila.year.toString().padLeft(4, '0')}-${todayManila.month.toString().padLeft(2, '0')}-${todayManila.day.toString().padLeft(2, '0')}';

    final List<StreakChatRoom> chatList = [];
    for (final friend in accepted) {
      final pairId = StreakProofService.buildPairChatId(
        currentUserUuid,
        friend.friendUuid,
      );
      final liveStreak = _liveStreakDataByBuddy[friend.friendUuid];
      final effectiveStreak = liveStreak?.currentStreak ?? friend.streakCount;
      final verifiedToday = liveStreak?.lastCompletedDate == todayStr;

      chatList.add(
        StreakChatRoom(
          chatId: pairId,
          buddyUuid: friend.friendUuid,
          buddyName: friend.friendUsername,
          buddyHandle: '@${friend.friendUsername}',
          currentStreak: effectiveStreak,
          bothVerifiedToday: verifiedToday,
          messages: [],
        ),
      );
    }

    Widget mainContent;
    if (isLoading && chatList.isEmpty) {
      mainContent = const Center(
        child: CircularProgressIndicator(),
      );
    } else if (chatList.isEmpty) {
      mainContent = RefreshIndicator(
        onRefresh: () async {
          if (currentUserUuid.isEmpty) return;
          await friendsProvider.loadFriends(currentUserUuid);
          await _refreshChatSummaries(currentUserUuid);
        },
        child: ListView(
          children: const [
            SizedBox(height: 120),
            Center(
              child: Text(
                'No accepted buddies yet. Add a buddy to start a streak chat!',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          ],
        ),
      );
    } else {
      mainContent = RefreshIndicator(
        onRefresh: () async {
          if (currentUserUuid.isEmpty) return;
          await friendsProvider.loadFriends(currentUserUuid);
          await _refreshChatSummaries(currentUserUuid);
        },
        child: ListView.builder(
          itemCount: chatList.length,
          itemBuilder: (context, index) {
            final room = chatList[index];
            final liveStreak = _liveStreakDataByBuddy[room.buddyUuid];

            String lastMessageText =
                _lastMessageByBuddy[room.buddyUuid] ??
                'Tap to chat or send today\'s task proof';
            DateTime? lastMessageTime = _lastMessageTimeByBuddy[room.buddyUuid];

            if (room.messages.isNotEmpty) {
              lastMessageText = _formatLastMessagePreview(
                msg: room.messages.last,
                currentUserUuid: currentUserUuid,
              );
              lastMessageTime = room.messages.last.timestamp;
            }

            final int effectiveStreak =
                liveStreak?.currentStreak ?? room.currentStreak;
            final int qualStreak =
                liveStreak?.qualificationStreak ?? effectiveStreak;
            final bool isStreakUnlocked =
                effectiveStreak >= 3 || liveStreak?.streakStatus == 'active';

            Color fireColor = Colors.grey;
            if (isStreakUnlocked) {
              if (room.bothVerifiedToday ||
                  liveStreak?.streakStatus == 'active') {
                fireColor = Colors.deepOrange;
              } else {
                fireColor = Colors.amber.shade700;
              }
            }

            final String streakLabel = isStreakUnlocked
                ? effectiveStreak.toString()
                : '$qualStreak/3';

            return ListTile(
              leading: UserAvatar(
                imageUrl: profilePicByBuddy[room.buddyUuid] ?? '',
                seed: room.buddyUuid,
                radius: 22,
              ),
              title: Text(room.buddyName),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    lastMessageText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (lastMessageTime != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      _formatRecentDateTime(lastMessageTime),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.local_fire_department, color: fireColor),
                  SizedBox(width: (MediaQuery.sizeOf(context).width) * 0.01),
                  Text(streakLabel),
                ],
              ),
              onTap: () {
                openChatRoom(room, currentUserUuid);
              },
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Streak Chats')),
      body: mainContent,
    );
  }
}