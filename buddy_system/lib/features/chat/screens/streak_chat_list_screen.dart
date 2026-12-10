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
  // lock para hindi ma-push nang dalawang beses yung streakchatscreen kapag na-double tap
  String? _openingBuddyUuid;

  //cache ng latest message, datetime, at live streak per buddyUuid
  final Map<String, String> _lastMessageByBuddy = {};
  final Map<String, DateTime> _lastMessageTimeByBuddy = {};
  final Map<String, int> _liveStreakByBuddy = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userUuid = context.watch<AuthProvider>().currentUser?.uuid;
    if (userUuid != null &&
        userUuid.isNotEmpty &&
        _loadedForUserUuid != userUuid) {
      _loadedForUserUuid = userUuid;
      final friendsProvider = context.read<FriendsProvider>();
      Future.microtask(() async {
        if (!mounted) return;
        setState(() => _isInitialSyncing = true);
        try {
          if (friendsProvider.acceptedFriends.isEmpty &&
              !friendsProvider.isLoadingFriends) {
            await friendsProvider.loadFriends(userUuid);
          }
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

  // format recent chat date & time (e.g. "6:25 PM", "Yesterday • 4:10 PM", "Dec 8 • 2:15 PM")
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

  //fetch latest message + streak counter per accepted buddy
  Future<void> _refreshChatSummaries(String currentUserUuid) async {
    final accepted = context
        .read<FriendsProvider>()
        .acceptedFriends
        .where((f) => f.friendUuid.isNotEmpty && f.friendUuid != currentUserUuid)
        .toList();

    for (var friend in accepted) {
      try {
        // fetch more than 1 message so oldest-first backend sorting still yields the true newest message
        var msgs = await _chatService.fetchStreakMessages(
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
        var streak = await _chatService.fetchStreak(
          currentUserUuid,
          buddyUuid: friend.friendUuid,
        );
        if (mounted) {
          setState(() {
            _liveStreakByBuddy[friend.friendUuid] = streak.currentStreak;
          });
        }
      } catch (_) {}
    }
  }

  //buksan chat room with napiling buddy then refresh pag balik
  void openChatRoom(StreakChatRoom room, String currentUserUuid) async {
    // iwas double tap push
    if (_openingBuddyUuid != null) return;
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
        await _refreshChatSummaries(currentUserUuid);
      }
    } finally {
      if (mounted) {
        setState(() => _openingBuddyUuid = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    var currentUserUuid = DummyChatData.currentUserId;
    var loggedUuid = context.watch<AuthProvider>().currentUser?.uuid;
    if (loggedUuid != null && loggedUuid.isNotEmpty) {
      currentUserUuid = loggedUuid;
    }

    var friendsProvider = context.watch<FriendsProvider>();
    var accepted = friendsProvider.acceptedFriends
        .where(
          (f) => f.friendUuid.isNotEmpty && f.friendUuid != currentUserUuid,
        )
        .toList();
    bool isLoading = friendsProvider.isLoadingFriends || _isInitialSyncing;

    // to get uploaded profile pic (if meron)
    final Map<String, String> profilePicByBuddy = {
      for (final friend in accepted) friend.friendUuid: friend.profilePicUrl,
    };

    List<StreakChatRoom> chatList = [];
    for (var friend in accepted) {
      var pairId = StreakProofService.buildPairChatId(
        currentUserUuid,
        friend.friendUuid,
      );
      var streakVal =
          _liveStreakByBuddy[friend.friendUuid] ?? friend.streakCount;
      StreakChatRoom newRoom = StreakChatRoom(
        chatId: pairId,
        buddyUuid: friend.friendUuid,
        buddyName: friend.friendUsername,
        buddyHandle: '@${friend.friendUsername}',
        currentStreak: streakVal,
        bothVerifiedToday: false,
        messages: [],
      );
      chatList.add(newRoom);
    }

    Widget mainContent;
    if (isLoading && chatList.isEmpty) {
      mainContent = const Center(
        child: CircularProgressIndicator(),
      );
    } else if (chatList.isEmpty) {
      mainContent = RefreshIndicator(
        onRefresh: () async {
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
          await friendsProvider.loadFriends(currentUserUuid);
          await _refreshChatSummaries(currentUserUuid);
        },
        child: ListView.builder(
          itemCount: chatList.length,
          itemBuilder: (context, index) {
            var room = chatList[index];
            var lastMessageText =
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

            bool isStreakUnlocked = room.currentStreak >= 3;

            Color fireColor = Colors.grey;
            if (isStreakUnlocked && room.bothVerifiedToday == true) {
              fireColor = Colors.deepOrange;
            }

            var streakLabel = isStreakUnlocked
                ? room.currentStreak.toString()
                : '${room.currentStreak}/3';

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