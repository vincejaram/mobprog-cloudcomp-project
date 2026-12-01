import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/chat.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/proof_message_bubble.dart';
import '../widgets/streak_chat_header.dart';
import 'take_picture_screen.dart';

class StreakChatScreen extends StatefulWidget {
  final StreakChatRoom chatRoom;
  final CameraDescription camera;

  const StreakChatScreen({
    super.key,
    required this.chatRoom,
    required this.camera,
  });

  @override
  State<StreakChatScreen> createState() => _StreakChatScreenState();
}

class _StreakChatScreenState extends State<StreakChatScreen> {
  // Loaded from dummy tasks for now; later passed from the user's daily task list
  List<UserTask> myDailyTasks = DummyChatData.getDummyUserTasks();

  void sendText(String text) {
    setState(() {
      ChatMessage newMsg = ChatMessage(
        id: DateTime.now().toString(),
        senderId: DummyChatData.currentUserId,
        text: text,
        timestamp: DateTime.now(),
      );
      widget.chatRoom.messages.add(newMsg);
    });
  }

  Future<void> takeProofPicture(UserTask selectedTask) async {
    final resultPath = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TakePictureScreen(camera: widget.camera),
      ),
    );

    if (resultPath != null) {
      setState(() {
        selectedTask.isCompletedToday = true;

        ChatMessage proofMsg = ChatMessage(
          id: DateTime.now().toString(),
          senderId: DummyChatData.currentUserId,
          text: 'Here is my proof for ${selectedTask.title}',
          timestamp: DateTime.now(),
          imagePath: resultPath,
          taskCategory: selectedTask.category,
          taskTitle: selectedTask.title,
          proofStatus: ProofStatus.pending,
        );
        widget.chatRoom.messages.add(proofMsg);
      });
    }
  }

  void handleApproval(ChatMessage msg, bool isApproved) {
    setState(() {
      if (isApproved == true) {
        msg.proofStatus = ProofStatus.approved;
        widget.chatRoom.bothVerifiedToday = true;
        widget.chatRoom.currentStreak = widget.chatRoom.currentStreak + 1;
      } else {
        msg.proofStatus = ProofStatus.rejected;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: StreakChatHeader(
        chatRoom: widget.chatRoom,
        onNudgePressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Nudged ${widget.chatRoom.buddyName}!')),
          );
        },
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              itemCount: widget.chatRoom.messages.length,
              itemBuilder: (context, index) {
                ChatMessage currentMsg = widget.chatRoom.messages[index];
                bool isMe = false;

                if (currentMsg.senderId == DummyChatData.currentUserId) {
                  isMe = true;
                }

                return ProofMessageBubble(
                  message: currentMsg,
                  isMe: isMe,
                  onApprove: () {
                    handleApproval(currentMsg, true);
                  },
                  onReject: () {
                    handleApproval(currentMsg, false);
                  },
                );
              },
            ),
          ),
          ChatInputBar(
            userTasks: myDailyTasks,
            onSendText: sendText,
            onCameraProofTap: takeProofPicture,
          ),
        ],
      ),
    );
  }
}