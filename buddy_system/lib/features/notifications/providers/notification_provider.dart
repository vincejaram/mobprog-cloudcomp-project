import 'dart:async';

import 'package:buddy_system/features/notifications/services/fcm_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../models/app_notification.dart';
import '../../proof/services/streak_proof_service.dart';
import '../../friends/services/api_friends_service.dart';
import '../services/local_notification_service.dart';

class NotificationProvider extends ChangeNotifier {
  final StreakProofService _streakProofService;
  final ApiFriendsService _friendsService;
  final LocalNotificationService _localNotifications;

  NotificationProvider({
    StreakProofService? streakProofService,
    ApiFriendsService? friendsService,
    LocalNotificationService? localNotifications,
  })  : _streakProofService = streakProofService ?? StreakProofService(),
        _friendsService = friendsService ?? ApiFriendsService(),
        _localNotifications =
            localNotifications ?? LocalNotificationService.instance;

  final List<AppNotification> _notifications = [];
  bool _isChecking = false;
  Timer? _pollingTimer;
  String? _activeUserUuid;

  List<AppNotification> get notifications => List.unmodifiable(_notifications);

  int get unreadCount => _notifications.where((n) => !n.isRead).length;

  bool get isChecking => _isChecking;

  static const String _alertsEnabledPrefKey = 'notif_alerts_enabled';
  static const int _maxStoredNotifications = 50;

  bool _alertsEnabled = true;
  bool get alertsEnabled => _alertsEnabled;

