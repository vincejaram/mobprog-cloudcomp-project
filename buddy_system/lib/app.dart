import 'dart:async';

import 'package:buddy_system/features/auth/providers/auth_provider.dart';
import 'package:buddy_system/features/auth/screens/login_screen.dart';
import 'package:buddy_system/features/auth/screens/signup_screen.dart';
import 'package:buddy_system/features/chat/screens/streak_chat_list_screen.dart';
import 'package:buddy_system/features/dashboard/screens/home_screen.dart';
import 'package:buddy_system/features/friends/screens/friends_screen.dart';
import 'package:buddy_system/features/issue_reporting/screens/issue_report_screen.dart';
import 'package:buddy_system/features/notifications/screens/notifications_screen.dart';
import 'package:buddy_system/features/profile/screens/profile_screen.dart';
import 'package:buddy_system/features/settings/screens/theme_settings_screen.dart';
import 'package:buddy_system/features/tasks/screens/task_reports_screen.dart';
import 'package:camera/camera.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config/app_config.dart';
<<<<<<< HEAD
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/screens/signup_screen.dart';
import 'features/dashboard/screens/home_screen.dart';
import 'features/settings/screens/theme_settings_screen.dart';
=======
>>>>>>> 0aad630d632cb29604f3ad20fe97a1dbe6586f7b

class BuddySystemApp extends StatefulWidget {
  final CameraDescription? camera;

  const BuddySystemApp({super.key, this.camera});

  @override
  State<BuddySystemApp> createState() => _BuddySystemAppState();
}

class _BuddySystemAppState extends State<BuddySystemApp> {
  bool isOffline = false;
  StreamSubscription? connSub;

  @override
  void initState() {
    super.initState();
    checkInternetNow();

    //bantay sa wifi o data if biglang nawala while gamit app
    connSub = Connectivity().onConnectivityChanged.listen((results) {
      var offline = results.contains(ConnectivityResult.none);
      if (mounted && offline != isOffline) {
        setState(() {
          isOffline = offline;
        });
      }
    });
  }

  Future<void> checkInternetNow() async {
    try {
      var results = await Connectivity().checkConnectivity();
      var offline = results.contains(ConnectivityResult.none);
      if (mounted) {
        setState(() {
          isOffline = offline;
        });
      }
    } catch (_) {
      //ignore if platform plugin is not ready yet
    }
  }

  @override
  void dispose() {
    connSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final authProvider = context.watch<AuthProvider>();

    return MaterialApp(
      title: 'BuddySystem',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeProvider.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 250),
      themeAnimationCurve: Curves.easeInOut,
      //global banner sa taas for the screens if waley net
      builder: (context, child) {
        return Column(
          children: [
            if (isOffline)
              Material(
                color: Colors.red.shade700,
                child: SafeArea(
                  bottom: false,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 12,
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.wifi_off, color: Colors.white, size: 16),
                        SizedBox(width: 8),
                        Text(
                          'No internet connection — some features may not load',
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Expanded(child: child ?? const SizedBox.shrink()),
          ],
        );
      },
      home: authProvider.isAuthenticated
          ? const HomeScreen()
          : const LoginScreen(),
      routes: {
        AppRoutes.tasksReports: (_) => const TasksAndReportsScreen(),
        AppRoutes.login: (_) => const LoginScreen(),
        AppRoutes.signup: (_) => const SignUpScreen(),
<<<<<<< HEAD
        AppRoutes.home: (context) {
          final isLoggedIn = context.watch<AuthProvider>().isAuthenticated;
          return isLoggedIn ? const HomeScreen() : const LoginScreen();
        },
=======
        AppRoutes.home: (_) => const HomeScreen(),
        AppRoutes.profile: (_) => const ProfileScreen(),
        AppRoutes.friends: (_) => const FriendsScreen(),
>>>>>>> 0aad630d632cb29604f3ad20fe97a1dbe6586f7b
        AppRoutes.themeSettings: (_) => const ThemeSettingsScreen(),
        AppRoutes.streakChats: (_) {
          if (widget.camera == null) {
            return const Scaffold(
              body: Center(child: Text('No camera available on this device.')),
            );
          }
          return StreakChatListScreen(camera: widget.camera!);
        },
        AppRoutes.issueReport: (context) {
          final userUuid = context.read<AuthProvider>().currentUser?.uuid ?? '';
          return IssueReportScreen(userId: userUuid);
        },
        AppRoutes.notifications: (_) => const NotificationsScreen(),
      },
    );
  }
}