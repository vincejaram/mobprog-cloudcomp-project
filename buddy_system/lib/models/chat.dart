// Types of proof status in chat bubble
enum ProofStatus { none, pending, approved, rejected }

class UserTask {
  String taskId;
  String category; // 'Work', 'School', 'Physical Activity', 'Others'
  String title;
  bool isCompletedToday;
  final int? timerMinutes;

  UserTask({
    required this.taskId,
    required this.category,
    required this.title,
    this.isCompletedToday = false,
    this.timerMinutes,
  });
}

class ChatMessage {
  String id;
  String senderId;
  String text;
  DateTime timestamp;
  // Local file path or web blob URL of picture
  String? imagePath;
  // S3 key once uploaded to AWS
  String? proofImageKey;
  String? taskId;
  String? taskCategory;
  String? taskTitle;
  ProofStatus proofStatus;

  ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.timestamp,
    this.imagePath,
    this.proofImageKey,
    this.taskId,
    this.taskCategory,
    this.taskTitle,
    this.proofStatus = ProofStatus.none,
  });
}

class StreakChatRoom {
  String chatId;
  String buddyUuid;
  String buddyName;
  String buddyHandle;
  int currentStreak;
  // True when both buddies verified for the day
  bool bothVerifiedToday;
  List<ChatMessage> messages;

  StreakChatRoom({
    required this.chatId,
    required this.buddyUuid,
    required this.buddyName,
    required this.buddyHandle,
    required this.currentStreak,
    required this.bothVerifiedToday,
    required this.messages,
  });
}