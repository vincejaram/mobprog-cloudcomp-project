import 'package:buddy_system/features/friends/providers/friends_provider.dart';
import 'package:buddy_system/features/friends/services/api_friends_service.dart';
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
