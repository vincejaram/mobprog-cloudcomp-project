class SearchUserModel {
  final String uuid;
  final String username;
  final String firstName;
  final String lastName;
  final String bio;
  final String profilePicUrl;
  final bool showLoggedTasks;

  const SearchUserModel({
    required this.uuid,
    required this.username,
    required this.firstName,
    required this.lastName,
    required this.bio,
    required this.profilePicUrl,
    this.showLoggedTasks = true,
  });

  String get fullName {
    final combined = '$firstName $lastName'.trim();
    return combined.isNotEmpty ? combined : username;
  }

  factory SearchUserModel.fromJson(Map<String, dynamic> json) {
    final rawShowTasks = json['showLoggedTasks'];
    bool parsedShowTasks = true;
    if (rawShowTasks is bool) {
      parsedShowTasks = rawShowTasks;
    } else if (rawShowTasks != null) {
      parsedShowTasks = rawShowTasks.toString().toLowerCase() != 'false';
    }

    return SearchUserModel(
      uuid: json['uuid']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      firstName: json['firstName']?.toString() ?? '',
      lastName: json['lastName']?.toString() ?? '',
      bio: json['bio']?.toString() ?? '',
      profilePicUrl: json['profilePicUrl']?.toString() ?? '',
      showLoggedTasks: parsedShowTasks,
    );
  }
}