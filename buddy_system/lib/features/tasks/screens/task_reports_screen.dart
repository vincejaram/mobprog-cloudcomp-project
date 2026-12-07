import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_branding.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../auth/providers/auth_provider.dart';
import '../../models/task_model.dart';
import '../providers/tasks_provider.dart';
import '../services/api_tasks_service.dart';
import '../widgets/add_task_sheet.dart';

class TasksAndReportsScreen extends StatelessWidget {
  const TasksAndReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<TasksProvider>(
      create: (_) => TasksProvider(tasksService: ApiTasksService()),
      child: const _TasksAndReportsView(),
    );
  }
}

class _TasksAndReportsView extends StatefulWidget {
  const _TasksAndReportsView();

  @override
  State<_TasksAndReportsView> createState() => _TasksAndReportsViewState();
}

class _TasksAndReportsViewState extends State<_TasksAndReportsView> {
  int _selectedTabIndex = 0; // 0 = Tasks, 1 = Reports
  bool _didInitialLoad = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitialLoad) {
      _didInitialLoad = true;
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            context.read<TasksProvider>().loadTasks(user.uuid);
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
      case TaskStatusTag.pastDue:
        return AppColors.error;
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
    final secondaryTextColor =
        isDark ? AppColors.darkTextSec : AppColors.lightTextSec;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks & Reports'),
      ),
      body: user == null
          ? const Center(child: Text('Please log in to manage your tasks.'))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.md,
                    AppSpacing.xs,
                  ),
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment<int>(
                        value: 0,
                        icon: Icon(Icons.checklist_rounded),
                        label: Text('Logging Tasks'),
                      ),
                      ButtonSegment<int>(
                        value: 1,
                        icon: Icon(Icons.bar_chart_rounded),
                        label: Text('Reports'),
                      ),
                    ],
                    selected: {_selectedTabIndex},
                    onSelectionChanged: (selection) {
                      setState(() => _selectedTabIndex = selection.first);
                    },
                  ),
                ),
                Expanded(
                  child: _selectedTabIndex == 1
                      ? const _TaskReportsBody()
                      : RefreshIndicator(
                          onRefresh: () => tasksProvider.loadTasks(user.uuid),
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
                                      selected:
                                          tasksProvider.selectedStatusFilter ==
                                              null,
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
                                      onSelected: (_) =>
                                          tasksProvider.setStatusFilter(
                                        TaskStatusTag.incomplete,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilterChip(
                                      label: Text(
                                        'Past Due (${tasksProvider.pastDueCount})',
                                      ),
                                      selected:
                                          tasksProvider.selectedStatusFilter ==
                                              TaskStatusTag.pastDue,
                                      onSelected: (_) =>
                                          tasksProvider.setStatusFilter(
                                        TaskStatusTag.pastDue,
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
                                      onSelected: (_) =>
                                          tasksProvider.setStatusFilter(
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
                                          tasksProvider.selectedCategoryFilter ==
                                              'All',
                                      onSelected: (_) => tasksProvider
                                          .setCategoryFilter('All'),
                                    ),
                                    const SizedBox(width: 8),
                                    ...tasksProvider.categories.map((cat) {
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                          label: Text(cat),
                                          selected: tasksProvider
                                                  .selectedCategoryFilter ==
                                              cat,
                                          onSelected: (_) => tasksProvider
                                              .setCategoryFilter(cat),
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
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        tasksProvider.totalCount == 0
                                            ? 'Tap "+ Log Task" below to add a task.'
                                            : 'Try clearing a status or category filter.',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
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
                              else
                                ...tasksProvider.filteredTasks.map((task) {
                                  final statusColor =
                                      _statusColor(task.statusTag);
                                  final formattedDate = DateFormat(
                                    'MMM d, h:mm a',
                                  ).format(task.dueDate);

                                  return Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: AppSpacing.sm,
                                    ),
                                    child: ThemeAwareCard(
                                      padding:
                                          const EdgeInsets.all(AppSpacing.md),
                                      borderColor:
                                          task.statusTag == TaskStatusTag.pastDue
                                              ? AppColors.error
                                                  .withValues(alpha: 0.55)
                                              : null,
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Checkbox(
                                            value: task.isCompleted,
                                            onChanged: (_) async {
                                              final res = await tasksProvider
                                                  .toggleTaskCompletion(task);
                                              if (context.mounted &&
                                                  res.success) {
                                                AppSnackBar.showSuccess(
                                                  context,
                                                  res.message,
                                                );
                                              }
                                            },
                                          ),
                                          const SizedBox(width: 6),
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
                                                        style: theme.textTheme
                                                            .titleMedium
                                                            ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          decoration:
                                                              task.isCompleted
                                                                  ? TextDecoration
                                                                      .lineThrough
                                                                  : null,
                                                        ),
                                                      ),
                                                    ),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 8,
                                                        vertical: 3,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: statusColor
                                                            .withValues(
                                                          alpha: 0.14,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        border: Border.all(
                                                          color: statusColor
                                                              .withValues(
                                                            alpha: 0.4,
                                                          ),
                                                        ),
                                                      ),
                                                      child: Text(
                                                        task.statusLabel,
                                                        style: theme.textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                          color: statusColor,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                if (task.description
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    task.description,
                                                    style: theme
                                                        .textTheme.bodySmall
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
                                                      WrapCrossAlignment
                                                          .center,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 8,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: AppColors
                                                            .secondary
                                                            .withValues(
                                                          alpha: 0.15,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                      ),
                                                      child: Text(
                                                        task.category,
                                                        style: theme.textTheme
                                                            .labelSmall
                                                            ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons
                                                              .schedule_rounded,
                                                          size: 14,
                                                          color:
                                                              secondaryTextColor,
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          formattedDate,
                                                          style: theme.textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                            color:
                                                                secondaryTextColor,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Delete task',
                                            icon: Icon(
                                              Icons.delete_outline_rounded,
                                              size: 20,
                                              color: secondaryTextColor,
                                            ),
                                            onPressed: () async {
                                              final ok = await AppDialogs
                                                  .showConfirmation(
                                                context: context,
                                                title: 'Delete Task',
                                                message:
                                                    'Remove "${task.title}" from your tasks?',
                                                confirmLabel: 'Delete',
                                                isDestructive: true,
                                              );
                                              if (!ok || !context.mounted) {
                                                return;
                                              }
                                              final res = await tasksProvider
                                                  .deleteTask(
                                                userUuid: user.uuid,
                                                taskId: task.taskId,
                                              );
                                              if (context.mounted &&
                                                  res.success) {
                                                AppSnackBar.showSuccess(
                                                  context,
                                                  res.message,
                                                );
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              const SizedBox(height: 72),
                            ],
                          ),
                        ),
                ),
              ],
            ),
      floatingActionButton: user != null && _selectedTabIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openAddTaskSheet(context, user.uuid),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log Task'),
            )
          : null,
    );
  }
}

class _TaskReportsBody extends StatelessWidget {
  const _TaskReportsBody();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tasksProvider = context.watch<TasksProvider>();
    final isDark = theme.brightness == Brightness.dark;
    final secondaryTextColor =
        isDark ? AppColors.darkTextSec : AppColors.lightTextSec;

    final total = tasksProvider.totalCount;
    final complete = tasksProvider.completeCount;
    final incomplete = tasksProvider.incompleteCount;
    final pastDue = tasksProvider.pastDueCount;
    final ratePercent = (tasksProvider.completionRate * 100).round();
    final categoryCounts = tasksProvider.taskCountByCategory;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        ThemeAwareCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Task Completion Report',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$ratePercent% Done',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: tasksProvider.completionRate,
                  minHeight: 10,
                  backgroundColor:
                      theme.colorScheme.outline.withValues(alpha: 0.4),
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppColors.success),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '$complete of $total logged tasks completed',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: secondaryTextColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: _StatMetricCard(
                label: 'Complete',
                count: complete,
                color: AppColors.success,
                icon: Icons.check_circle_outline_rounded,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _StatMetricCard(
                label: 'Incomplete',
                count: incomplete,
                color: AppColors.warning,
                icon: Icons.pending_actions_rounded,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _StatMetricCard(
                label: 'Past Due',
                count: pastDue,
                color: AppColors.error,
                icon: Icons.warning_amber_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        ThemeAwareCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Breakdown by Category',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (categoryCounts.isEmpty || total == 0)
                Text(
                  'Log tasks to view category analytics.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: secondaryTextColor,
                  ),
                )
              else
                ...categoryCounts.entries.map((entry) {
                  final completedInCategory = tasksProvider.allTasks
                      .where(
                        (t) =>
                            t.category == entry.key &&
                            t.statusTag == TaskStatusTag.complete,
                      )
                      .length;
                  final categoryRatio = entry.value == 0
                      ? 0.0
                      : completedInCategory / entry.value;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              entry.key,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '$completedInCategory/${entry.value} complete',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: secondaryTextColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: categoryRatio,
                            minHeight: 7,
                            backgroundColor: theme.colorScheme.outline
                                .withValues(alpha: 0.35),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              AppColors.secondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatMetricCard extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final IconData icon;

  const _StatMetricCard({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ThemeAwareCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.md,
      ),
      borderColor: color.withValues(alpha: 0.4),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(
            '$count',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}