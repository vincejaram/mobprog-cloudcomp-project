enum AppNotificationType {
  chatMessage,
  streakAtRisk,
}

class AppNotification {
  final String id;
  final AppNotificationType type;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;
  final String? buddyUuid;
  final String? buddyName;
  final String? chatId;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.isRead = false,
    this.buddyUuid,
    this.buddyName,
    this.chatId,
  });

  AppNotification copyWith({
    bool? isRead,
  }) {
    return AppNotification(
      id: id,
      type: type,
      title: title,
      body: body,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
      buddyUuid: buddyUuid,
      buddyName: buddyName,
      chatId: chatId,
    );
  }
}