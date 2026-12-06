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
  // dummy chats muna FOR TESTING LANG pag wala pang accepted friends sa db
  var fallbackChats = DummyChatData.getDummyChats();
  bool hasRequestedFriends = false;

  //load accepted friends once open ng screen
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (hasRequestedFriends == false) {
      hasRequestedFriends = true;
      var userUuid = context.read<AuthProvider>().currentUser?.uuid;
      var friendsProvider = context.read<FriendsProvider>();
      if (userUuid != null && userUuid.isNotEmpty) {
        if (friendsProvider.acceptedFriends.isEmpty && friendsProvider.isLoadingFriends == false) {
          Future.microtask(() {
            if (mounted) {
              friendsProvider.loadFriends(userUuid);
            }
          });
        }
      }
    }
  }

  //buksan chat room with napiling buddy then refresh pag balik
  void openChatRoom(StreakChatRoom room) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => StreakChatScreen(
          chatRoom: room,
          camera: widget.camera,
        ),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    //kunin uuid ng naka-login, fallback sa dummy id (again, FOR TESTING LANG TO) pag wala
    var currentUserUuid = DummyChatData.currentUserId;
    var loggedUuid = context.watch<AuthProvider>().currentUser?.uuid;
    if (loggedUuid != null && loggedUuid.isNotEmpty) {
      currentUserUuid = loggedUuid;
    }

    var friendsProvider = context.watch<FriendsProvider>();
    var accepted = friendsProvider.acceptedFriends;
    bool isLoading = friendsProvider.isLoadingFriends;

    //gawing chat rooms yung accepted friends, else gamitin yung fallbackChats
    List<StreakChatRoom> chatList = [];
    if (accepted.isNotEmpty) {
      for (var friend in accepted) {
        var pairId = StreakProofService.buildPairChatId(
          currentUserUuid,
          friend.friendUuid,
        );
        StreakChatRoom newRoom = StreakChatRoom(
          chatId: pairId,
          buddyUuid: friend.friendUuid,
          buddyName: friend.friendUsername,
          buddyHandle: '@${friend.friendUsername}',
          currentStreak: friend.streakCount,
          bothVerifiedToday: false,
          messages: [],
        );
        chatList.add(newRoom);
      }
    } else {
      chatList = fallbackChats;
    }

    Widget mainContent = ListView.builder(
      itemCount: chatList.length,
      itemBuilder: (context, index) {
        var room = chatList[index];
        var lastMessageText = 'Tap to chat or send today\'s task proof';
        if (room.messages.isNotEmpty){
          lastMessageText = room.messages.last.text;
        }

        //3 days muna to unlock streak fire parang tiktok lang
        bool isStreakUnlocked = false;
        if (room.currentStreak >= 3) {
          isStreakUnlocked = true;
        }

        //orange lang yung apoy pag unlocked na tas verified pareho today
        Color fireColor = Colors.grey;
        if (isStreakUnlocked && room.bothVerifiedToday == true){
          fireColor = Colors.deepOrange;
        }

        var firstLetter = 'B';
        if (room.buddyName.isNotEmpty) {
          firstLetter = room.buddyName[0].toUpperCase();
        }

        var streakLabel = '${room.currentStreak}/3';
        if (isStreakUnlocked == true) {
          streakLabel = room.currentStreak.toString();
        }

        return ListTile(
          leading: CircleAvatar(
            child: Text(firstLetter),
          ),
          title: Text(room.buddyName),
          subtitle: Text(lastMessageText),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_fire_department, color: fireColor),
              SizedBox(width: (MediaQuery.sizeOf(context).width)*0.01),
              Text(streakLabel),
            ],
          ),
          onTap: () {
            openChatRoom(room);
          },
        );
      },
    );

    if (isLoading == true){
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