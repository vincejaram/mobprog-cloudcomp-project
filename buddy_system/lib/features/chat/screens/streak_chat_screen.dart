import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/services/world_time_service.dart';
import '../../../models/chat.dart';
import '../../../models/task_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../friends/providers/friends_provider.dart';
import '../../proof/screens/confirm_proof_screen.dart';
import '../../proof/screens/focus_timer_screen.dart';
import '../../proof/screens/take_picture_screen.dart';
import '../../proof/services/streak_proof_service.dart';
import '../../proof/widgets/quick_proof_helper.dart';
import '../../tasks/services/tasks_service.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/proof_message_bubble.dart';
import '../widgets/streak_chat_header.dart';

class StreakChatScreen extends StatefulWidget {
  final StreakChatRoom chatRoom;
  final CameraDescription? camera;

  const StreakChatScreen({
    super.key,
    required this.chatRoom,
    required this.camera,
  });

  @override
  State<StreakChatScreen> createState() => _StreakChatScreenState();
}

class _StreakChatScreenState extends State<StreakChatScreen> {
  final streakProofService = StreakProofService();
  final _scrollController = ScrollController();

  List<UserTask> myDailyTasks = [];
  String? _loadedTasksForUserUuid;
  StreakData? streakData;
  bool _isLoadingMessages = false;
  bool _isStreakActionLoading = false;
  final Set<String> _processingApprovalIds = {};
  Timer? _chatRefreshTimer;

  String get currentUserUuid {
    return context.read<AuthProvider>().currentUser?.uuid ?? '';
  }

  ProofStatus _latestMyTaskProofStatusInChat(
    List<ChatMessage> messages,
    String taskId,
  ) {
    final myUuid = currentUserUuid;
    if (myUuid.isEmpty) return ProofStatus.none;

    final now = WorldTimeService.currentManilaTime;
    for (int i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      final isMine = m.senderId == myUuid;
      final localTs = m.timestamp.toLocal();
      final isSameDay =
          localTs.year == now.year &&
          localTs.month == now.month &&
          localTs.day == now.day;

      if (isMine &&
          isSameDay &&
          m.taskId == taskId &&
          m.proofStatus != ProofStatus.none) {
        return m.proofStatus;
      }
    }
    return ProofStatus.none;
  }

  bool isTaskLockedInChat(List<ChatMessage> messages, String taskId) {
    final status = _latestMyTaskProofStatusInChat(messages, taskId);
    return status == ProofStatus.approved || status == ProofStatus.pending;
  }

  Set<String> get _approvedTaskIdsInThisChat {
    final approvedIds = <String>{};
    for (final task in myDailyTasks) {
      if (_latestMyTaskProofStatusInChat(
            widget.chatRoom.messages,
            task.taskId,
          ) ==
          ProofStatus.approved) {
        approvedIds.add(task.taskId);
      }
    }
    return approvedIds;
  }

  Set<String> get _pendingTaskIdsInThisChat {
    final pendingIds = <String>{};
    for (final task in myDailyTasks) {
      if (_latestMyTaskProofStatusInChat(
            widget.chatRoom.messages,
            task.taskId,
          ) ==
          ProofStatus.pending) {
        pendingIds.add(task.taskId);
      }
    }
    return pendingIds;
  }

