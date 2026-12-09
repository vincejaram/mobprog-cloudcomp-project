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

  static const String _s3BucketBaseUrl =
      'https://buddysystem-proofs.s3.ap-southeast-2.amazonaws.com';

  const ProofMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onApprove,
    this.onReject,
  });

  String _formatBubbleTime(DateTime dt) {
    final local = dt.toLocal();
    int hour12 = local.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final mins = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$mins$period';
  }

  String? _resolveNetworkImageUrl() {
    if (message.imagePath != null &&
        message.imagePath!.isNotEmpty &&
        (kIsWeb || message.imagePath!.startsWith('http'))) {
      return message.imagePath!;
    }
    final key = message.proofImageKey;
    if (key != null && key.isNotEmpty) {
      if (key.startsWith('http://') || key.startsWith('https://')) {
        return key;
      }
      final cleanKey = key.startsWith('/') ? key.substring(1) : key;
      return '$_s3BucketBaseUrl/$cleanKey';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    //default left-aligned grey bubble para sa buddy
    Alignment bubbleAlign = Alignment.centerLeft;
    Color bubbleColor = Colors.grey.shade200;

    if (isMe == true) {
      bubbleAlign = Alignment.centerRight;
      bubbleColor = Colors.orange.shade100;
    }

    Widget? imageWidget;
    final networkUrl = _resolveNetworkImageUrl();

    if (networkUrl != null) {
      imageWidget = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          networkUrl,
          height: (MediaQuery.sizeOf(context).height) * 0.18,
          width: double.infinity,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Container(
              height: (MediaQuery.sizeOf(context).height) * 0.18,
              width: double.infinity,
              color: Colors.black.withValues(alpha: 0.05),
              child: const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          },
          errorBuilder: (_, _, _) => _buildStoredProofBadge(
            icon: Icons.broken_image_outlined,
            label: 'Proof photo unavailable',
          ),
        ),
      );
    } else if (!kIsWeb &&
        message.imagePath != null &&
        message.imagePath!.isNotEmpty) {
      imageWidget = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(message.imagePath!),
          height: (MediaQuery.sizeOf(context).height) * 0.18,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _buildStoredProofBadge(
            icon: Icons.photo_library_outlined,
            label: 'Photo proof submitted',
          ),
        ),
      );
    } else if (message.text.contains('Focus Timer')) {
      imageWidget = _buildStoredProofBadge(
        icon: Icons.timer_outlined,
        label: 'Focus Timer proof',
      );
    }

    //show lang task category/title + image pag proof message (not normal text)
    Widget proofHeaderWidget = const SizedBox.shrink();
    if (message.proofStatus != ProofStatus.none) {
      final categoryLabel = message.taskCategory ?? 'Task';
      final titleLabel = message.taskTitle ?? '';
      proofHeaderWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (titleLabel.isNotEmpty)
            Text(
              '$categoryLabel -$titleLabel',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
          if (imageWidget != null) ...[
            SizedBox(height: (MediaQuery.sizeOf(context).height) * 0.01),
            imageWidget,
          ],
          SizedBox(height: (MediaQuery.sizeOf(context).height) * 0.01),
        ],
      );
    }

    Widget statusSectionWidget = const SizedBox.shrink();
    if (message.proofStatus != ProofStatus.none) {
      Widget statusActionWidget = const Text(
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
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text(
                  'Reject',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
            SizedBox(width: (MediaQuery.sizeOf(context).width) * 0.02),
            Expanded(
              child: ElevatedButton(
                onPressed: () {
                  if (onApprove != null) {
                    onApprove!();
                  }
                },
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
        );
      } else if (message.proofStatus == ProofStatus.approved) {
        statusActionWidget = const Text(
          'Status: Approved!',
          style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
        );
      } else if (message.proofStatus == ProofStatus.rejected) {
        statusActionWidget = const Text(
          'Status: Rejected',
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        );
      }

      statusSectionWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          statusActionWidget,
        ],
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
            proofHeaderWidget,
            Text(message.text),
            statusSectionWidget,
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                _formatBubbleTime(message.timestamp),
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoredProofBadge({
    required IconData icon,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.deepOrange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}