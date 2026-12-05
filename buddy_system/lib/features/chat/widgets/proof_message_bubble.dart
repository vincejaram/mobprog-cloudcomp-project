import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../models/chat.dart';

class ProofMessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMe;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const ProofMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onApprove,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    Alignment bubbleAlign = Alignment.centerLeft;
    Color bubbleColor = Colors.grey.shade200;

    if (isMe == true) {
      bubbleAlign = Alignment.centerRight;
      bubbleColor = Colors.orange.shade100;
    }

    Widget imageWidget;
    if (message.imagePath != null) {
      if (kIsWeb) {
        imageWidget = Image.network(
          message.imagePath!,
          height: 150,
          width: double.infinity,
          fit: BoxFit.cover,
        );
      } else {
        imageWidget = Image.file(
          File(message.imagePath!),
          height: 150,
          width: double.infinity,
          fit: BoxFit.cover,
        );
      }
    } else {
      imageWidget = Container(
        height: 120,
        width: double.infinity,
        color: Colors.grey.shade300,
        child: const Center(
          child: Text('Dummy Proof Image'),
        ),
      );
    }

    return Align(
      alignment: bubbleAlign,
      child: Container(
        margin: const EdgeInsets.all(8.0),
        padding: const EdgeInsets.all(12.0),
        width: 260,
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.proofStatus != ProofStatus.none)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${message.taskCategory} - ${message.taskTitle}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  imageWidget,
                  const SizedBox(height: 8),
                ],
              ),
            Text(message.text),
            if (message.proofStatus != ProofStatus.none)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(),
                  if (message.proofStatus == ProofStatus.pending && isMe == false)
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: onReject,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text(
                              'Reject',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: onApprove,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text(
                              'Approve',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (message.proofStatus == ProofStatus.approved)
                    const Text(
                      'Status: Approved!',
                      style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                    )
                  else if (message.proofStatus == ProofStatus.rejected)
                    const Text(
                      'Status: Rejected',
                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    )
                  else
                    const Text(
                      'Status: Waiting for buddy...',
                      style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}