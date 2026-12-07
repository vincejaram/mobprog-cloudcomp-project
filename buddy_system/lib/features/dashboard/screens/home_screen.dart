import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_branding.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../auth/providers/auth_provider.dart';

enum _AccountMenuAction { profile, friends, theme, logout }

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
    if (!context.mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;
    final displayName = (user != null && user.firstName.trim().isNotEmpty)
        ? user.firstName.trim()
        : (user?.username ?? 'Buddy');

    return Scaffold(
      appBar: AppBar(
        title: const Text('BuddySystem'),
        actions: [
          IconButton(
            tooltip: 'Streaks',
            icon: const Icon(Icons.local_fire_department_outlined),
            onPressed: () {
              // Navigate to Streak Chats once Vince's route is added
            },
          ),
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () {
              AppSnackBar.showSuccess(context, 'No new notifications.');
            },
          ),
          PopupMenuButton<_AccountMenuAction>(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Account menu',
            onSelected: (action) {
              switch (action) {
                case _AccountMenuAction.profile:
                  Navigator.of(context).pushNamed(AppRoutes.profile);
                  break;
                case _AccountMenuAction.friends:
                  Navigator.of(context).pushNamed(AppRoutes.friends);
                  break;
                case _AccountMenuAction.theme:
                  Navigator.of(context).pushNamed(AppRoutes.themeSettings);
                  break;
                case _AccountMenuAction.logout:
                  _handleLogout(context);
                  break;
              }
            },
            itemBuilder: (context) => const [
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome back, $displayName!',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _HomeMenuCard(
                    icon: Icons.local_fire_department_rounded,
                    title: 'Streak Chats',
                    subtitle: 'Submit daily task proofs and keep your streaks alive',
                    onTap: () {
                      // Replace with Vince's Streak Chats route once merged
                      AppSnackBar.showSuccess(
                        context,
                        'Streak Chats coming soon!',
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _HomeMenuCard(
                    icon: Icons.people_outline_rounded,
                    title: 'Accountability Buddies',
                    subtitle: 'Manage friends and buddy requests',
                    onTap: () {
                      Navigator.of(context).pushNamed(AppRoutes.friends);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _HomeMenuCard(
                    icon: Icons.task_alt_rounded,
                    title: 'Logging Tasks & Reports',
                    subtitle: 'Log daily tasks, filter statuses, and view reports',
                    onTap: () {
                      Navigator.of(context).pushNamed(AppRoutes.tasksReports);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _HomeMenuCard(
                    icon: Icons.bug_report_outlined,
                    title: 'Report an Issue',
                    subtitle: 'Submit bug reports or app feedback',
                    onTap: () {
                      // Replace with Issue Reporting route if defined in AppRoutes
                      AppSnackBar.showSuccess(
                        context,
                        'Issue reporting screen opened.',
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeMenuCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HomeMenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ThemeAwareCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: theme.colorScheme.onSurface,
            size: 26,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: theme.colorScheme.onSurface,
          ),
        ],
      ),
    );
  }
}