  void startPolling(String userUuid) {
    if (userUuid.isEmpty) return;
    _activeUserUuid = userUuid;
    if (!_alertsEnabled) return;

    if (_pollingTimer != null && _pollingTimer!.isActive) return;

    checkForUpdates(userUuid, silent: false);

    _pollingTimer = Timer.periodic(
      const Duration(seconds: 25),
      (_) => checkForUpdates(userUuid, silent: true),
    );
  }

  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _activeUserUuid = null;
  }

  Future<void> clearOnLogout() async {
    stopPolling();
    _notifications.clear();
    await _localNotifications.cancelAll();
    notifyListeners();
  }

  void markAsRead(String notificationId) {
    final index = _notifications.indexWhere((n) => n.id == notificationId);
    if (index != -1 && !_notifications[index].isRead) {
      _notifications[index] = _notifications[index].copyWith(isRead: true);
      notifyListeners();
    }
  }

  void markAllAsRead() {
    bool changed = false;
    for (int i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        _notifications[i] = _notifications[i].copyWith(isRead: true);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Future<void> checkForUpdates(String userUuid, {bool silent = false}) async {
    if (userUuid.isEmpty || _isChecking) return;
    _isChecking = true;
    if (!silent) notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      await Future.wait([
        _checkStreakRisk(userUuid, prefs),
        _checkIncomingChats(userUuid, prefs),
      ]);
    } catch (e) {
      debugPrint('Notification check note: $e');
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  Future<void> _checkStreakRisk(
    String userUuid,
    SharedPreferences prefs,
  ) async {
    final streak = await _streakProofService.fetchStreak(userUuid);
    if (streak.currentStreak <= 0 || streak.lastCompletedDate == null) return;

    final lastDate = DateTime.tryParse(streak.lastCompletedDate!);
    if (lastDate == null) return;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime(lastDate.year, lastDate.month, lastDate.day);
    final daysSinceLast = today.difference(last).inDays;

    // Schedule 8:00 PM reminder when today's task is still pending
    if (daysSinceLast >= 1) {
      await _localNotifications.scheduleDailyStreakReminder(
        currentStreak: streak.currentStreak,
      );
    }

    // Flag streak at risk if yesterday wasn't completed yet or 2 days ago
    if (daysSinceLast == 1 || daysSinceLast == 2) {
      final todayKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final reminderPrefKey = 'notif_streak_risk_${userUuid}_$todayKey';

      if (prefs.getBool(reminderPrefKey) == true) return;
      await prefs.setBool(reminderPrefKey, true);

      final title = daysSinceLast == 2
          ? 'Freeze needed to save your ${streak.currentStreak}-day streak!'
          : 'Streak at risk (${streak.currentStreak} days)!';
      final body = daysSinceLast == 2
          ? 'You missed yesterday. Apply a Streak Freeze now before your streak resets!'
          : 'Complete a task and get buddy approval today to keep your ${streak.currentStreak}-day streak alive.';

      final notif = AppNotification(
        id: 'streak_risk_$todayKey',
        type: AppNotificationType.streakAtRisk,
        title: title,
        body: body,
        createdAt: DateTime.now(),
      );

      _insertOrCap(notif);
      await _localNotifications.showNotification(
        id: notif.id.hashCode,
        title: notif.title,
        body: notif.body,
        payload: 'streak_risk',
      );
    }
  }

  Future<void> _checkIncomingChats(
    String userUuid,
    SharedPreferences prefs,
  ) async {
    final friends = await _friendsService.getFriends(
      userUuid: userUuid,
      status: 'accepted',
    );

    for (final friend in friends) {
      final messages = await _streakProofService.fetchStreakMessages(
        userUuid: userUuid,
        buddyUuid: friend.friendUuid,
        limit: 5,
      );

      final incoming = messages.where((m) => m.senderId != userUuid).toList();
      if (incoming.isEmpty) continue;

      final latest = incoming.last;
      final chatId = StreakProofService.buildPairChatId(
        userUuid,
        friend.friendUuid,
      );
      final seenKey = 'notif_last_msg_${userUuid}_$chatId';
      final lastSeenId = prefs.getString(seenKey);

      if (lastSeenId == latest.id) continue;
      await prefs.setString(seenKey, latest.id);

      final buddyName = friend.friendUsername.isNotEmpty
          ? friend.friendUsername
          : 'Your buddy';

      final existingIndex = _notifications.indexWhere(
        (n) =>
            n.type == AppNotificationType.chatMessage &&
            n.buddyUuid == friend.friendUuid &&
            !n.isRead,
      );

      final notif = AppNotification(
        id: 'chat_${friend.friendUuid}',
        type: AppNotificationType.chatMessage,
        title: 'New message from $buddyName',
        body: latest.text,
        createdAt: latest.timestamp,
        buddyUuid: friend.friendUuid,
        buddyName: buddyName,
        chatId: chatId,
      );

      if (existingIndex != -1) {
        _notifications.removeAt(existingIndex);
      }
      _insertOrCap(notif);

      await _localNotifications.showNotification(
        id: notif.id.hashCode,
        title: notif.title,
        body: notif.body,
        payload: 'chat:$chatId',
      );
    }
  }

  Future<void> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _alertsEnabled = prefs.getBool(_alertsEnabledPrefKey) ?? true;
    notifyListeners();
  }

  Future<bool> setAlertsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();

    if (enabled) {
      //enable pa rin local/polling alerts kahit walang FCM token since nagiging error sa web nung early testing
      await FcmService.instance
          .requestPermissionAndGetToken()
          .catchError((_) => null);
      await _localNotifications.requestPermissions();

      _alertsEnabled = true;
      await prefs.setBool(_alertsEnabledPrefKey, true);
      if (_activeUserUuid != null && _activeUserUuid!.isNotEmpty) {
        startPolling(_activeUserUuid!);
      }
      notifyListeners();
      return true;
    } else {
      _alertsEnabled = false;
      await prefs.setBool(_alertsEnabledPrefKey, false);
      _pollingTimer?.cancel();
      _pollingTimer = null;
      await _localNotifications.cancelAll();
      notifyListeners();
      return true;
    }
  }

  /// DUMMY DATA
  Future<void> simulateDemoNotifications({
    String buddyName = 'Buddy',
    String buddyUuid = 'user_buddy_1',
    int streakDays = 5,
  }) async {
    final chatNotif = AppNotification(
      id: 'demo_chat_${DateTime.now().millisecondsSinceEpoch}',
      type: AppNotificationType.chatMessage,
      title: 'New message from $buddyName',
      body: 'Hey! Just uploaded my task proof. Can you approve it?',
      createdAt: DateTime.now(),
      buddyUuid: buddyUuid,
      buddyName: buddyName,
      chatId: 'chat_1',
    );

    final streakNotif = AppNotification(
      id: 'demo_streak_${DateTime.now().millisecondsSinceEpoch + 1}',
      type: AppNotificationType.streakAtRisk,
      title: 'Streak at risk ($streakDays days)!',
      body:
          'You haven\'t completed today\'s task yet. Submit proof or use a Streak Freeze soon!',
      createdAt: DateTime.now(),
    );

    _notifications.insertAll(0, [streakNotif, chatNotif]);
    notifyListeners();

    if (!_alertsEnabled) return;

    await _localNotifications.requestPermissions();

    await _localNotifications.showNotification(
      id: chatNotif.id.hashCode,
      title: chatNotif.title,
      body: chatNotif.body,
      payload: 'chat:${chatNotif.chatId}',
    );

    await _localNotifications.showNotification(
      id: streakNotif.id.hashCode,
      title: streakNotif.title,
      body: streakNotif.body,
      payload: 'streak_risk',
    );
  }

  void removeNotification(String notificationId) {
    _notifications.removeWhere((n) => n.id == notificationId);
    notifyListeners();
  }

  void clearRead() {
    _notifications.removeWhere((n) => n.isRead);
    notifyListeners();
  }

  void _insertOrCap(AppNotification notif) {
    _notifications.insert(0, notif);
    if (_notifications.length > _maxStoredNotifications) {
      _notifications.removeRange(
        _maxStoredNotifications,
        _notifications.length,
      );
    }
  }

  void handleIncomingFcmMessage(RemoteMessage message) {
    final title =
        message.notification?.title ?? message.data['title'] ?? 'BuddySystem';
    final body = message.notification?.body ?? message.data['body'] ?? '';
    final rawType = message.data['type'] ?? '';

    final type = rawType == 'streak_risk'
        ? AppNotificationType.streakAtRisk
        : AppNotificationType.chatMessage;

    _insertOrCap(
      AppNotification(
        id: message.messageId ??
            'fcm_${DateTime.now().millisecondsSinceEpoch}',
        type: type,
        title: title,
        body: body,
        createdAt: DateTime.now(),
        isRead: false,
      ),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }
}