  bool _blockIfAlreadyLockedInThisChat(UserTask selectedTask) {
    final status = _latestMyTaskProofStatusInChat(
      widget.chatRoom.messages,
      selectedTask.taskId,
    );
    if (status == ProofStatus.approved) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${widget.chatRoom.buddyName} already approved "${selectedTask.title}" today!',
          ),
        ),
      );
      return true;
    }
    if (status == ProofStatus.pending) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '"${selectedTask.title}" is still waiting for ${widget.chatRoom.buddyName}\'s approval!',
          ),
        ),
      );
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    loadInitialData();
    startChatAutoRefresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final uuid = context.watch<AuthProvider>().currentUser?.uuid;
    if (uuid != null && uuid.isNotEmpty && _loadedTasksForUserUuid != uuid) {
      _loadedTasksForUserUuid = uuid;
      _syncDailyTasks(uuid);
      if (!_isLoadingMessages && widget.chatRoom.messages.isEmpty) {
        loadInitialData();
      }
    }
  }

  @override
  void dispose() {
    _chatRefreshTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _syncDailyTasks(String uuid) async {
    try {
      final apiTasks = await TasksService().getTasks(userUuid: uuid);
      if (!mounted) return;
      final loadedTasks = <UserTask>[];
      for (final t in apiTasks) {
        if (t.isStepTask) continue;
        loadedTasks.add(
          UserTask(
            taskId: t.taskId,
            title: t.title,
            category: t.category,
            isCompletedToday: t.isCompleted,
            timerMinutes: t.timerMinutes,
          ),
        );
      }
      setState(() {
        myDailyTasks = loadedTasks;
      });
    } catch (e) {
      debugPrint('Failed to sync daily tasks for proof picker: $e');
    }
  }

  void startChatAutoRefresh() {
    _chatRefreshTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      refreshChatSilently();
    });
  }

  Future<void> refreshChatSilently() async {
    final uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid == null || uuid.isEmpty) return;

    try {
      final fetchedMessages = await streakProofService.fetchStreakMessages(
        userUuid: uuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );
      final fetchedStreak = await streakProofService.fetchStreak(
        uuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );

      if (!mounted) return;

      final oldCount = widget.chatRoom.messages.length;
      setState(() {
        streakData = fetchedStreak;
        widget.chatRoom.currentStreak = fetchedStreak.currentStreak;
        if (fetchedMessages.isNotEmpty) {
          widget.chatRoom.messages = fetchedMessages;
        }
      });

      if (fetchedMessages.length > oldCount) {
        scrollToBottom();
      }
    } catch (e) {
      debugPrint('Background chat refresh note: $e');
    }
  }

  Future<void> loadInitialData() async {
    final uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid == null || uuid.isEmpty) return;

    _loadedTasksForUserUuid = uuid;

    setState(() {
      _isLoadingMessages = true;
    });

    try {
      final results = await Future.wait<dynamic>([
        TasksService()
            .getTasks(userUuid: uuid)
            .then<List<dynamic>>((list) => list)
            .catchError((_) => <dynamic>[]),
        streakProofService
            .fetchStreak(uuid, buddyUuid: widget.chatRoom.buddyUuid)
            .then<dynamic>((s) => s)
            .catchError((_) => null),
        streakProofService
            .fetchStreakMessages(
              userUuid: uuid,
              buddyUuid: widget.chatRoom.buddyUuid,
            )
            .then<List<ChatMessage>>((m) => m)
            .catchError((_) => <ChatMessage>[]),
      ]);

      if (!mounted) return;

      final apiTasks = results[0];
      if (apiTasks is List) {
        final loadedTasks = <UserTask>[];
        for (final t in apiTasks) {
          if (t.isStepTask) continue;
          loadedTasks.add(
            UserTask(
              taskId: t.taskId,
              title: t.title,
              category: t.category,
              isCompletedToday: t.isCompleted,
              timerMinutes: t.timerMinutes,
            ),
          );
        }
        myDailyTasks = loadedTasks;
      }

      if (myDailyTasks.isEmpty) {
        await _syncDailyTasks(uuid);
      }

      final fetchedStreak = results[1];
      if (fetchedStreak is StreakData) {
        streakData = fetchedStreak;
        widget.chatRoom.currentStreak = fetchedStreak.currentStreak;
      }

      final fetchedMessages = results[2];
      if (fetchedMessages is List<ChatMessage> && fetchedMessages.isNotEmpty) {
        widget.chatRoom.messages = fetchedMessages;
      }

      setState(() {});
      scrollToBottom();
    } catch (e) {
      debugPrint('Initial chat/streak sync note: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMessages = false;
        });
      }
    }
  }

  void scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> sendText(String text) async {
    final trimmed = text.trim();
    final myUuid = currentUserUuid;
    if (trimmed.isEmpty || myUuid.isEmpty) return;

    final tempMsg = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      senderId: myUuid,
      text: trimmed,
      timestamp: DateTime.now(),
    );

    setState(() {
      widget.chatRoom.messages.add(tempMsg);
    });
    scrollToBottom();

    try {
      final savedMsg = await streakProofService.sendStreakMessage(
        senderUuid: myUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
        messageText: trimmed,
        messageType: 'text',
        streakSnapshot: widget.chatRoom.currentStreak,
      );
      if (!mounted) return;
      setState(() {
        for (int i = 0; i < widget.chatRoom.messages.length; i++) {
          if (widget.chatRoom.messages[i] == tempMsg) {
            widget.chatRoom.messages[i] = savedMsg;
            break;
          }
        }
      });
    } catch (e) {
      debugPrint('Failed to persist message to AWS: $e');
    }
  }

  Future<List<ProofBuddyOption>> buildBuddyOptions(String taskId) async {
    final myUuid = currentUserUuid;
    final options = <ProofBuddyOption>[
      ProofBuddyOption(
        buddyUuid: widget.chatRoom.buddyUuid,
        buddyName: widget.chatRoom.buddyName,
        alreadyApprovedToday: isTaskLockedInChat(
          widget.chatRoom.messages,
          taskId,
        ),
      ),
    ];

    if (myUuid.isEmpty) return options;

    try {
      final friendsProvider = context.read<FriendsProvider>();
      if (friendsProvider.acceptedFriends.isEmpty &&
          !friendsProvider.isLoadingFriends) {
        await friendsProvider.loadFriends(myUuid);
      }
      for (final f in friendsProvider.acceptedFriends) {
        if (f.friendUuid != widget.chatRoom.buddyUuid &&
            f.friendUuid != myUuid) {
          bool lockedInOtherChat = false;
          try {
            final otherMsgs = await streakProofService.fetchStreakMessages(
              userUuid: myUuid,
              buddyUuid: f.friendUuid,
              limit: 25,
            );
            lockedInOtherChat = isTaskLockedInChat(otherMsgs, taskId);
          } catch (_) {}

          options.add(
            ProofBuddyOption(
              buddyUuid: f.friendUuid,
              buddyName: f.friendUsername,
              alreadyApprovedToday: lockedInOtherChat,
            ),
          );
        }
      }
    } catch (_) {}
    return options;
  }

  Future<void> takeProofPicture(UserTask selectedTask) async {
    if (_blockIfAlreadyLockedInThisChat(selectedTask)) return;

    CameraDescription? activeCamera = widget.camera;
    if (activeCamera == null) {
      try {
        final cameras = await availableCameras();
        if (cameras.isNotEmpty) {
          activeCamera = cameras.first;
        }
      } catch (_) {}
    }

    if (activeCamera == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Camera is unavailable or permission was denied. You can still upload from gallery.',
            ),
          ),
        );
      }
      return;
    }

    final options = await buildBuddyOptions(selectedTask.taskId);
    if (!mounted) return;
    final CameraDescription cameraToUse = activeCamera;

    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (context) => TakePictureScreen(
          camera: cameraToUse,
          buddyOptions: options,
          currentBuddyUuid: widget.chatRoom.buddyUuid,
          initialCaption: 'Here is my proof for ${selectedTask.title}',
        ),
      ),
    );

    if (result == null || !mounted) return;
    if (result is ConfirmProofResult) {
      await uploadAndSendImageProof(
        selectedTask,
        result.imagePath,
        targetBuddyUuids: result.selectedBuddyUuids,
        customProofText: result.caption,
      );
    } else if (result is String) {
      await uploadAndSendImageProof(selectedTask, result);
    }
  }

  Future<void> pickGalleryProof(UserTask selectedTask) async {
    if (_blockIfAlreadyLockedInThisChat(selectedTask)) return;

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;

      final options = await buildBuddyOptions(selectedTask.taskId);
      if (!mounted) return;

      final result = await Navigator.of(context).push<dynamic>(
        MaterialPageRoute(
          builder: (context) => ConfirmProofScreen(
            imagePath: picked.path,
            buddyOptions: options,
            currentBuddyUuid: widget.chatRoom.buddyUuid,
            initialCaption: 'Here is my proof for ${selectedTask.title}',
          ),
        ),
      );

      if (result == null || !mounted) return;

      if (result is ConfirmProofResult) {
        await uploadAndSendImageProof(
          selectedTask,
          result.imagePath,
          targetBuddyUuids: result.selectedBuddyUuids,
          customProofText: result.caption,
        );
      } else if (result is String) {
        await uploadAndSendImageProof(selectedTask, result);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gallery error: $e')),
      );
    }
  }

  Future<void> uploadAndSendImageProof(
    UserTask selectedTask,
    String imagePath, {
    List<String>? targetBuddyUuids,
    String? customProofText,
  }) async {
    final myUuid = currentUserUuid;
    if (myUuid.isEmpty || _blockIfAlreadyLockedInThisChat(selectedTask)) return;

    final proofText =
        (customProofText != null && customProofText.trim().isNotEmpty)
        ? customProofText.trim()
        : 'Here is my proof for ${selectedTask.title}';

    final proofMsg = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      senderId: myUuid,
      text: proofText,
      timestamp: DateTime.now(),
      imagePath: imagePath,
      taskId: selectedTask.taskId,
      taskCategory: selectedTask.category,
      taskTitle: selectedTask.title,
      proofStatus: ProofStatus.pending,
    );

    setState(() {
      widget.chatRoom.messages.add(proofMsg);
    });
    scrollToBottom();

    try {
      final s3Key = await streakProofService.submitProof(
        uuid: myUuid,
        taskId: selectedTask.taskId,
        imagePath: imagePath,
      );

      await streakProofService.sendStreakMessage(
        senderUuid: myUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
        messageText: proofText,
        messageType: 'proof_pending',
        streakSnapshot: widget.chatRoom.currentStreak,
        imagePath: imagePath,
        proofImageKey: s3Key,
        taskId: selectedTask.taskId,
        taskCategory: selectedTask.category,
        taskTitle: selectedTask.title,
        proofStatus: ProofStatus.pending,
      );

      int extraSentCount = 0;
      if (targetBuddyUuids != null) {
        for (final otherBuddyUuid in targetBuddyUuids) {
          if (otherBuddyUuid != widget.chatRoom.buddyUuid &&
              otherBuddyUuid.isNotEmpty) {
            await streakProofService.sendStreakMessage(
              senderUuid: myUuid,
              buddyUuid: otherBuddyUuid,
              messageText: proofText,
              messageType: 'proof_pending',
              streakSnapshot: 0,
              proofImageKey: s3Key,
              taskId: selectedTask.taskId,
              taskCategory: selectedTask.category,
              taskTitle: selectedTask.title,
              proofStatus: ProofStatus.pending,
            );
            extraSentCount++;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        proofMsg.proofImageKey = s3Key;
      });

      final sentText = extraSentCount > 0
          ? 'Proof sent to ${extraSentCount + 1} buddies! Waiting for approval.'
          : 'Proof uploaded to AWS! Waiting for buddy approval.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sentText)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        widget.chatRoom.messages.remove(proofMsg);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> openLockedTimerProof(UserTask selectedTask) async {
    final myUuid = currentUserUuid;
    if (myUuid.isEmpty || _blockIfAlreadyLockedInThisChat(selectedTask)) return;

    final hasPresetTag =
        selectedTask.timerMinutes != null && selectedTask.timerMinutes! > 0;

    int? chosenSeconds = hasPresetTag
        ? selectedTask.timerMinutes! * 60
        : null;

    chosenSeconds ??= await QuickProofHelper.showTimerPresetDialog(
      context,
      selectedTask.title,
    );
    if (chosenSeconds == null || chosenSeconds <= 0 || !mounted) return;

    final options = await buildBuddyOptions(selectedTask.taskId);
    if (!mounted) return;

    final eligibleOptions = options
        .where((o) => !o.alreadyApprovedToday && o.buddyUuid.isNotEmpty)
        .toList();

    List<String> targetBuddies = [widget.chatRoom.buddyUuid];

    if (hasPresetTag) {
      if (eligibleOptions.isNotEmpty) {
        targetBuddies = eligibleOptions.map((o) => o.buddyUuid).toList();
      }
    } else if (eligibleOptions.length > 1) {
      final pickedBuddies = await _showTimerBuddyPickerDialog(
        selectedTask.title,
        eligibleOptions,
      );
      if (pickedBuddies == null || pickedBuddies.isEmpty || !mounted) return;
      targetBuddies = pickedBuddies;
    }

    final completed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FocusTimerScreen(
          userUuid: myUuid,
          taskId: selectedTask.taskId,
          taskTitle: selectedTask.title,
          taskCategory: selectedTask.category,
          durationMinutes: (chosenSeconds! / 60).ceil(),
          durationSeconds: chosenSeconds,
          targetBuddyUuids: targetBuddies,
          isAutoApprove: hasPresetTag,
        ),
      ),
    );

    if (completed == true && mounted) {
      if (hasPresetTag) {
        setState(() {
          selectedTask.isCompletedToday = true;
        });

        // if auto-approved, check kung tapos na both users lahat ng tasks 
        try {
          final myTasks = await TasksService().getTasks(userUuid: myUuid);
          final buddyTasks = await TasksService().getTasks(
            userUuid: widget.chatRoom.buddyUuid,
          );
          if (_areAllTodayTasksCompleted(myTasks) &&
              _areAllTodayTasksCompleted(buddyTasks)) {
            await streakProofService.recordCompletion(
              uuid: myUuid,
              buddyUuid: widget.chatRoom.buddyUuid,
            );
          }
        } catch (_) {}
      }
      await refreshChatSilently();
    }
  }

  Future<List<String>?> _showTimerBuddyPickerDialog(
    String taskTitle,
    List<ProofBuddyOption> eligibleOptions,
  ) {
    final selectedUuids = <String>{widget.chatRoom.buddyUuid};

    return showDialog<List<String>>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final allSelected = selectedUuids.length == eligibleOptions.length;

            return AlertDialog(
              title: const Text('Send Timer Proof To...'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Task: $taskTitle',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Select All Eligible Buddies',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      value: allSelected,
                      activeColor: Colors.green,
                      onChanged: (val) {
                        setDialogState(() {
                          selectedUuids.clear();
                          if (val == true) {
                            for (final opt in eligibleOptions) {
                              selectedUuids.add(opt.buddyUuid);
                            }
                          }
                        });
                      },
                    ),
                    const Divider(),
                    ...eligibleOptions.map((opt) {
                      final isCurrentChat =
                          opt.buddyUuid == widget.chatRoom.buddyUuid;
                      return CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          isCurrentChat
                              ? '${opt.buddyName} (Current Chat)'
                              : opt.buddyName,
                        ),
                        value: selectedUuids.contains(opt.buddyUuid),
                        activeColor: Colors.green,
                        onChanged: (val) {
                          setDialogState(() {
                            if (val == true) {
                              selectedUuids.add(opt.buddyUuid);
                            } else {
                              selectedUuids.remove(opt.buddyUuid);
                            }
                          });
                        },
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: selectedUuids.isEmpty
                      ? null
                      : () => Navigator.pop(ctx, selectedUuids.toList()),
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  bool _areAllTodayTasksCompleted(List<dynamic> tasks) {
    final now = WorldTimeService.currentManilaTime;
    final todayTasks = tasks.where((t) {
      if (t.isStepTask) return false;
      final due = t.dueDate?.toLocal();
      if (due == null) return true;
      return due.year == now.year &&
          due.month == now.month &&
          due.day == now.day;
    }).toList();

    return todayTasks.isNotEmpty && todayTasks.every((t) => t.isCompleted);
  }

  Future<void> handleApproval(ChatMessage msg, bool isApproved) async {
    final myUuid = currentUserUuid;
    if (myUuid.isEmpty) return;

    final lockKey = '${msg.id}_${msg.taskId ?? ''}';
    if (_processingApprovalIds.contains(lockKey)) return;
    _processingApprovalIds.add(lockKey);

    final previousStatus = msg.proofStatus;

    try {
      if (!isApproved) {
        setState(() {
          msg.proofStatus = ProofStatus.rejected;
        });
        try {
          await streakProofService.sendStreakMessage(
            senderUuid: myUuid,
            buddyUuid: widget.chatRoom.buddyUuid,
            messageText:
                'Rejected ${widget.chatRoom.buddyName}\'s proof. Please send a clearer one!',
            messageType: 'proof_rejected',
            streakSnapshot: widget.chatRoom.currentStreak,
            taskId: msg.taskId,
          );
        } catch (e) {
          debugPrint('Failed to save rejection message: $e');
        }
        return;
      }

      setState(() {
        for (final m in widget.chatRoom.messages) {
          if (m.id == msg.id ||
              (msg.taskId != null &&
                  msg.taskId!.isNotEmpty &&
                  m.taskId == msg.taskId &&
                  m.proofStatus == ProofStatus.pending)) {
            m.proofStatus = ProofStatus.approved;
          }
        }
        widget.chatRoom.bothVerifiedToday = true;
      });

      if (msg.taskId != null && msg.taskId!.isNotEmpty) {
        await streakProofService.approveProof(
          taskOwnerUuid: msg.senderId,
          taskId: msg.taskId!,
          approverFriendUuid: myUuid,
        );

        //incomplete lang if another buddy was di pa talaga approved sa lahat
        try {
          final ownerTasks = await TasksService().getTasks(
            userUuid: msg.senderId,
          );
          final matchingTask = ownerTasks.firstWhere(
            (t) => t.taskId == msg.taskId,
          );
          final friendsProvider = context.read<FriendsProvider>();
          if (friendsProvider.acceptedFriends.isEmpty) {
            await friendsProvider.loadFriends(myUuid);
          }
          final otherBuddies = friendsProvider.acceptedFriends
              .where(
                (f) =>
                    f.friendUuid.isNotEmpty &&
                    f.friendUuid != msg.senderId &&
                    f.friendUuid != myUuid,
              )
              .toList();

          bool allSentBuddiesApproved = true;
          final now = WorldTimeService.currentManilaTime;

          for (final b in otherBuddies) {
            final bMsgs = await streakProofService.fetchStreakMessages(
              userUuid: msg.senderId,
              buddyUuid: b.friendUuid,
              limit: 25,
            );

            final wasSentToThisBuddy = bMsgs.any((m) {
              final ts = m.timestamp.toLocal();
              final sameDay =
                  ts.year == now.year &&
                  ts.month == now.month &&
                  ts.day == now.day;
              return m.senderId == msg.senderId &&
                  sameDay &&
                  m.taskId == msg.taskId &&
                  m.proofStatus != ProofStatus.none;
            });

            if (!wasSentToThisBuddy) continue;

            final approvedByThisBuddy = bMsgs.any((m) {
              final ts = m.timestamp.toLocal();
              final sameDay =
                  ts.year == now.year &&
                  ts.month == now.month &&
                  ts.day == now.day;
              return m.senderId == msg.senderId &&
                  sameDay &&
                  m.taskId == msg.taskId &&
                  m.proofStatus == ProofStatus.approved;
            });

            if (!approvedByThisBuddy) {
              allSentBuddiesApproved = false;
              break;
            }
          }

          if (!allSentBuddiesApproved && matchingTask.isCompleted) {
            await TasksService().updateTaskStatus(
              task: matchingTask,
              isCompleted: false,
            );
          }
        } catch (_) {}
      }

      // check if BOTH task owner tsaka buddy complete na sa lahat
      final latestOwnerTasks = await TasksService().getTasks(
        userUuid: msg.senderId,
      );
      final latestMyTasks = await TasksService().getTasks(
        userUuid: myUuid,
      );

      final ownerAllDone = _areAllTodayTasksCompleted(latestOwnerTasks);
      final buddyAllDone = _areAllTodayTasksCompleted(latestMyTasks);

      int snapshotStreak = widget.chatRoom.currentStreak;

      if (ownerAllDone && buddyAllDone) {
        final senderStreak = await streakProofService.recordCompletion(
          uuid: msg.senderId,
          buddyUuid: myUuid,
        );
        snapshotStreak = senderStreak.currentStreak;
      }

      final myStreak = await streakProofService.fetchStreak(
        myUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );

      if (!mounted) return;
      setState(() {
        streakData = myStreak;
        widget.chatRoom.currentStreak = myStreak.currentStreak;
      });

      await streakProofService.sendStreakMessage(
        senderUuid: myUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
        messageText: 'Approved ${widget.chatRoom.buddyName}\'s proof!',
        messageType: 'proof_approved',
        streakSnapshot: snapshotStreak,
        taskId: msg.taskId,
      );

      await refreshChatSilently();

      if (!mounted) return;
      final feedbackText = (ownerAllDone && buddyAllDone)
          ? 'Approved ${widget.chatRoom.buddyName}\'s proof! Both completed all tasks — streak updated!'
          : 'Approved ${widget.chatRoom.buddyName}\'s proof! Waiting for both task lists to finish for streak.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(feedbackText)),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          msg.proofStatus = previousStatus;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      _processingApprovalIds.remove(lockKey);
    }
  }

  Future<void> handleNudge() async {
    await sendText(
      '👋 Hey ${widget.chatRoom.buddyName}, don\'t forget to submit today\'s proof!',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Nudged ${widget.chatRoom.buddyName}!')),
    );
  }

  Future<void> handleStreakFreeze() async {
    final myUuid = currentUserUuid;
    if (myUuid.isEmpty) return;

    setState(() {
      _isStreakActionLoading = true;
    });
    try {
      final result = await streakProofService.applyFreeze(
        myUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );
      if (!mounted) return;
      setState(() {
        streakData = result.streak;
        widget.chatRoom.currentStreak = result.streak.currentStreak;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isStreakActionLoading = false;
        });
      }
    }
  }

  Future<void> handleStreakRestore() async {
    final myUuid = currentUserUuid;
    if (myUuid.isEmpty) return;

    setState(() {
      _isStreakActionLoading = true;
    });
    try {
      final result = await streakProofService.applyRestore(
        myUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );
      if (!mounted) return;
      setState(() {
        streakData = result.streak;
        widget.chatRoom.currentStreak = result.streak.currentStreak;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isStreakActionLoading = false;
        });
      }
    }
  }

  String _formatDateHeader(DateTime dt) {
    final local = dt.toLocal();
    final now = WorldTimeService.currentManilaTime;
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(local.year, local.month, local.day);
    final diff = today.difference(msgDay).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  bool _isDifferentDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year != lb.year || la.month != lb.month || la.day != lb.day;
  }

  @override
  Widget build(BuildContext context) {
    final myUuid = currentUserUuid;

    Widget chatBodyContent = ListView.builder(
      controller: _scrollController,
      itemCount: widget.chatRoom.messages.length,
      itemBuilder: (context, index) {
        final currentMsg = widget.chatRoom.messages[index];
        final isMe = myUuid.isNotEmpty && currentMsg.senderId == myUuid;

        final showDateHeader = index == 0 ||
            _isDifferentDay(
              widget.chatRoom.messages[index - 1].timestamp,
              currentMsg.timestamp,
            );

        final bubble = ProofMessageBubble(
          message: currentMsg,
          isMe: isMe,
          onApprove: () {
            handleApproval(currentMsg, true);
          },
          onReject: () {
            handleApproval(currentMsg, false);
          },
        );

        if (!showDateHeader) return bubble;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _formatDateHeader(currentMsg.timestamp),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                  ),
                ),
              ),
            ),
            bubble,
          ],
        );
      },
    );

    if (_isLoadingMessages) {
      chatBodyContent = const Center(
        child: CircularProgressIndicator(),
      );
    }

    return Scaffold(
      appBar: StreakChatHeader(
        chatRoom: widget.chatRoom,
        streakData: streakData,
        isStreakActionLoading: _isStreakActionLoading,
        onNudgePressed: () {
          handleNudge();
        },
        onFreezePressed: () {
          handleStreakFreeze();
        },
        onRestorePressed: () {
          handleStreakRestore();
        },
      ),
      body: Column(
        children: [
          Expanded(
            child: chatBodyContent,
          ),
          ChatInputBar(
            userTasks: myDailyTasks,
            approvedTaskIdsForBuddy: _approvedTaskIdsInThisChat,
            pendingTaskIdsForBuddy: _pendingTaskIdsInThisChat,
            onSendText: sendText,
            onCameraProofTap: takeProofPicture,
            onGalleryProofTap: pickGalleryProof,
            onTimerProofTap: openLockedTimerProof,
          ),
        ],
      ),
    );
  }
}