import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_branding.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/providers/auth_provider.dart';
import '../../notifications/providers/notification_provider.dart';
import '../../profile/screens/profile_screen.dart';
import '../../reporting/screens/issue_report_screen.dart';

//sinama ko na theme settings here
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isUpdatingNotifs = false;

  Future<void> _toggleNotifications(bool nextValue) async {
    if (_isUpdatingNotifs) return;
    setState(() => _isUpdatingNotifs = true);

    final notifProvider = context.read<NotificationProvider>();
    final success = await notifProvider.setAlertsEnabled(nextValue);

    if (!mounted) return;
    setState(() => _isUpdatingNotifs = false);

    if (!nextValue) {
      AppSnackBar.showSuccess(context, 'Notifications turned off.');
    } else if (success) {
      AppSnackBar.showSuccess(context, 'Notifications turned on.');
    } else {
      AppSnackBar.showError(
        context,
        'Notification permission was denied. Enable notifications in your browser or device settings.',
      );
    }
  }

  Future<void> _handleLogout() async {
    final confirmed = await AppDialogs.showConfirmation(
      context: context,
      title: 'Logout Confirmation',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

    if (!confirmed || !mounted) return;

    await context.read<NotificationProvider>().clearOnLogout();
    if (!mounted) return;
    await context.read<AuthProvider>().logout();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthProvider>().currentUser;
    final themeProvider = context.watch<ThemeProvider>();
    final notifProvider = context.watch<NotificationProvider>();

    final displayName = user == null
        ? 'Buddy'
        : (user.firstName.trim().isNotEmpty || user.lastName.trim().isNotEmpty)
            ? '${user.firstName} ${user.lastName}'.trim()
            : user.username;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (user != null) ...[
                  ThemeAwareCard(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ProfileScreen(),
                        ),
                      );
                    },
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      children: [
                        UserAvatar(
                          imageUrl: user.profilePicUrl,
                          seed: user.uuid,
                          radius: 26,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayName,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '@${user.username}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                Text(
                  'App Appearance',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _ThemeOptionCard(
                  title: 'Light Mode',
                  subtitle: 'Bright surfaces for daytime focus.',
                  isSelected: themeProvider.themeMode == ThemeMode.light,
                  preview: const _ThemePreviewThumbnail(
                    isLight: true,
                    isSystem: false,
                  ),
                  onTap: () => themeProvider.setThemeMode(ThemeMode.light),
                ),
                const SizedBox(height: AppSpacing.sm),
                _ThemeOptionCard(
                  title: 'Dark Mode',
                  subtitle: 'Designed for low-light comfort.',
                  isSelected: themeProvider.themeMode == ThemeMode.dark,
                  preview: const _ThemePreviewThumbnail(
                    isLight: false,
                    isSystem: false,
                  ),
                  onTap: () => themeProvider.setThemeMode(ThemeMode.dark),
                ),
                const SizedBox(height: AppSpacing.sm),
                _ThemeOptionCard(
                  title: 'System Default',
                  subtitle: 'Automatically matches your device settings.',
                  isSelected: themeProvider.themeMode == ThemeMode.system,
                  preview: const _ThemePreviewThumbnail(
                    isLight: true,
                    isSystem: true,
                  ),
                  onTap: () => themeProvider.setThemeMode(ThemeMode.system),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Notifications',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ThemeAwareCard(
                  padding: EdgeInsets.zero,
                  child: SwitchListTile.adaptive(
                    secondary: Icon(
                      notifProvider.alertsEnabled
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_off_outlined,
                    ),
                    title: const Text(
                      'Push & Streak Alerts',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      notifProvider.alertsEnabled
                          ? 'Streak reminders & buddy chat alerts are on'
                          : 'All streak and chat alerts are muted',
                    ),
                    value: notifProvider.alertsEnabled,
                    onChanged: _isUpdatingNotifs
                        ? null
                        : (val) => _toggleNotifications(val),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Support & Account',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ThemeAwareCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.person_outline_rounded),
                        title: const Text(
                          'Edit Profile & Bio',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text('Update your photo, name, or bio'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ProfileScreen(),
                            ),
                          );
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.bug_report_outlined),
                        title: const Text(
                          'Report an Issue',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text('Send bug reports or feedback'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          if (user == null) {
                            AppSnackBar.showError(
                              context,
                              'Please log in first.',
                            );
                            return;
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  IssueReportScreen(userId: user.uuid),
                            ),
                          );
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.logout_rounded,
                          color: theme.colorScheme.error,
                        ),
                        title: Text(
                          'Log Out',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.error,
                          ),
                        ),
                        onTap: _handleLogout,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isSelected;
  final Widget preview;
  final VoidCallback onTap;

  const _ThemeOptionCard({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.preview,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondaryTextColor = theme.brightness == Brightness.dark
        ? AppColors.darkTextSec
        : AppColors.lightTextSec;

    return ThemeAwareCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: isSelected ? AppColors.primary : null,
      borderWidth: isSelected ? 2.0 : 1.0,
      child: Row(
        children: [
          preview,
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: secondaryTextColor,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? AppColors.primary : Colors.transparent,
              border: Border.all(
                color: isSelected
                    ? AppColors.primary
                    : theme.colorScheme.outline,
                width: 2,
              ),
            ),
            child: isSelected
                ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                : null,
          ),
        ],
      ),
    );
  }
}

class _ThemePreviewThumbnail extends StatelessWidget {
  final bool isLight;
  final bool isSystem;

  const _ThemePreviewThumbnail({required this.isLight, required this.isSystem});

  @override
  Widget build(BuildContext context) {
    if (isSystem) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 64,
          height: 54,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.lightBorder),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              Expanded(child: _MiniPaletteHalf(isLight: true)),
              Expanded(child: _MiniPaletteHalf(isLight: false)),
            ],
          ),
        ),
      );
    }

    return Container(
      width: 64,
      height: 54,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isLight ? AppColors.lightBg : AppColors.darkBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isLight ? AppColors.lightBorder : AppColors.darkBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            height: 8,
            width: 28,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Container(
            height: 18,
            decoration: BoxDecoration(
              color: isLight ? AppColors.lightSurface : AppColors.darkSurface,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                margin: const EdgeInsets.only(right: 4),
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniPaletteHalf extends StatelessWidget {
  final bool isLight;

  const _MiniPaletteHalf({required this.isLight});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: isLight ? AppColors.lightBg : AppColors.darkBg,
      padding: const EdgeInsets.all(5),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            height: 7,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          Container(
            height: 16,
            decoration: BoxDecoration(
              color: isLight ? AppColors.lightSurface : AppColors.darkSurface,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}