import 'package:flutter/material.dart';
import '../../../models/chat.dart';

class ChatInputBar extends StatefulWidget {
  final List<UserTask> userTasks;
  final Function(String text) onSendText;
  final Function(UserTask selectedTask) onCameraProofTap;

  const ChatInputBar({
    super.key,
    required this.userTasks,
    required this.onSendText,
    required this.onCameraProofTap,
  });

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController textController = TextEditingController();

  @override
  void dispose() {
    textController.dispose();
    super.dispose();
  }

  void openTaskPickerDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Select Daily Task for Proof'),
          content: SizedBox(
            width: double.maxFinite,
            child: widget.userTasks.isEmpty
                ? const Text(
                    'No daily tasks set yet. Add tasks in your dashboard first!',
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.userTasks.length,
                    itemBuilder: (context, index) {
                      final UserTask task = widget.userTasks[index];

                      return ListTile(
                        leading: const Icon(
                          Icons.check_circle_outline,
                          color: Colors.deepOrange,
                        ),
                        title: Text(task.title),
                        subtitle: Text(task.category),
                        onTap: () {
                          Navigator.pop(context);
                          widget.onCameraProofTap(task);
                        },
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8.0),
      color: Colors.white,
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.camera_alt, color: Colors.deepOrange),
            onPressed: openTaskPickerDialog,
          ),
          Expanded(
            child: TextField(
              controller: textController,
              decoration: const InputDecoration(
                hintText: 'Type a message...',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.send, color: Colors.deepOrange),
            onPressed: () {
              if (textController.text.isNotEmpty) {
                widget.onSendText(textController.text);
                textController.clear();
              }
            },
          ),
        ],
      ),
    );
  }
}