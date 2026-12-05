import 'package:flutter/material.dart';

class UserAvatar extends StatefulWidget {
  final String imageUrl;
  final IconData fallbackIcon;
  final double radius;

  const UserAvatar({
    super.key,
    required this.imageUrl,
    this.fallbackIcon = Icons.person_rounded,
    this.radius = 20,
  });

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  bool _hasError = false;

  @override
  void didUpdateWidget(covariant UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _hasError = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = widget.imageUrl.trim();
    final showImage = trimmed.isNotEmpty && !_hasError;

    return CircleAvatar(
      radius: widget.radius,
      backgroundImage: showImage ? NetworkImage(trimmed) : null,
      onBackgroundImageError: showImage
          ? (_, __) {
              if (mounted) setState(() => _hasError = true);
            }
          : null,
      child: showImage ? null : Icon(widget.fallbackIcon),
    );
  }
}