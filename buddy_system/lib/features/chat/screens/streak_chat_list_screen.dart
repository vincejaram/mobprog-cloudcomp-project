import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
  var fallbackChats = DummyChatData.getDummyChats();
  bool hasRequestedFriends = false;
  // lock para hindi ma-push nang dalawang beses yung streakchatscreen kapag na-double tap
  String? _openingBuddyUuid;

  //cache ng latest message at live streak per buddyUuid
  final Map<String, String> _lastMessageByBuddy = {};
  final Map<String, int> _liveStreakByBuddy = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (hasRequestedFriends == false) {
      hasRequestedFriends = true;
      var userUuid = context.read<AuthProvider>().currentUser?.uuid;
      var friendsProvider = context.read<FriendsProvider>();
      if (userUuid != null && userUuid.isNotEmpty) {
        Future.microtask(() async {
          if (!mounted) return;
          if (friendsProvider.acceptedFriends.isEmpty &&
              friendsProvider.isLoadingFriends == false) {
            await friendsProvider.loadFriends(userUuid);
          }
          if (mounted) {
            await _refreshChatSummaries(userUuid);
          }
        });
      }
    }
  }

  //fetch latest message + streak counter per accepted buddy
  Future<void> _refreshChatSummaries(String currentUserUuid) async {
    var accepted = context.read<FriendsProvider>().acceptedFriends;
    for (var friend in accepted) {
      try {
        var msgs = await _chatService.fetchStreakMessages(
          userUuid: currentUserUuid,
          buddyUuid: friend.friendUuid,
          limit: 1,
        );
        if (msgs.isNotEmpty && mounted) {
          setState(() {
            _lastMessageByBuddy[friend.friendUuid] = msgs.last.text;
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
    var accepted = friendsProvider.acceptedFriends;
    bool isLoading = friendsProvider.isLoadingFriends;

    // to get uploaded profile pic (if meron)
    final Map<String, String> profilePicByBuddy = {
      for (final friend in accepted) friend.friendUuid: friend.profilePicUrl,
    };

    List<StreakChatRoom> chatList = [];
    if (accepted.isNotEmpty) {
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
    } else {
      chatList = fallbackChats;
    }

    Widget mainContent = RefreshIndicator(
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
          if (room.messages.isNotEmpty) {
            lastMessageText = room.messages.last.text;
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
            subtitle: Text(
              lastMessageText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

    if (isLoading == true) {
      mainContent = Center(
        child: CircularProgressIndicator(),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('Streak Chats')),
      body: mainContent,
    );
  }
}
