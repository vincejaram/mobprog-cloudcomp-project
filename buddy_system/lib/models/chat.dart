enum ProofStatus { none, pending, approved, rejected }

class UserTask {
  String taskId;
  String category; // 'Work', 'School', 'Physical Activity', 'Others'
  String title;
  bool isCompletedToday;

  UserTask({
    required this.taskId,
    required this.category,
    required this.title,
    this.isCompletedToday = false,
  });
}

class ChatMessage {
  String id;
  String senderId;
  String text;
  DateTime timestamp;
  String? imagePath;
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
  bool bothVerifiedToday;
  List<ChatMessage> messages;

  StreakChatRoom({
    required this.chatId,
    this.buddyUuid = 'user_buddy_1',
    required this.buddyName,
    required this.buddyHandle,
    required this.currentStreak,
    required this.bothVerifiedToday,
    required this.messages,
  });
}

// Dummy data for fallback/testing when backend has no chats yet
class DummyChatData {
  static String currentUserId = 'user_me';

  static List<UserTask> getDummyUserTasks() {
    return [
      UserTask(
        taskId: 't1',
        category: 'School',
        title: 'Finish Mobile Prog UI',
      ),
      UserTask(
        taskId: 't2',
        category: 'Physical Activity',
        title: '30-min Jogging',
      ),
      UserTask(
        taskId: 't3',
        category: 'Work',
        title: 'Review AWS Lambda Endpoints',
      ),
    ];
  }

  static List<StreakChatRoom> getDummyChats() {
    return [
      StreakChatRoom(
        chatId: 'chat_1',
        buddyUuid: 'user_buddy_1',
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
            taskId: 't_buddy_1',
            taskCategory: 'Physical Activity',
            taskTitle: '30-min Morning Run',
            proofStatus: ProofStatus.pending,
          ),
        ],
      ),
      StreakChatRoom(
        chatId: 'chat_2',
        buddyUuid: 'user_buddy_2',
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