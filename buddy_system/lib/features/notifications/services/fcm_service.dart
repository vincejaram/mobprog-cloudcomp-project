import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'local_notification_service.dart';

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static const String _webVapidKey = 'BDCxn-b8DflB4lZgcWLmDObGe2zZcbH0fNvp1t-JbQQkXX7FDl9puXyPm3WNlJ4CRut5kVuV9vAY3hmANvHtC6o';

  String? _currentToken;
  String? get currentToken => _currentToken;

  /// Safe to call in main() — attaches listeners without triggering a browser prompt
  void listenToForegroundMessages({
    required void Function(RemoteMessage message) onForegroundMessage,
  }) {
    _messaging.onTokenRefresh.listen((newToken) {
      _currentToken = newToken;
      debugPrint('Chrome FCM Token Refreshed: $newToken');
    });

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final title =
          message.notification?.title ?? message.data['title'] ?? 'BuddySystem';
      final body = message.notification?.body ?? message.data['body'] ?? '';

      LocalNotificationService.instance.showNotification(
        id: message.hashCode,
        title: title,
        body: body,
        payload: message.data['payload'],
      );

      onForegroundMessage(message);
    });
  }

  /// Call this AFTER login (or when the user taps "Enable Alerts")
  Future<String?> requestPermissionAndGetToken() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional) {
      _currentToken = await _messaging.getToken(vapidKey: _webVapidKey);
      debugPrint('Chrome FCM Token: $_currentToken');
      return _currentToken;
    }

    return null;
  }
}