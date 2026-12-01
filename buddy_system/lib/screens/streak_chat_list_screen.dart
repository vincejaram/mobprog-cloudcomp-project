import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/chat.dart';
import 'streak_chat_screen.dart';

class StreakChatListScreen extends StatefulWidget {
  final CameraDescription camera;

  const StreakChatListScreen({super.key, required this.camera});

  @override
  State<StreakChatListScreen> createState() => _StreakChatListScreenState();
}

class _StreakChatListScreenState extends State<StreakChatListScreen> {
  List<StreakChatRoom> chatList = DummyChatData.getDummyChats();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Streak Chats')),
      body: ListView.builder(
        itemCount: chatList.length,
        itemBuilder: (context, index) {
          StreakChatRoom room = chatList[index];
          String lastMessageText = 'No messages yet';

          if (room.messages.isNotEmpty) {
            lastMessageText = room.messages.last.text;
          }

          Color fireColor = Colors.grey;
          if (room.bothVerifiedToday == true) {
            fireColor = Colors.deepOrange;
          }

          return ListTile(
            leading: CircleAvatar(
              child: Text(room.buddyName[0]),
            ),
            title: Text(room.buddyName),
            subtitle: Text(lastMessageText),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_fire_department, color: fireColor),
                Text(room.currentStreak.toString()),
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

              setState(() {});
            },
          );
        },
      ),
    );
  }
}