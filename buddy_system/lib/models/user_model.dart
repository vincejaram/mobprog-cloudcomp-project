class UserModel {
  static const String hideTasksMarker = '[hide_tasks]';

  final String uuid;
  final String username;
  final String email;
  final String firstName;
  final String lastName;
  final String createdDate;
  final String bio;
  final String profilePicUrl;
  final bool showLoggedTasks;
  final int highestStreak;

  const UserModel({
    required this.uuid,
    required this.username,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.createdDate,
    this.bio = '',
    this.profilePicUrl = '',
    this.showLoggedTasks = true,
    this.highestStreak = 0,
  });

  String get cleanBio => bio.replaceAll(hideTasksMarker, '').trim();
  bool get effectiveShowLoggedTasks =>
      showLoggedTasks && !bio.contains(hideTasksMarker);

  String get fullName => '$firstName $lastName'.trim();

  String get initials {
    final f = firstName.isNotEmpty ? firstName[0] : '';
    final l = lastName.isNotEmpty ? lastName[0] : '';
    final combined = '$f$l'.toUpperCase();
    return combined.isNotEmpty
        ? combined
        : (username.isNotEmpty ? username[0].toUpperCase() : 'B');
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final rawBio = json['bio']?.toString() ?? '';
    final rawShowTasks = json['showLoggedTasks'];
    bool parsedShowTasks = !rawBio.contains(hideTasksMarker);
    if (rawShowTasks is bool) {
      parsedShowTasks = rawShowTasks && !rawBio.contains(hideTasksMarker);
    } else if (rawShowTasks != null) {
      parsedShowTasks = rawShowTasks.toString().toLowerCase() != 'false' &&
          !rawBio.contains(hideTasksMarker);
    }

    final rawHighest = json['highestStreak'] ?? json['bestStreak'] ?? json['streakCount'];
    int parsedHighest = 0;
    if (rawHighest is int) {
      parsedHighest = rawHighest;
    } else if (rawHighest != null) {
      parsedHighest = int.tryParse(rawHighest.toString()) ?? 0;
    }

    return UserModel(
      uuid: json['uuid']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      firstName: json['firstName']?.toString() ?? '',
      lastName: json['lastName']?.toString() ?? '',
      createdDate: json['createdDate']?.toString() ?? '',
      bio: rawBio,
      profilePicUrl: json['profilePicUrl']?.toString() ?? '',
      showLoggedTasks: parsedShowTasks,
      highestStreak: parsedHighest,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uuid': uuid,
      'username': username,
      'email': email,
      'firstName': firstName,
      'lastName': lastName,
      'createdDate': createdDate,
      'bio': bio,
      'profilePicUrl': profilePicUrl,
      'showLoggedTasks': showLoggedTasks,
      'highestStreak': highestStreak,
    };
  }

  UserModel copyWith({
    String? uuid,
    String? username,
    String? email,
    String? firstName,
    String? lastName,
    String? createdDate,
    String? bio,
    String? profilePicUrl,
    bool? showLoggedTasks,
    int? highestStreak,
  }) {
    return UserModel(
      uuid: uuid ?? this.uuid,
      username: username ?? this.username,
      email: email ?? this.email,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      createdDate: createdDate ?? this.createdDate,
      bio: bio ?? this.bio,
      profilePicUrl: profilePicUrl ?? this.profilePicUrl,
      showLoggedTasks: showLoggedTasks ?? this.showLoggedTasks,
      highestStreak: highestStreak ?? this.highestStreak,
    );
  }
}