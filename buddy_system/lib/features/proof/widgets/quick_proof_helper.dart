import 'package:buddy_system/features/proof/screens/focus_timer_screen.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/services/world_time_service.dart';
import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
import '../../friends/providers/friends_provider.dart';
import '../../tasks/services/tasks_service.dart';
import '../screens/confirm_proof_screen.dart';
import '../screens/take_picture_screen.dart';
import '../services/streak_proof_service.dart';

class QuickProofHelper {
  // Check whether the camera is available/permitted on the device or browser
  static Future<bool> _isCameraAvailable() async {
    try {
      final cameras = await availableCameras();
      return cameras.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // Get the latest proof status of the current user for a specific task in that buddy's chat today
  static ProofStatus _latestProofStatusForBuddyToday(
    List<ChatMessage> msgs,
    String userUuid,
    String taskId,
  ) {
    if (userUuid.isEmpty) return ProofStatus.none;
    final now = WorldTimeService.currentManilaTime;
    for (int i = msgs.length - 1; i >= 0; i--) {
      final m = msgs[i];
      final isMine = m.senderId == userUuid;
      final localTs = m.timestamp.toLocal();
      final isToday =
          localTs.year == now.year &&
          localTs.month == now.month &&
          localTs.day == now.day;
      if (isMine &&
          isToday &&
          m.taskId == taskId &&
          m.proofStatus != ProofStatus.none) {
        return m.proofStatus;
      }
    }
    return ProofStatus.none;
  }

  static bool _isTaskLockedForBuddyToday(
    List<ChatMessage> msgs,
    String userUuid,
    String taskId,
  ) {
    final status = _latestProofStatusForBuddyToday(msgs, userUuid, taskId);
    return status == ProofStatus.approved || status == ProofStatus.pending;
  }

  static Future<Set<String>> _getLockedBuddyUuidsForTask(
    String userUuid,
    List<String> buddyUuids,
    String taskId,
  ) async {
    final lockedBuddies = <String>{};
    if (buddyUuids.isEmpty || userUuid.isEmpty) return lockedBuddies;

    final service = StreakProofService();
    for (final buddyUuid in buddyUuids) {
      if (buddyUuid.isEmpty || buddyUuid == userUuid) continue;
      try {
        final msgs = await service.fetchStreakMessages(
          userUuid: userUuid,
          buddyUuid: buddyUuid,
          limit: 30,
        );
        if (_isTaskLockedForBuddyToday(msgs, userUuid, taskId)) {
          lockedBuddies.add(buddyUuid);
        }
      } catch (_) {}
    }
    return lockedBuddies;
  }

  // Check whether a task is already approved or pending across all accepted streakmates today
  static Future<Set<String>> _getTasksLockedForAllStreakmates(
    String userUuid,
    List<String> buddyUuids,
    List<UserTask> tasks,
  ) async {
    final lockedForAll = <String>{};
    if (buddyUuids.isEmpty || tasks.isEmpty || userUuid.isEmpty) {
      return lockedForAll;
    }

    final service = StreakProofService();
    final messagesByBuddy = <String, List<ChatMessage>>{};

    for (final buddyUuid in buddyUuids) {
      try {
        messagesByBuddy[buddyUuid] = await service.fetchStreakMessages(
          userUuid: userUuid,
          buddyUuid: buddyUuid,
        );
      } catch (_) {
        messagesByBuddy[buddyUuid] = [];
      }
    }

    for (final task in tasks) {
      bool everyBuddyLocked = true;
      for (final buddyUuid in buddyUuids) {
        final msgs = messagesByBuddy[buddyUuid] ?? [];
        if (!_isTaskLockedForBuddyToday(msgs, userUuid, task.taskId)) {
          everyBuddyLocked = false;
          break;
        }
      }
      if (everyBuddyLocked) {
        lockedForAll.add(task.taskId);
      }
    }

    return lockedForAll;
  }

  // Entry point for the Quick Proof button on the Home Screen
  static Future<void> startQuickProofFlow(BuildContext context) async {
    final userUuid = context.read<AuthProvider>().currentUser?.uuid ?? '';
    if (userUuid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in first to submit proof.')),
      );
      return;
    }

    final friendsProvider = context.read<FriendsProvider>();
    if (friendsProvider.acceptedFriends.isEmpty &&
        !friendsProvider.isLoadingFriends) {
      await friendsProvider.loadFriends(userUuid);
    }

    if (!context.mounted) return;

    final List<UserTask> tasks = [];
    try {
      final apiTasks = await TasksService().getTasks(userUuid: userUuid);
      for (final t in apiTasks) {
        if (t.isStepTask) continue;
        tasks.add(
          UserTask(
            taskId: t.taskId,
            title: t.title,
            category: t.category,
            isCompletedToday: t.isCompleted,
            timerMinutes: t.timerMinutes,
          ),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not load daily tasks: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
      return;
    }

    final buddyUuids = friendsProvider.acceptedFriends
        .map((f) => f.friendUuid)
        .where((id) => id.isNotEmpty && id != userUuid)
        .toList();
    final lockedForAllTaskIds = await _getTasksLockedForAllStreakmates(
      userUuid,
      buddyUuids,
      tasks,
    );

    if (!context.mounted) return;
    openTaskPicker(
      context,
      userUuid,
      tasks,
      lockedForAllTaskIds: lockedForAllTaskIds,
    );
  }

  // Step 1: Select a daily task
  static void openTaskPicker(
    BuildContext context,
    String userUuid,
    List<UserTask> tasks, {
    Set<String> lockedForAllTaskIds = const {},
  }) {
    final rootContext = Navigator.of(context, rootNavigator: true).context;

    showDialog(
      context: rootContext,
      useRootNavigator: true,
      builder: (ctx) {
        Widget content = const Text('No daily tasks set yet. Add tasks first!');
        if (tasks.isNotEmpty) {
          content = ListView.builder(
            shrinkWrap: true,
            itemCount: tasks.length,
            itemBuilder: (itemCtx, index) {
              final task = tasks[index];
              final isLockedForAll = lockedForAllTaskIds.contains(task.taskId);

              final timerSuffix =
                  (task.timerMinutes != null && task.timerMinutes! > 0)
                  ? ' • ${task.timerMinutes} min timer (auto-approve)'
                  : '';

              return ListTile(
                enabled: !isLockedForAll,
                leading: Icon(
                  isLockedForAll
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: isLockedForAll ? Colors.green : Colors.deepOrange,
                ),
                title: Text(task.title),
                subtitle: Text(
                  isLockedForAll
                      ? '${task.category} • Sent/approved for all streakmates'
                      : '${task.category}$timerSuffix',
                ),
                onTap: isLockedForAll
                    ? null
                    : () {
                        Navigator.of(ctx, rootNavigator: true).pop();
                        openProofTypeDialog(rootContext, userUuid, task);
                      },
              );
            },
          );
        }

        return AlertDialog(
          title: const Text('Select Daily Task for Proof'),
          content: SizedBox(
            width: double.maxFinite,
            child: content,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx, rootNavigator: true).pop(),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  // Step 2: Select proof type (disables camera if blocked on browser/device)
  static Future<void> openProofTypeDialog(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    final hasPresetTag =
        selectedTask.timerMinutes != null && selectedTask.timerMinutes! > 0;

    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final canUseCamera = await _isCameraAvailable();
    if (!rootContext.mounted) return;

    showDialog(
      context: rootContext,
      useRootNavigator: true,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Choose Proof Type'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                enabled: canUseCamera,
                leading: Icon(
                  canUseCamera
                      ? Icons.camera_alt
                      : Icons.no_photography_outlined,
                  color: canUseCamera ? Colors.deepOrange : Colors.grey,
                ),
                title: const Text('Camera Photo'),
                subtitle: Text(
                  canUseCamera
                      ? 'Take a live picture now'
                      : 'Camera blocked or unavailable',
                ),
                onTap: !canUseCamera
                    ? null
                    : () {
                        Navigator.of(ctx, rootNavigator: true).pop();
                        pickFromCamera(rootContext, userUuid, selectedTask);
                      },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: Colors.purple),
                title: const Text('Upload from Gallery'),
                subtitle: const Text('Pick an existing photo'),
                onTap: () {
                  Navigator.of(ctx, rootNavigator: true).pop();
                  pickFromGallery(rootContext, userUuid, selectedTask);
                },
              ),
              ListTile(
                leading: const Icon(Icons.timer, color: Colors.green),
                title: const Text('In-App Focus Timer'),
                subtitle: Text(
                  hasPresetTag
                      ? 'Locked ${selectedTask.timerMinutes}-min timer (auto-approves when done)'
                      : 'Choose preset duration (for buddy approval)',
                ),
                onTap: () {
                  Navigator.of(ctx, rootNavigator: true).pop();
                  startFocusTimerFlow(rootContext, userUuid, selectedTask);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx, rootNavigator: true).pop();
              },
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  static Future<void> startFocusTimerFlow(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    final friendsProvider = rootContext.read<FriendsProvider>();
    if (friendsProvider.acceptedFriends.isEmpty &&
        !friendsProvider.isLoadingFriends) {
      await friendsProvider.loadFriends(userUuid);
    }
    if (!rootContext.mounted) return;

    final allBuddyUuids = friendsProvider.acceptedFriends
        .map((f) => f.friendUuid)
        .where((id) => id.isNotEmpty && id != userUuid)
        .toList();

    if (allBuddyUuids.isEmpty) {
      ScaffoldMessenger.of(rootContext).showSnackBar(
        const SnackBar(
          content: Text(
            'Add at least 1 accepted buddy first to send timer proof!',
          ),
        ),
      );
      return;
    }

    final lockedBuddies = await _getLockedBuddyUuidsForTask(
      userUuid,
      allBuddyUuids,
      selectedTask.taskId,
    );
    if (!rootContext.mounted) return;

    final eligibleBuddyUuids = allBuddyUuids
        .where((id) => !lockedBuddies.contains(id))
        .toList();

    if (eligibleBuddyUuids.isEmpty) {
      ScaffoldMessenger.of(rootContext).showSnackBar(
        SnackBar(
          content: Text(
            '"${selectedTask.title}" is already pending or approved for all your buddies today!',
          ),
        ),
      );
      return;
    }

    final hasPresetTag =
        selectedTask.timerMinutes != null && selectedTask.timerMinutes! > 0;

    int? chosenSeconds = hasPresetTag
        ? selectedTask.timerMinutes! * 60
        : null;

    chosenSeconds ??= await showTimerPresetDialog(
      rootContext,
      selectedTask.title,
    );
    if (chosenSeconds == null || chosenSeconds <= 0 || !rootContext.mounted) {
      return;
    }

    await Navigator.of(rootContext, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => FocusTimerScreen(
          userUuid: userUuid,
          taskId: selectedTask.taskId,
          taskTitle: selectedTask.title,
          taskCategory: selectedTask.category,
          durationMinutes: (chosenSeconds! / 60).ceil(),
          durationSeconds: chosenSeconds,
          targetBuddyUuids: eligibleBuddyUuids,
          isAutoApprove: hasPresetTag,
        ),
      ),
    );
  }

  static Future<int?> showTimerPresetDialog(
    BuildContext context,
    String taskTitle,
  ) {
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    int selectedSeconds = 25 * 60;
    bool usingCustom = false;
    final customController = TextEditingController();
    String? errorText;

    const presets = <({String label, int seconds})>[
      (label: '5 sec (Test)', seconds: 5),
      (label: '1 min', seconds: 60),
      (label: '15 min', seconds: 15 * 60),
      (label: '25 min', seconds: 25 * 60),
      (label: '45 min', seconds: 45 * 60),
    ];

    return showDialog<int>(
      context: rootContext,
      useRootNavigator: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final startButtonText = usingCustom
                ? 'Start (${int.tryParse(customController.text.trim()) ?? 0}m)'
                : selectedSeconds < 60
                ? 'Start (${selectedSeconds}s)'
                : 'Start (${selectedSeconds ~/ 60}m)';

            return AlertDialog(
              title: const Text('Select Focus Duration'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Task: $taskTitle',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: presets.map((preset) {
                        final isSelected =
                            !usingCustom && selectedSeconds == preset.seconds;
                        return ChoiceChip(
                          label: Text(preset.label),
                          selected: isSelected,
                          selectedColor: Colors.green.withValues(alpha: 0.25),
                          onSelected: (_) {
                            setDialogState(() {
                              usingCustom = false;
                              selectedSeconds = preset.seconds;
                              customController.clear();
                              errorText = null;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: customController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Or enter custom minutes',
                        hintText: 'e.g. 10',
                        suffixText: 'min',
                        errorText: errorText,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      onChanged: (val) {
                        setDialogState(() {
                          usingCustom = val.trim().isNotEmpty;
                          errorText = null;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Stay in the app until the timer ends to send your proof for buddy approval.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                SizedBox(
                  width: double.maxFinite,
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              Navigator.of(ctx, rootNavigator: true).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            if (usingCustom) {
                              final mins = int.tryParse(
                                customController.text.trim(),
                              );
                              if (mins == null || mins <= 0 || mins > 240) {
                                setDialogState(() {
                                  errorText = 'Enter 1 to 240 minutes';
                                });
                                return;
                              }
                              Navigator.of(
                                ctx,
                                rootNavigator: true,
                              ).pop(mins * 60);
                            } else {
                              Navigator.of(
                                ctx,
                                rootNavigator: true,
                              ).pop(selectedSeconds);
                            }
                          },
                          child: Text(
                            startButtonText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<void> pickFromCamera(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No camera available on this device.')),
          );
        }
        return;
      }

      if (!context.mounted) return;
      final result = await Navigator.of(context, rootNavigator: true)
          .push<dynamic>(
            MaterialPageRoute(
              builder: (context) => TakePictureScreen(camera: cameras.first),
            ),
          );

      if (result != null && context.mounted) {
        final defaultCaption = 'Here is my proof for ${selectedTask.title}';
        if (result is ConfirmProofResult) {
          await openMultiBuddyDialog(
            context: context,
            userUuid: userUuid,
            selectedTask: selectedTask,
            imagePath: result.imagePath,
            preselectedBuddyUuids: result.selectedBuddyUuids,
            customProofText: result.caption.isNotEmpty
                ? result.caption
                : defaultCaption,
          );
        } else if (result is String) {
          await openMultiBuddyDialog(
            context: context,
            userUuid: userUuid,
            selectedTask: selectedTask,
            imagePath: result,
            customProofText: defaultCaption,
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Camera error: $e')),
        );
      }
    }
  }

  static Future<void> pickFromGallery(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (picked == null || !context.mounted) return;

      final defaultCaption = 'Here is my proof for ${selectedTask.title}';
      final accepted = context
          .read<FriendsProvider>()
          .acceptedFriends
          .where((f) => f.friendUuid.isNotEmpty && f.friendUuid != userUuid)
          .toList();

      final lockedBuddies = await _getLockedBuddyUuidsForTask(
        userUuid,
        accepted.map((f) => f.friendUuid).toList(),
        selectedTask.taskId,
      );
      if (!context.mounted) return;

      final buddyOptions = accepted
          .map(
            (f) => ProofBuddyOption(
              buddyUuid: f.friendUuid,
              buddyName: f.friendUsername,
              alreadyApprovedToday: lockedBuddies.contains(f.friendUuid),
            ),
          )
          .toList();

      final confirmed = await Navigator.of(context, rootNavigator: true)
          .push<dynamic>(
            MaterialPageRoute(
              builder: (context) => ConfirmProofScreen(
                imagePath: picked.path,
                buddyOptions: buddyOptions,
                initialCaption: defaultCaption,
              ),
            ),
          );

      if (confirmed != null && context.mounted) {
        if (confirmed is ConfirmProofResult) {
          await openMultiBuddyDialog(
            context: context,
            userUuid: userUuid,
            selectedTask: selectedTask,
            imagePath: confirmed.imagePath,
            preselectedBuddyUuids: confirmed.selectedBuddyUuids,
            customProofText: confirmed.caption.isNotEmpty
                ? confirmed.caption
                : defaultCaption,
          );
        } else if (confirmed is String) {
          await openMultiBuddyDialog(
            context: context,
            userUuid: userUuid,
            selectedTask: selectedTask,
            imagePath: confirmed,
            customProofText: defaultCaption,
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gallery error: $e')),
        );
      }
    }
  }

  // Step 3: Select which buddies (or all) to send the proof to
  static Future<void> openMultiBuddyDialog({
    required BuildContext context,
    required String userUuid,
    required UserTask selectedTask,
    required String imagePath,
    String? preselectedBuddyUuid,
    List<String>? preselectedBuddyUuids,
    String? customProofText,
  }) async {
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final rootContext = rootNavigator.context;
    final friends = context
        .read<FriendsProvider>()
        .acceptedFriends
        .where((f) => f.friendUuid.isNotEmpty && f.friendUuid != userUuid)
        .toList();

    final lockedBuddies = await _getLockedBuddyUuidsForTask(
      userUuid,
      friends.map((f) => f.friendUuid).toList(),
      selectedTask.taskId,
    );
    if (!rootContext.mounted) return;

    final unlockedFriends = friends
        .where((f) => !lockedBuddies.contains(f.friendUuid))
        .toList();

    final List<String> selectedUuids = [];
    if (preselectedBuddyUuids != null && preselectedBuddyUuids.isNotEmpty) {
      selectedUuids.addAll(
        preselectedBuddyUuids.where((id) => !lockedBuddies.contains(id)),
      );
    } else if (preselectedBuddyUuid != null &&
        preselectedBuddyUuid.isNotEmpty &&
        !lockedBuddies.contains(preselectedBuddyUuid)) {
      selectedUuids.add(preselectedBuddyUuid);
    } else {
      for (final f in unlockedFriends) {
        selectedUuids.add(f.friendUuid);
      }
    }

    bool isSending = false;

    showDialog(
      context: rootContext,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final bool allChecked =
                unlockedFriends.isNotEmpty &&
                selectedUuids.length == unlockedFriends.length;

            Widget friendsArea = const Text(
              'No accepted friends yet. Add buddies first to send proofs!',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            );

            if (friends.isNotEmpty) {
              friendsArea = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Select All Eligible Buddies',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    value: allChecked,
                    activeColor: Colors.deepOrange,
                    onChanged: unlockedFriends.isEmpty
                        ? null
                        : (val) {
                            setDialogState(() {
                              selectedUuids.clear();
                              if (val == true) {
                                for (final f in unlockedFriends) {
                                  selectedUuids.add(f.friendUuid);
                                }
                              }
                            });
                          },
                  ),
                  const Divider(),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(context).height) * 0.25,
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: friends.length,
                      itemBuilder: (context, index) {
                        final friend = friends[index];
                        final isLockedForFriend = lockedBuddies.contains(
                          friend.friendUuid,
                        );
                        final bool isChecked =
                            !isLockedForFriend &&
                            selectedUuids.contains(friend.friendUuid);

                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(friend.friendUsername),
                          subtitle: isLockedForFriend
                              ? const Text(
                                  'Already pending or approved today',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.orange,
                                  ),
                                )
                              : null,
                          value: isChecked,
                          activeColor: Colors.deepOrange,
                          onChanged: isLockedForFriend
                              ? null
                              : (val) {
                                  setDialogState(() {
                                    if (val == true) {
                                      if (!selectedUuids.contains(
                                        friend.friendUuid,
                                      )) {
                                        selectedUuids.add(friend.friendUuid);
                                      }
                                    } else {
                                      selectedUuids.remove(friend.friendUuid);
                                    }
                                  });
                                },
                        );
                      },
                    ),
                  ),
                ],
              );
            }

            return AlertDialog(
              title: const Text('Send Proof To...'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Task: ${selectedTask.title}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    SizedBox(
                      height: (MediaQuery.sizeOf(context).height) * 0.01,
                    ),
                    friendsArea,
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSending
                      ? null
                      : () {
                          Navigator.of(ctx, rootNavigator: true).pop();
                        },
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepOrange,
                    minimumSize: const Size(100, 40),
                  ),
                  onPressed: isSending
                      ? null
                      : () async {
                          if (selectedUuids.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Pick at least 1 eligible buddy to send your proof!',
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() {
                            isSending = true;
                          });

                          try {
                            final service = StreakProofService();
                            final s3Key = await service.submitProof(
                              uuid: userUuid,
                              taskId: selectedTask.taskId,
                              imagePath: imagePath,
                            );

                            final proofText =
                                (customProofText != null &&
                                    customProofText.trim().isNotEmpty)
                                ? customProofText.trim()
                                : 'Here is my proof for ${selectedTask.title}';

                            for (final buddyId in selectedUuids) {
                              await service.sendStreakMessage(
                                senderUuid: userUuid,
                                buddyUuid: buddyId,
                                messageText: proofText,
                                messageType: 'proof_pending',
                                imagePath: imagePath,
                                proofImageKey: s3Key,
                                taskId: selectedTask.taskId,
                                taskCategory: selectedTask.category,
                                taskTitle: selectedTask.title,
                                proofStatus: ProofStatus.pending,
                              );
                            }

                            final messenger = ScaffoldMessenger.of(ctx);
                            final dialogNav = Navigator.of(
                              ctx,
                              rootNavigator: true,
                            );

                            if (dialogNav.canPop()) {
                              dialogNav.pop();
                            }
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Proof sent to ${selectedUuids.length} buddy(s)!',
                                ),
                              ),
                            );
                          } catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() {
                                isSending = false;
                              });
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    e.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  child: isSending
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Send Proof',
                          style: TextStyle(color: Colors.white),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}