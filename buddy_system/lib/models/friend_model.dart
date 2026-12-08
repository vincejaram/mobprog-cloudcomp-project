class FriendModel {
  final String userUuid;
  final String friendUuid;
  final String friendUsername;
  final String profilePicUrl;
  final String bio;
  final bool showLoggedTasks;
  final String status;
  final int streakCount;
  final String createdAt;

  const FriendModel({
    required this.userUuid,
    required this.friendUuid,
    required this.friendUsername,
    this.profilePicUrl = '',
    this.bio = '',
    this.showLoggedTasks = true,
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

    final rawShowTasks = json['showLoggedTasks'];
    bool parsedShowTasks = true;
    if (rawShowTasks is bool) {
      parsedShowTasks = rawShowTasks;
    } else if (rawShowTasks != null) {
      parsedShowTasks = rawShowTasks.toString().toLowerCase() != 'false';
    }

    return FriendModel(
      userUuid: json['userUuid']?.toString() ?? '',
      friendUuid: json['friendUuid']?.toString() ?? '',
      friendUsername: json['friendUsername']?.toString() ?? '',
      profilePicUrl: json['profilePicUrl']?.toString() ?? '',
      bio: json['bio']?.toString() ?? '',
      showLoggedTasks: parsedShowTasks,
      status: json['status']?.toString() ?? 'accepted',
      streakCount: parsedStreak,
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}