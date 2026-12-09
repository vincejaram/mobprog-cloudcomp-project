//types ng proof status sa chat bubble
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
  //local file path or web blob url of pic
  String? imagePath;
  //s3 key pag na-upload na sa aws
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
  //true pag nag-verify both for the day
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

//ERASE PAG DONE NA TESTING!!! dummy data muna pang-test pag wala pang laman yung backend
class DummyChatData {
  static String currentUserId = 'user_me';

  //sample tasks for camera proof picker
  static List<UserTask> getDummyUserTasks() {
    List<UserTask> tasks = [];
    tasks.add(
      UserTask(
        taskId: 't1',
        category: 'School',
        title: 'Finish Mobile Prog UI',
      ),
    );
    tasks.add(
      UserTask(
        taskId: 't2',
        category: 'Physical Activity',
        title: '30-min Jogging',
      ),
    );
    tasks.add(
      UserTask(
        taskId: 't3',
        category: 'Work',
        title: 'Review AWS Lambda Endpoints',
      ),
    );
    return tasks;
  }

  //sample chat rooms pang-test ng approve/reject at normal chat
  static List<StreakChatRoom> getDummyChats() {
    List<ChatMessage> vinceMessages = [];
    vinceMessages.add(
      ChatMessage(
        id: 'm1',
        senderId: 'user_buddy_1',
        text: 'Morning! Finished my 5km run, sending proof now.',
        timestamp: DateTime.now().subtract(Duration(minutes: 15)),
      ),
    );
    vinceMessages.add(
      ChatMessage(
        id: 'm2',
        senderId: 'user_buddy_1',
        text: 'Completed morning jog!',
        timestamp: DateTime.now().subtract(Duration(minutes: 14)),
        taskId: 't_buddy_1',
        taskCategory: 'Physical Activity',
        taskTitle: '30-min Morning Run',
        proofStatus: ProofStatus.pending,
      ),
    );

    List<ChatMessage> matthewMessages = [];
    matthewMessages.add(
      ChatMessage(
        id: 'm3',
        senderId: 'user_me',
        text: 'AWS Lambda routes are finally working!',
        timestamp: DateTime.now().subtract(Duration(hours: 2)),
      ),
    );

    List<StreakChatRoom> dummyRooms = [];
    dummyRooms.add(
      StreakChatRoom(
        chatId: 'chat_1',
        buddyUuid: 'user_buddy_1',
        buddyName: 'Sample User',
        buddyHandle: '@sample_user',
        currentStreak: 12,
        bothVerifiedToday: false,
        messages: vinceMessages,
      ),
    );
    dummyRooms.add(
      StreakChatRoom(
        chatId: 'chat_2',
        buddyUuid: 'user_buddy_2',
        buddyName: 'User Sample',
        buddyHandle: '@user_sample',
        currentStreak: 5,
        bothVerifiedToday: true,
        messages: matthewMessages,
      ),
    );

    return dummyRooms;
  }
}