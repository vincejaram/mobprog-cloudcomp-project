
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class BuddyNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
      web: WebInitializationSettings(),
    );

    await _notifications.initialize(settings: settings);
  }

  static Future<void> requestPermission() async {
    final web = _notifications.resolvePlatformSpecificImplementation<
        WebFlutterLocalNotificationsPlugin>();

    if (web != null) {
      await web.requestNotificationsPermission();
      return;
    }

    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static Future<void> showNotification({
    required String title,
    required String message,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'buddy_system_notifications',
        'Buddy System Notifications',
        channelDescription: 'Task and activity notifications',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    await _notifications.show(
      id: DateTime.now().millisecondsSinceEpoch.remainder(2147483647),
      title: title,
      body: message,
      notificationDetails: details,
    );
  }
}
