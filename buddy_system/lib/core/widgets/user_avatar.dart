import 'package:flutter/material.dart';

class UserAvatar extends StatefulWidget {
  final String imageUrl;
  final String? seed;
  final IconData fallbackIcon;
  final double radius;

  const UserAvatar({
    super.key,
    required this.imageUrl,
    this.seed,
    this.fallbackIcon = Icons.person_rounded,
    this.radius = 20,
  });

  static String buildDiceBearUrl(String rawSeed) {
    var cleanSeed = rawSeed.trim();
    if (cleanSeed.isEmpty) {
      cleanSeed = 'buddy_default';
    }
    return 'https://api.dicebear.com/9.x/thumbs/png?seed=${Uri.encodeComponent(cleanSeed)}';
  }

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  bool _hasError = false;

  @override
  void didUpdateWidget(covariant UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl || oldWidget.seed != widget.seed) {
      _hasError = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // use uploaded imageUrl kung meron, else DiceBear url gamit seed
    var resolvedUrl = widget.imageUrl.trim();
    if (resolvedUrl.isEmpty && widget.seed != null && widget.seed!.trim().isNotEmpty) {
      resolvedUrl = UserAvatar.buildDiceBearUrl(widget.seed!);
    }

    final showImage = resolvedUrl.isNotEmpty && !_hasError;

    return CircleAvatar(
      radius: widget.radius,
      backgroundImage: showImage ? NetworkImage(resolvedUrl) : null,
      onBackgroundImageError: showImage
          ? (_, __) {
              if (mounted) setState(() => _hasError = true);
            }
          : null,
      child: showImage ? null : Icon(widget.fallbackIcon),
    );
  }
}