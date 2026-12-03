class FriendModel {
  final String userUuid;
  final String friendUuid;
  final String friendUsername;
  final String profilePicUrl;
  final String status;
  final int streakCount;
  final String createdAt;

  const FriendModel({
    required this.userUuid,
    required this.friendUuid,
    required this.friendUsername,
    this.profilePicUrl = '',
    required this.status,
    required this.streakCount,
    required this.createdAt,
  });

  factory FriendModel.fromJson(Map<String, dynamic> json) {
    final rawStreak = json['streakCount'];
    int parsedStreak = 0;
    if (rawStreak is int) {
      parsedStreak = rawStreak;
    } else if (rawStreak != null) {
      parsedStreak = int.tryParse(rawStreak.toString()) ?? 0;
    }

    return FriendModel(
      userUuid: json['userUuid']?.toString() ?? '',
      friendUuid: json['friendUuid']?.toString() ?? '',
      friendUsername: json['friendUsername']?.toString() ?? '',
      profilePicUrl: json['profilePicUrl']?.toString() ?? '',
      status: json['status']?.toString() ?? 'accepted',
      streakCount: parsedStreak,
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}