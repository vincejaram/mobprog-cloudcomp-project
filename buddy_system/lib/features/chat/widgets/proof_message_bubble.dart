import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../models/chat.dart';

class ProofMessageBubble extends StatelessWidget {
  final ChatMessage message;
  //true pag me nag-send para right-aligned n orange yung bubble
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
    //default left-aligned grey bubble para sa buddy
    Alignment bubbleAlign = Alignment.centerLeft;
    Color bubbleColor = Colors.grey.shade200;

    if (isMe == true) {
      bubbleAlign = Alignment.centerRight;
      bubbleColor = Colors.orange.shade100;
    }

    //fallback box pag dummy proof lang at wala pang actual imagePath
    Widget imageWidget = Container(
      height: (MediaQuery.sizeOf(context).height)*0.15,
      width: double.infinity,
      color: Colors.grey.shade300,
      child: Center(
        child: Text('Dummy Proof Image'),
      ),
    );

    if (message.imagePath != null){
      //pag web blob url Image.network gamit, pag mobile Image.file
      if (kIsWeb == true) {
        imageWidget = Image.network(
          message.imagePath!,
          height: (MediaQuery.sizeOf(context).height)*0.18,
          width: double.infinity,
          fit: BoxFit.cover,
        );
      } else {
        imageWidget = Image.file(
          File(message.imagePath!),
          height: (MediaQuery.sizeOf(context).height)*0.18,
          width: double.infinity,
          fit: BoxFit.cover,
        );
      }
    }

    //show lang task category/title + image pag proof message (not normal text)
    Widget proofHeaderWidget = SizedBox.shrink();
    if (message.proofStatus != ProofStatus.none) {
      proofHeaderWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${message.taskCategory} - ${message.taskTitle}',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          SizedBox(height: (MediaQuery.sizeOf(context).height)*0.01),
          imageWidget,
          SizedBox(height: (MediaQuery.sizeOf(context).height)*0.01),
        ],
      );
    }

    Widget statusSectionWidget = SizedBox.shrink();
    if (message.proofStatus != ProofStatus.none){
      Widget statusActionWidget = Text(
        'Status: Waiting for buddy...',
        style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold),
      );

      //nag-fi-freeze dati kasi double.infinity yung width sa theme so wrapped ng Expanded + minimumSize 0 to fix
      if (message.proofStatus == ProofStatus.pending && isMe == false) {
        statusActionWidget = Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: () {
                  if (onReject != null) {
                    onReject!();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  minimumSize: Size(0, 38),
                  padding: EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  'Reject',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
            SizedBox(width: (MediaQuery.sizeOf(context).width)*0.02),
            Expanded(
              child: ElevatedButton(
                onPressed: () {
                  if (onApprove != null){
                    onApprove!();
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  minimumSize: Size(0, 38),
                  padding: EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  'Approve',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ],
        );
      } else if (message.proofStatus == ProofStatus.approved) {
        statusActionWidget = Text(
          'Status: Approved!',
          style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
        );
      } else if (message.proofStatus == ProofStatus.rejected){
        statusActionWidget = Text(
          'Status: Rejected',
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        );
      }

      statusSectionWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(),
          statusActionWidget,
        ],
      );
    }

    return Align(
      alignment: bubbleAlign,
      child: Container(
        margin: EdgeInsets.all(8.0),
        padding: EdgeInsets.all(12.0),
        width: 260,
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            proofHeaderWidget,
            Text(message.text),
            statusSectionWidget,
          ],
        ),
      ),
    );
  }
}