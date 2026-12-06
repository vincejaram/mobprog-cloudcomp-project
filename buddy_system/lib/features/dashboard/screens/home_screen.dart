import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../auth/providers/auth_provider.dart';
import '../../notifications/providers/notification_provider.dart';

enum _AccountMenuAction {
  streakChats,
  profile,
  friends,
  theme,
  issueReport,
  logout,
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await AppDialogs.showConfirmation(
      context: context,
      title: 'Logout Confirmation',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

    if (!confirmed || !context.mounted) return;

    await context.read<AuthProvider>().logout();
    await context.read<NotificationProvider>().clearOnLogout();

    if (!context.mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final greetingName = (user != null && user.firstName.isNotEmpty)
        ? user.firstName
        : 'Buddy';

    final notifProvider = context.watch<NotificationProvider>();
    if (user != null && user.uuid.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.read<NotificationProvider>().startPolling(user.uuid);
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('BuddySystem'),
        actions: [
          IconButton(
            icon: const Icon(Icons.local_fire_department_outlined),
            tooltip: 'Streak Chats',
            onPressed: () {
              Navigator.of(context).pushNamed(AppRoutes.streakChats);
            },
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () {
              Navigator.of(context).pushNamed(AppRoutes.notifications);
            },
            icon: Badge(
              isLabelVisible: notifProvider.unreadCount > 0,
              label: Text('${notifProvider.unreadCount}'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          PopupMenuButton<_AccountMenuAction>(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Account menu',
            onSelected: (action) {
              switch (action) {
                case _AccountMenuAction.streakChats:
                  Navigator.of(context).pushNamed(AppRoutes.streakChats);
                  break;
                case _AccountMenuAction.profile:
                  Navigator.of(context).pushNamed(AppRoutes.profile);
                  break;
                case _AccountMenuAction.friends:
                  Navigator.of(context).pushNamed(AppRoutes.friends);
                  break;
                case _AccountMenuAction.theme:
                  Navigator.of(context).pushNamed(AppRoutes.themeSettings);
                  break;
                case _AccountMenuAction.issueReport:
                  Navigator.of(context).pushNamed(AppRoutes.issueReport);
                  break;
                case _AccountMenuAction.logout:
                  _handleLogout(context);
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _AccountMenuAction.streakChats,
                child: ListTile(
                  leading: Icon(Icons.local_fire_department_outlined),
                  title: Text('Streak Chats'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.profile,
                child: ListTile(
                  leading: Icon(Icons.person_outline_rounded),
                  title: Text('Profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.friends,
                child: ListTile(
                  leading: Icon(Icons.people_outline_rounded),
                  title: Text('Friends'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.theme,
                child: ListTile(
                  leading: Icon(Icons.brightness_6_outlined),
                  title: Text('Theme Settings'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.issueReport,
                child: ListTile(
                  leading: Icon(Icons.bug_report_outlined),
                  title: Text('Report an Issue'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: _AccountMenuAction.logout,
                child: ListTile(
                  leading: Icon(Icons.logout_rounded),
                  title: Text('Logout'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Welcome back, $greetingName!',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.local_fire_department,
                  color: Colors.deepOrange,
                ),
                title: const Text('Streak Chats'),
                subtitle: const Text(
                  'Submit daily task proofs and keep your streaks alive',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.streakChats),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.people_outline_rounded),
                title: const Text('Accountability Buddies'),
                subtitle: const Text('Manage friends and buddy requests'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.friends),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: const Text('Report an Issue'),
                subtitle: const Text('Submit bug reports or app feedback'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.issueReport),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
