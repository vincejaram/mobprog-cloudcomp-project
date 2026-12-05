import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
import '../../friends/providers/friends_provider.dart';
import '../services/streak_proof_service.dart';
import 'streak_chat_screen.dart';

class StreakChatListScreen extends StatefulWidget {
  final CameraDescription camera;

  const StreakChatListScreen({super.key, required this.camera});

  @override
  State<StreakChatListScreen> createState() => _StreakChatListScreenState();
}

class _StreakChatListScreenState extends State<StreakChatListScreen> {
  final List<StreakChatRoom> _fallbackChats = DummyChatData.getDummyChats();
  bool _hasRequestedFriends = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasRequestedFriends) {
      _hasRequestedFriends = true;
      final userUuid = context.read<AuthProvider>().currentUser?.uuid;
      final friendsProvider = context.read<FriendsProvider>();
      if (userUuid != null &&
          userUuid.isNotEmpty &&
          friendsProvider.acceptedFriends.isEmpty &&
          !friendsProvider.isLoadingFriends) {
        Future.microtask(() {
          if (mounted) {
            friendsProvider.loadFriends(userUuid);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserUuid =
        context.watch<AuthProvider>().currentUser?.uuid ?? DummyChatData.currentUserId;
    final accepted = context.watch<FriendsProvider>().acceptedFriends;

    final List<StreakChatRoom> chatList = accepted.isNotEmpty
        ? accepted.map((friend) {
            return StreakChatRoom(
              chatId: StreakProofService.buildPairChatId(
                currentUserUuid,
                friend.friendUuid,
              ),
              buddyUuid: friend.friendUuid,
              buddyName: friend.friendUsername,
              buddyHandle: '@${friend.friendUsername}',
              currentStreak: friend.streakCount,
              bothVerifiedToday: false,
              messages: [],
            );
          }).toList()
        : _fallbackChats;

    return Scaffold(
      appBar: AppBar(title: const Text('Streak Chats')),
      body: ListView.builder(
        itemCount: chatList.length,
        itemBuilder: (context, index) {
          final StreakChatRoom room = chatList[index];
          final String lastMessageText = room.messages.isNotEmpty
              ? room.messages.last.text
              : 'Tap to chat or send today\'s task proof';

          final bool isStreakUnlocked = room.currentStreak >= 3;
          final Color fireColor = (isStreakUnlocked && room.bothVerifiedToday)
              ? Colors.deepOrange
              : Colors.grey;

          return ListTile(
            leading: CircleAvatar(
              child: Text(
                room.buddyName.isNotEmpty ? room.buddyName[0].toUpperCase() : 'B',
              ),
            ),
            title: Text(room.buddyName),
            subtitle: Text(lastMessageText),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_fire_department, color: fireColor),
                const SizedBox(width: 4),
                Text(
                  isStreakUnlocked
                      ? room.currentStreak.toString()
                      : '${room.currentStreak}/3',
                ),
              ],
            ),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => StreakChatScreen(
                    chatRoom: room,
                    camera: widget.camera,
                  ),
                ),
              );

              if (mounted) setState(() {});
            },
          );
        },
      ),
    );
  }
}