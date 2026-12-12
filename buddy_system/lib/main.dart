import 'package:buddy_system/features/notifications/services/fcm_service.dart';
import 'package:buddy_system/config/firebase_options.dart';
import 'package:buddy_system/features/tasks/providers/tasks_provider.dart';
import 'package:camera/camera.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/services/api_auth_service.dart';
import 'features/friends/providers/friends_provider.dart';
import 'features/friends/services/api_friends_service.dart';
import 'features/profile/providers/profile_provider.dart';
import 'features/profile/services/api_profile_service.dart';
import 'features/notifications/providers/notification_provider.dart';
import 'features/notifications/services/local_notification_service.dart';
import 'features/pedometer/providers/pedometer_provider.dart';
import 'features/tasks/services/tasks_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  //try-catch kasi nagwa-white screen lang dati kapag naka-block camera permission sa chrome
  List<CameraDescription> cameras = [];
  try {
    cameras = await availableCameras();
  } catch (e) {
    debugPrint('Camera permission denied or unavailable on startup: $e');
  }

  final themeProvider = ThemeProvider();
  final notificationProvider = NotificationProvider()..loadPreferences();

  await LocalNotificationService.instance.initialize();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FcmService.instance.listenToForegroundMessages(
      onForegroundMessage: (message) {
        notificationProvider.handleIncomingFcmMessage(message);
      },
    );
  } catch (e) {
    debugPrint('Firebase offline/init skipped: $e');
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(authService: ApiAuthService()),
        ),
        ChangeNotifierProvider(
          create: (_) => FriendsProvider(friendsService: ApiFriendsService()),
        ),
        ChangeNotifierProvider(
          create: (_) => ProfileProvider(profileService: ApiProfileService()),
        ),
        ChangeNotifierProvider<NotificationProvider>.value(
          value: notificationProvider,
        ),
        ChangeNotifierProvider<PedometerProvider>.value(
          value: PedometerProvider(),
        ),
        ChangeNotifierProvider(
          create: (_) => TasksProvider(tasksService: TasksService()),
        ),
      ],
      child: BuddySystemApp(
        camera: cameras.isNotEmpty ? cameras.first : null,
      ),
    ),
  );
}
