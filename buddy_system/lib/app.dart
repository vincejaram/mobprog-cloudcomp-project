import 'package:buddy_system/features/auth/providers/auth_provider.dart';
import 'package:buddy_system/features/auth/screens/login_screen.dart';
import 'package:buddy_system/features/auth/screens/signup_screen.dart';
import 'package:buddy_system/features/chat/screens/streak_chat_list_screen.dart';
import 'package:buddy_system/features/dashboard/screens/home_screen.dart';
import 'package:buddy_system/features/friends/screens/friends_screen.dart';
import 'package:buddy_system/features/reporting/screens/issue_report_screen.dart';
import 'package:buddy_system/features/profile/screens/profile_screen.dart';
import 'package:buddy_system/features/settings/screens/theme_settings_screen.dart';
import 'package:buddy_system/features/tasks/screens/task_screen.dart';
import 'package:camera/camera.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config/app_config.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/login_screen.dart'; 
import 'features/auth/screens/signup_screen.dart';
import 'features/dashboard/screens/home_screen.dart';
import 'features/settings/screens/theme_settings_screen.dart';

class BuddySystemApp extends StatefulWidget {
  final CameraDescription? camera;

  const BuddySystemApp({super.key, this.camera});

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
        AppRoutes.home: (context) {
          final isLoggedIn = context.watch<AuthProvider>().isAuthenticated;
          return isLoggedIn ? const HomeScreen() : const LoginScreen();
        },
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