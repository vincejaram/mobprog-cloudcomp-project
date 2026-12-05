enum ProofStatus { none, pending, approved, rejected }

class ChatMessage {
  final String id;
  final String senderId;
  final String text;
  final DateTime timestamp;
  final String? imagePath;       // Local file path for dummy testing (later S3 URL)
  final String? taskCategory;    // e.g., 'School', 'Work', 'Physical Activity'
  final String? taskTitle;
  ProofStatus proofStatus;

  ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.timestamp,
    this.imagePath,
    this.taskCategory,
    this.taskTitle,
    this.proofStatus = ProofStatus.none,
  });
}

class StreakChatRoom {
  final String chatId;
  final String buddyName;
  final String buddyHandle;
  final int currentStreak;
  bool bothVerifiedToday;
  final List<ChatMessage> messages;

  StreakChatRoom({
    required this.chatId,
    required this.buddyName,
    required this.buddyHandle,
    required this.currentStreak,
    required this.bothVerifiedToday,
    required this.messages,
  });
}

// Dummy data for standalone testing
class DummyChatData {
  static const String currentUserId = 'user_me';

  static List<StreakChatRoom> getDummyChats() {
    return [
      StreakChatRoom(
        chatId: 'chat_1',
        buddyName: 'Vince Jaramilla',
        buddyHandle: '@vince_j',
        currentStreak: 12,
        bothVerifiedToday: false,
        messages: [
          ChatMessage(
            id: 'm1',
            senderId: 'user_buddy_1',
            text: 'Morning! Finished my 5km run, sending proof now.',
            timestamp: DateTime.now().subtract(const Duration(minutes: 15)),
          ),
          ChatMessage(
            id: 'm2',
            senderId: 'user_buddy_1',
            text: 'Completed morning jog!',
            timestamp: DateTime.now().subtract(const Duration(minutes: 14)),
            taskCategory: 'Physical Activity',
            taskTitle: '30-min Morning Run',
            proofStatus: ProofStatus.pending,
          ),
        ],
      ),
      StreakChatRoom(
        chatId: 'chat_2',
        buddyName: 'Matthew Reyes',
        buddyHandle: '@matthew_r',
        currentStreak: 5,
        bothVerifiedToday: true,
        messages: [
          ChatMessage(
            id: 'm3',
            senderId: 'user_me',
            text: 'AWS Lambda routes are finally working!',
            timestamp: DateTime.now().subtract(const Duration(hours: 2)),
          ),
        ],
      ),
    ];
  }
}