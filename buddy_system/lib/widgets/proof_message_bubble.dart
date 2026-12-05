import 'dart:io';
import 'package:flutter/material.dart';
import '../models/chat.dart';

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
    final bool isProof = message.proofStatus != ProofStatus.none;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: isMe ? Colors.deepOrange.shade50 : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isProof ? Colors.amber.shade600 : Colors.grey.shade300,
            width: isProof ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isProof) ...[
              // Task Category Tag
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${message.taskCategory ?? "Task"} • ${message.taskTitle ?? "Daily Goal"}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Photo Preview (Local file if captured, placeholder if dummy message)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: message.imagePath != null
                    ? Image.file(
                        File(message.imagePath!),
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        height: 140,
                        width: double.infinity,
                        color: Colors.grey.shade200,
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.image, size: 40, color: Colors.grey),
                            Text('Sample Buddy Proof Photo', style: TextStyle(color: Colors.grey)),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 8),
            ],

            Text(message.text, style: const TextStyle(fontSize: 14)),

            // Approval Status or Action Buttons
            if (isProof) ...[
              const Divider(height: 16),
              if (message.proofStatus == ProofStatus.pending && !isMe)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onReject,
                        icon: const Icon(Icons.close, size: 16, color: Colors.red),
                        label: const Text('Reject', style: TextStyle(color: Colors.red)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: onApprove,
                        icon: const Icon(Icons.check, size: 16),
                        label: const Text('Approve'),
                      ),
                    ),
                  ],
                )
              else
                _buildStatusBadge(message.proofStatus),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(ProofStatus status) {
    switch (status) {
      case ProofStatus.approved:
        return const Row(
          children: [
            Icon(Icons.verified, size: 16, color: Colors.green),
            SizedBox(width: 4),
            Text('Verified by Streakmate', style: TextStyle(color: Colors.green, fontWeight: FontWeight.w600, fontSize: 12)),
          ],
        );
      case ProofStatus.rejected:
        return const Row(
          children: [
            Icon(Icons.cancel, size: 16, color: Colors.red),
            SizedBox(width: 4),
            Text('Proof Rejected', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600, fontSize: 12)),
          ],
        );
      default:
        return const Row(
          children: [
            Icon(Icons.hourglass_top, size: 16, color: Colors.orange),
            SizedBox(width: 4),
            Text('Awaiting Buddy Approval', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.w600, fontSize: 12)),
          ],
        );
    }
  }
}