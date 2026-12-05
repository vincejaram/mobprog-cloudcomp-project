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
  String? taskCategory;
  String? taskTitle;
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
  String chatId;
  String buddyName;
  String buddyHandle;
  int currentStreak;
  bool bothVerifiedToday;
  List<ChatMessage> messages;

  StreakChatRoom({
    required this.chatId,
    required this.buddyName,
    required this.buddyHandle,
    required this.currentStreak,
    required this.bothVerifiedToday,
    required this.messages,
  });
}

// Dummy data for testing
class DummyChatData {
  static String currentUserId = 'user_me';

  // Dummy tasks that the user already set for their daily schedule
  static List<UserTask> getDummyUserTasks() {
    List<UserTask> tasks = [];

    tasks.add(UserTask(
      taskId: 't1',
      category: 'School',
      title: 'Finish Mobile Prog UI',
    ));

    tasks.add(UserTask(
      taskId: 't2',
      category: 'Physical Activity',
      title: '30-min Jogging',
    ));

    tasks.add(UserTask(
      taskId: 't3',
      category: 'Work',
      title: 'Review AWS Lambda Endpoints',
    ));

    return tasks;
  }

  static List<StreakChatRoom> getDummyChats() {
    List<StreakChatRoom> dummyList = [];

    StreakChatRoom chat1 = StreakChatRoom(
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
          timestamp: DateTime.now().subtract(Duration(minutes: 15)),
        ),
        ChatMessage(
          id: 'm2',
          senderId: 'user_buddy_1',
          text: 'Completed morning jog!',
          timestamp: DateTime.now().subtract(Duration(minutes: 14)),
          taskCategory: 'Physical Activity',
          taskTitle: '30-min Morning Run',
          proofStatus: ProofStatus.pending,
        ),
      ],
    );

    StreakChatRoom chat2 = StreakChatRoom(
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
          timestamp: DateTime.now().subtract(Duration(hours: 2)),
        ),
      ],
    );

    dummyList.add(chat1);
    dummyList.add(chat2);

    return dummyList;
  }
}