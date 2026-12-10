import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/services/world_time_service.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_inputs.dart';
import '../../pedometer/providers/pedometer_provider.dart';
import '../providers/tasks_provider.dart';

class AddTaskSheet extends StatefulWidget {
  final String userUuid;

  const AddTaskSheet({super.key, required this.userUuid});

  @override
  State<AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<AddTaskSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _stepGoalController = TextEditingController(text: '5000');
  final _timerMinutesController = TextEditingController(text: '25');

  late String _selectedCategory;
  bool _enableStepCounter = false;
  bool _enableFocusTimer = false;

  // checking kung may step/walk keyword sa task title bago payagan step counter
  bool get _titleMentionsStepCounter {
    final normalized = _titleController.text.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    return RegExp(r'\b(step|steps|walk|walking|pedometer)\b')
        .hasMatch(normalized);
  }

  String _resolvePhysicalActivityCategory(List<String> categories) {
    for (final cat in categories) {
      if (cat.toLowerCase() == 'physical activity') {
        return cat;
      }
    }
    return 'Physical Activity';
  }

  DateTime get _todayEndCutoff {
    final now = WorldTimeService.currentManilaTime;
    return DateTime(now.year, now.month, now.day, 23, 59, 0);
  }

  @override
  void initState() {
    super.initState();
    final categories = context.read<TasksProvider>().categories;
    _selectedCategory = categories.first;
    //disable agad step counter switch if hindi naka-mention step/walk sa title
    _titleController.addListener(() {
      if (!_titleMentionsStepCounter && _enableStepCounter) {
        setState(() => _enableStepCounter = false);
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _stepGoalController.dispose();
    _timerMinutesController.dispose();
    super.dispose();
  }

  Future<void> _handleSaveTask() async {
    if (!_formKey.currentState!.validate()) return;

    final tasksProvider = context.read<TasksProvider>();
    final pedoProvider = context.read<PedometerProvider>();

    String finalDescription = _descriptionController.text.trim();
    int? parsedSteps;
    //for 'Physical Activity' category kapag step task ise-save
    String effectiveCategory = _selectedCategory;

    //naka-enable/valid muna title bago mag-attach ng [steps:n]
    if (_enableStepCounter && _titleMentionsStepCounter && !_enableFocusTimer) {
      effectiveCategory =
          _resolvePhysicalActivityCategory(tasksProvider.categories);
      parsedSteps = int.tryParse(_stepGoalController.text.trim());
      if (parsedSteps != null && parsedSteps > 0) {
        finalDescription = finalDescription.isEmpty
            ? '[steps:$parsedSteps]'
            : '$finalDescription [steps:$parsedSteps]';
      }
    }

    if (_enableFocusTimer && !_enableStepCounter) {
      final parsedMinutes = int.tryParse(_timerMinutesController.text.trim());
      if (parsedMinutes != null && parsedMinutes > 0) {
        finalDescription = finalDescription.isEmpty
            ? '[timer:$parsedMinutes]'
            : '$finalDescription [timer:$parsedMinutes]';
      }
    }

    final result = await tasksProvider.createTask(
      userUuid: widget.userUuid,
      title: _titleController.text,
      description: finalDescription,
      category: effectiveCategory,
      dueDate: _todayEndCutoff,
    );

    if (!mounted) return;

    if (result.success) {
      // turn ON pedometer immediately pag step task ni-log
      await pedoProvider.syncWithUserTasks(
        userUuid: widget.userUuid,
        tasks: tasksProvider.allTasks,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      AppSnackBar.showSuccess(context, result.message);
    } else {
      AppSnackBar.showError(context, result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tasksProvider = context.watch<TasksProvider>();
    // pwede lang i-toggle step counter may step/walk na nakalagay sa title
    final canTrackSteps = _titleMentionsStepCounter;
    final isStepLocked = canTrackSteps && _enableStepCounter;

    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Log New Task',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                'Active immediately • Daily cutoff at 11:59 PM.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              CustomTextField(
                controller: _titleController,
                label: 'Task Title',
                prefixIcon: Icons.task_alt_rounded,
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Please enter a task title.';
                  }
                  return null;
                },
                enabled: !tasksProvider.isSaving,
              ),
              const SizedBox(height: AppSpacing.md),
              CustomTextField(
                controller: _descriptionController,
                label: 'Notes / Details (Optional)',
                prefixIcon: Icons.notes_rounded,
                keyboardType: TextInputType.multiline,
                enabled: !tasksProvider.isSaving,
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                key: ValueKey(_selectedCategory),
                initialValue: _selectedCategory,
                decoration: InputDecoration(
                  labelText: isStepLocked
                      ? 'Category (Auto-set for Step Task)'
                      : 'Category',
                  prefixIcon: const Icon(Icons.category_outlined, size: 20),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radius),
                  ),
                ),
                items: tasksProvider.categories
                    .map(
                      (cat) => DropdownMenuItem<String>(
                        value: cat,
                        child: Text(cat),
                      ),
                    )
                    .toList(),
                onChanged: (tasksProvider.isSaving || isStepLocked)
                    ? null
                    : (val) {
                        if (val != null) {
                          setState(() {
                            _selectedCategory = val;
                          });
                        }
                      },
              ),
              const SizedBox(height: AppSpacing.sm),
              //naka-disable switch pag walang step/walk sa task title or naka-on focus timer
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Track with Step Counter',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _enableFocusTimer
                      ? 'Turn off Focus Timer first to enable step counter tracking'
                      : canTrackSteps
                          ? 'Turns on daily step tracking & auto-approves for all streakmates once reached'
                          : 'Include "step" or "walk" in the task title to enable step counter tracking',
                ),
                value: canTrackSteps && _enableStepCounter && !_enableFocusTimer,
                onChanged: (!tasksProvider.isSaving && canTrackSteps && !_enableFocusTimer)
                    ? (val) {
                        setState(() {
                          _enableStepCounter = val;
                          //off focus timer para hindi magsabay
                          if (val) {
                            _enableFocusTimer = false;
                            //automatic physical activity pag naka-on step counter
                            _selectedCategory = _resolvePhysicalActivityCategory(
                              tasksProvider.categories,
                            );
                          }
                        });
                      }
                    : null,
              ),
              if (canTrackSteps && _enableStepCounter && !_enableFocusTimer) ...[
                const SizedBox(height: AppSpacing.sm),
                CustomTextField(
                  controller: _stepGoalController,
                  label: 'Target Step Count',
                  prefixIcon: Icons.directions_walk_rounded,
                  keyboardType: TextInputType.number,
                  enabled: !tasksProvider.isSaving,
                  validator: (val) {
                    if (!_enableStepCounter) return null;
                    final parsed = int.tryParse((val ?? '').trim());
                    if (parsed == null || parsed <= 0) {
                      return 'Enter a valid step goal (e.g. 5000).';
                    }
                    return null;
                  },
                ),
              ],

              //naka-disable focus timer pag naka-on step counter
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Set Focus Timer Goal',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  isStepLocked
                      ? 'Turn off Step Counter first to enable focus timer'
                      : 'Setting a locked in-app timer duration to auto-approve this task',
                ),
                value: _enableFocusTimer && !isStepLocked,
                onChanged: (!tasksProvider.isSaving && !isStepLocked)
                    ? (val) {
                        setState(() {
                          _enableFocusTimer = val;
                          if (val) _enableStepCounter = false;
                        });
                      }
                    : null,
              ),
              if (_enableFocusTimer && !isStepLocked) ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [1, 15, 25, 45].map((mins) {
                    final isSelected =
                        _timerMinutesController.text.trim() == '$mins';
                    return ChoiceChip(
                      label: Text('$mins min'),
                      selected: isSelected,
                      onSelected: tasksProvider.isSaving
                          ? null
                          : (_) {
                              setState(() {
                                _timerMinutesController.text = '$mins';
                              });
                            },
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.sm),
                CustomTextField(
                  controller: _timerMinutesController,
                  label: 'Focus Duration (Minutes)',
                  prefixIcon: Icons.timer_rounded,
                  keyboardType: TextInputType.number,
                  enabled: !tasksProvider.isSaving,
                  validator: (val) {
                    if (!_enableFocusTimer) return null;
                    final parsed = int.tryParse((val ?? '').trim());
                    if (parsed == null || parsed <= 0 || parsed > 240) {
                      return 'Enter a valid duration between 1 and 240 minutes.';
                    }
                    return null;
                  },
                ),
              ],

              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Save Task',
                isLoading: tasksProvider.isSaving,
                onPressed: _handleSaveTask,
              ),
            ],
          ),
        ),
      ),
    );
  }
}