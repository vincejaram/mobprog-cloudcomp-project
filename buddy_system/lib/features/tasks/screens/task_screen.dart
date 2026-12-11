import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_branding.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../models/task_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../pedometer/providers/pedometer_provider.dart';
import '../providers/tasks_provider.dart';
import '../services/tasks_service.dart';
import '../widgets/add_task_sheet.dart';

class TaskScreen extends StatelessWidget {
  const TaskScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<TasksProvider>(
      create: (_) => TasksProvider(tasksService: TasksService()),
      child: const _TaskView(),
    );
  }
}

class _TaskView extends StatefulWidget {
  const _TaskView();

  @override
  State<_TaskView> createState() => _TaskViewState();
}

class _TaskViewState extends State<_TaskView> {
  bool _didInitialLoad = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitialLoad) {
      _didInitialLoad = true;
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final tasksProvider = context.read<TasksProvider>();
          // sync pedometerprovider pag nag-load ng tasks
          final pedoProvider = context.read<PedometerProvider>();
          await tasksProvider.loadTasks(user.uuid);
          if (mounted) {
            await pedoProvider.syncWithUserTasks(
              userUuid: user.uuid,
              tasks: tasksProvider.allTasks,
            );
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openAddTaskSheet(BuildContext screenContext, String userUuid) {
    final tasksProvider = screenContext.read<TasksProvider>();
    showModalBottomSheet<void>(
      context: screenContext,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ChangeNotifierProvider<TasksProvider>.value(
        value: tasksProvider,
        child: AddTaskSheet(userUuid: userUuid),
      ),
    );
  }

  Color _statusColor(TaskStatusTag tag) {
    switch (tag) {
      case TaskStatusTag.complete:
        return AppColors.success;
      case TaskStatusTag.incomplete:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthProvider>().currentUser;
    final tasksProvider = context.watch<TasksProvider>();
    final isDark = theme.brightness == Brightness.dark;
    final secondaryTextColor = isDark
        ? AppColors.darkTextSec
        : AppColors.lightTextSec;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Tasks'),
      ),
      body: user == null
          ? const Center(child: Text('Please log in to manage your tasks.'))
          : RefreshIndicator(
              //syncing pedometerprovider pag nag-pull to refresh
              onRefresh: () async {
                final pedoProvider = context.read<PedometerProvider>();
                await tasksProvider.loadTasks(user.uuid);
                if (mounted) {
                  await pedoProvider.syncWithUserTasks(
                    userUuid: user.uuid,
                    tasks: tasksProvider.allTasks,
                  );
                }
              },
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search tasks or categories...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                tasksProvider.setSearchQuery('');
                                setState(() {});
                              },
                            )
                          : null,
                    ),
                    onChanged: (val) {
                      tasksProvider.setSearchQuery(val);
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: Text(
                            'All (${tasksProvider.totalCount})',
                          ),
                          selected: tasksProvider.selectedStatusFilter == null,
                          onSelected: (_) =>
                              tasksProvider.setStatusFilter(null),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: Text(
                            'Incomplete (${tasksProvider.incompleteCount})',
                          ),
                          selected:
                              tasksProvider.selectedStatusFilter ==
                              TaskStatusTag.incomplete,
                          onSelected: (_) => tasksProvider.setStatusFilter(
                            TaskStatusTag.incomplete,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: Text(
                            'Complete (${tasksProvider.completeCount})',
                          ),
                          selected:
                              tasksProvider.selectedStatusFilter ==
                              TaskStatusTag.complete,
                          onSelected: (_) => tasksProvider.setStatusFilter(
                            TaskStatusTag.complete,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('All Categories'),
                          selected:
                              tasksProvider.selectedCategoryFilter == 'All',
                          onSelected: (_) =>
                              tasksProvider.setCategoryFilter('All'),
                        ),
                        const SizedBox(width: 8),
                        ...tasksProvider.categories.map((cat) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(cat),
                              selected:
                                  tasksProvider.selectedCategoryFilter == cat,
                              onSelected: (_) =>
                                  tasksProvider.setCategoryFilter(cat),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (tasksProvider.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (tasksProvider.filteredTasks.isEmpty)
                    ThemeAwareCard(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        children: [
                          Icon(
                            Icons.checklist_rounded,
                            size: 40,
                            color: secondaryTextColor,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            tasksProvider.totalCount == 0
                                ? 'No tasks logged yet.'
                                : 'No tasks match your current filters.',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tasksProvider.totalCount == 0
                                ? 'Tap "+ Log Task" below to add a task.'
                                : 'Try clearing a status or category filter.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: secondaryTextColor,
                            ),
                          ),
                          if (tasksProvider.totalCount > 0) ...[
                            const SizedBox(height: AppSpacing.sm),
                            TextButton(
                              onPressed: () {
                                _searchController.clear();
                                tasksProvider.resetFilters();
                                setState(() {});
                              },
                              child: const Text('Reset Filters'),
                            ),
                          ],
                        ],
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Swipe left to schedule task removal for tomorrow. Tasks complete automatically once your proof is approved.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: secondaryTextColor,
                        ),
                      ),
                    ),
                    ...tasksProvider.filteredTasks.map((task) {
                      final statusColor = _statusColor(task.statusTag);

                      return Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.sm,
                        ),
                        // swipe left para i-schedule yung removal starting tomorrow
                        child: Dismissible(
                          key: ValueKey(task.taskId),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: AppColors.error,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radius,
                              ),
                            ),
                            child: const Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.white,
                            ),
                          ),
                          confirmDismiss: (_) async {
                            if (task.isScheduledForRemoval) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '"${task.title}" is already scheduled to be removed tomorrow.',
                                  ),
                                ),
                              );
                              return false;
                            }

                            final confirmed = await AppDialogs.showConfirmation(
                              context: context,
                              title: 'Remove Task Starting Tomorrow',
                              message:
                                  'Remove "${task.title}"? It will stay in today\'s list so today\'s streak stays fair, and disappear starting tomorrow.',
                              confirmLabel: 'Remove Tomorrow',
                              isDestructive: true,
                            );

                            if (confirmed == true && context.mounted) {
                              final res = await tasksProvider
                                  .scheduleTaskRemovalForTomorrow(
                                userUuid: user.uuid,
                                taskId: task.taskId,
                              );
                              if (!context.mounted) return false;
                              if (res.success) {
                                AppSnackBar.showSuccess(
                                  context,
                                  '"${task.title}" will be removed starting tomorrow.',
                                );
                              } else {
                                AppSnackBar.showError(context, res.message);
                              }
                            }

                            // Keep the task card visible for the rest of today
                            return false;
                          },
                          child: ThemeAwareCard(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    task.isCompleted
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: task.isCompleted
                                        ? AppColors.success
                                        : secondaryTextColor,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              task.title,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    decoration: task.isCompleted
                                                        ? TextDecoration
                                                              .lineThrough
                                                        : null,
                                                  ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: statusColor.withValues(
                                                alpha: 0.14,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: statusColor.withValues(
                                                  alpha: 0.4,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              task.statusLabel,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: statusColor,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      // para di kita yung internal [steps:n] marker
                                      if (task.cleanDescription.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          task.cleanDescription,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: secondaryTextColor,
                                              ),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.secondary
                                                  .withValues(
                                                    alpha: 0.15,
                                                  ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              task.category,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                          //for step goal pag step task yung ni-log
                                          if (task.isStepTask)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.teal.withValues(
                                                  alpha: 0.15,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons
                                                        .directions_walk_rounded,
                                                    size: 13,
                                                    color: Colors.teal,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '${task.stepGoal} steps',
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: Colors.teal,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          // for timer goal
                                          if (task.isTimerTask)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.green.withValues(
                                                  alpha: 0.15,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.timer_rounded,
                                                    size: 13,
                                                    color: Colors.green,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '${task.timerMinutes} min',
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: Colors.green,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          if (task.isScheduledForRemoval)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.deepOrange
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                'Removes tomorrow',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: Colors.deepOrange,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.schedule_rounded,
                                                size: 14,
                                                color: secondaryTextColor,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'Daily • 11:59 PM',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: secondaryTextColor,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 72),
                ],
              ),
            ),
      floatingActionButton: user != null
          ? FloatingActionButton.extended(
              onPressed: () => _openAddTaskSheet(context, user.uuid),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log Task'),
            )
          : null,
    );
  }
}