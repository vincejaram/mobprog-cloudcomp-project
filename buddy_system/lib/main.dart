import 'package:buddy_system/features/friends/providers/friends_provider.dart';
import 'package:buddy_system/features/friends/services/api_friends_service.dart';
import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/services/api_auth_service.dart';
import 'features/profile/providers/profile_provider.dart';
import 'features/profile/services/api_profile_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final themeProvider = ThemeProvider();
  await themeProvider.loadThemePreference();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(authService: ApiAuthService()),
        ),
        ChangeNotifierProvider(
          create: (_) => ProfileProvider(profileService: ApiProfileService()),
        ),
        ChangeNotifierProvider(
          create: (_) => FriendsProvider(friendsService: ApiFriendsService()),
        ),
      ],
      child: const BuddySystemApp(),
    ),
  );
}

// A widget that displays the picture taken by the user.
class DisplayPictureScreen extends StatelessWidget {
  final String imagePath;

  const DisplayPictureScreen({super.key, required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Display the Picture')),
      // The image is stored as a file on the device. Use the `Image.file`
      // constructor with the given path to display the image.
      body: Image.file(File(imagePath)),
    );
  }
}
