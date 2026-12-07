import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../models/app_notification.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/notification_provider.dart';

enum _NotifCategory { all, streaks, chats }

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  _NotifCategory _category = _NotifCategory.all;
  bool _unreadOnly = false;

  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  String _dateBucket(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return 'Earlier';
  }

  List<AppNotification> _applyFilter(List<AppNotification> items) {
    return items.where((n) {
      if (_unreadOnly && n.isRead) return false;

      switch (_category) {
        case _NotifCategory.streaks:
          return n.type == AppNotificationType.streakAtRisk;
        case _NotifCategory.chats:
          return n.type == AppNotificationType.chatMessage;
        case _NotifCategory.all:
          return true;
      }
    }).toList();
  }

  void _handleNotificationTap(
    BuildContext context,
    NotificationProvider provider,
    AppNotification item,
  ) {
    provider.markAsRead(item.id);
    Navigator.of(context).pushNamed(AppRoutes.streakChats);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthProvider>().currentUser;
    final notifProvider = context.watch<NotificationProvider>();
    final allItems = notifProvider.notifications;
    final filteredItems = _applyFilter(allItems);

    final streakCount = allItems
        .where((n) => n.type == AppNotificationType.streakAtRisk)
        .length;
    final chatCount = allItems
        .where((n) => n.type == AppNotificationType.chatMessage)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (notifProvider.unreadCount > 0 || allItems.any((n) => n.isRead))
            PopupMenuButton<String>(
              tooltip: 'Notification actions',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) {
                if (value == 'mark_all') {
                  notifProvider.markAllAsRead();
                } else if (value == 'clear_read') {
                  notifProvider.clearRead();
                }
              },
              itemBuilder: (context) => [
                if (notifProvider.unreadCount > 0)
                  const PopupMenuItem(
                    value: 'mark_all',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.done_all_rounded, size: 20),
                      title: Text('Mark all as read'),
                    ),
                  ),
                if (allItems.any((n) => n.isRead))
                  const PopupMenuItem(
                    value: 'clear_read',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_sweep_outlined, size: 20),
                      title: Text('Clear read'),
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (user != null) {
            await notifProvider.checkForUpdates(user.uuid);
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kIsWeb
                          ? 'Chrome & In-App Alerts'
                          : 'Device & In-App Alerts',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Get notified when a buddy sends a chat/proof or when your streak is at risk of ending.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () async {
                            final targetState = !notifProvider.alertsEnabled;
                            final success = await notifProvider
                                .setAlertsEnabled(targetState);
                            if (!context.mounted) return;

                            if (targetState && success) {
                              AppSnackBar.showSuccess(
                                context,
                                'Notifications enabled!',
                              );
                            } else if (targetState && !success) {
                              AppSnackBar.showError(
                                context,
                                'Permission blocked. Allow notifications in Chrome site settings.',
                              );
                            } else {
                              AppSnackBar.showSuccess(
                                context,
                                'Notifications disabled.',
                              );
                            }
                          },
                          icon: Icon(
                            notifProvider.alertsEnabled
                                ? Icons.notifications_off_outlined
                                : Icons.notifications_active_outlined,
                            size: 18,
                          ),
                          label: Text(
                            notifProvider.alertsEnabled
                                ? 'Disable Alerts'
                                : 'Enable Alerts',
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () async {
                            await notifProvider.simulateDemoNotifications();
                            if (!context.mounted) return;
                            AppSnackBar.showSuccess(
                              context,
                              'Triggered sample chat & streak alerts!',
                            );
                          },
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Test Alerts (Demo)'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            SizedBox(
              width: double.infinity,
              child: SegmentedButton<_NotifCategory>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment<_NotifCategory>(
                    value: _NotifCategory.all,
                    label: Text('All (${allItems.length})'),
                  ),
                  ButtonSegment<_NotifCategory>(
                    value: _NotifCategory.streaks,
                    icon: const Icon(
                      Icons.local_fire_department_rounded,
                      size: 16,
                    ),
                    label: Text('Streaks ($streakCount)'),
                  ),
                  ButtonSegment<_NotifCategory>(
                    value: _NotifCategory.chats,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 16,
                    ),
                    label: Text('Chats ($chatCount)'),
                  ),
                ],
                selected: {_category},
                onSelectionChanged: (selection) {
                  setState(() => _category = selection.first);
                },
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  switch (_category) {
                    _NotifCategory.all => 'All Notifications',
                    _NotifCategory.streaks => 'Streak Alerts',
                    _NotifCategory.chats => 'Buddy Chats',
                  },
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                FilterChip(
                  label: Text('Unread only (${notifProvider.unreadCount})'),
                  selected: _unreadOnly,
                  visualDensity: VisualDensity.compact,
                  onSelected: (val) => setState(() => _unreadOnly = val),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),

            if (notifProvider.isChecking && allItems.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (filteredItems.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 48,
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      size: 52,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      allItems.isEmpty
                          ? 'You\'re all caught up!'
                          : 'No matching notifications',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      allItems.isEmpty
                          ? 'New buddy messages and streak reminders will appear here.'
                          : 'Adjust the category or unread filter above to see more alerts.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              ...List.generate(filteredItems.length, (index) {
                final item = filteredItems[index];
                final currentBucket = _dateBucket(item.createdAt);
                final previousBucket = index > 0
                    ? _dateBucket(filteredItems[index - 1].createdAt)
                    : null;
                final showHeader = currentBucket != previousBucket;

                final isStreak = item.type == AppNotificationType.streakAtRisk;
                final iconColor = isStreak
                    ? Colors.deepOrange
                    : theme.colorScheme.primary;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showHeader)
                      Padding(
                        padding: EdgeInsets.only(
                          top: index == 0 ? 0 : 12,
                          bottom: 6,
                          left: 4,
                        ),
                        child: Text(
                          currentBucket,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Dismissible(
                        key: ValueKey(item.id),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) =>
                            notifProvider.removeNotification(item.id),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                        child: Card(
                          color: item.isRead
                              ? null
                              : theme.colorScheme.primaryContainer.withValues(
                                  alpha: 0.25,
                                ),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: iconColor.withValues(
                                alpha: 0.15,
                              ),
                              child: Icon(
                                isStreak
                                    ? Icons.local_fire_department_rounded
                                    : Icons.chat_bubble_outline_rounded,
                                color: iconColor,
                              ),
                            ),
                            title: Text(
                              item.title,
                              style: TextStyle(
                                fontWeight: item.isRead
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Text(item.body),
                                const SizedBox(height: 4),
                                Text(
                                  _formatTime(item.createdAt),
                                  style: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                            trailing: item.isRead
                                ? null
                                : Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: iconColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                            onTap: () => _handleNotificationTap(
                              context,
                              notifProvider,
                              item,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }),
          ],
        ),
      ),
    );
  }
}
