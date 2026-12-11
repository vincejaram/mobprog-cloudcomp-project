import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/services/world_time_service.dart';
import '../../../models/chat.dart';
import '../../../models/task_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../proof/screens/confirm_proof_screen.dart';
import '../../proof/screens/take_picture_screen.dart';
import '../../proof/screens/focus_timer_screen.dart';
import '../../proof/widgets/quick_proof_helper.dart';
import '../../friends/providers/friends_provider.dart';
import '../../tasks/services/tasks_service.dart';
import '../../proof/services/streak_proof_service.dart';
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
  //here naka-save yung live streak info from aws
  StreakData? streakData;
  bool _isLoadingMessages = false;
  bool _isStreakActionLoading = false;
  //timer para mag-auto refresh yung chat every few secs
  Timer? _chatRefreshTimer;

  //kunin uuid ng current user, fallback sa dummy id pag wala
  String get currentUserUuid {
    var uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid != null && uuid.isNotEmpty) {
      return uuid;
    }
    return DummyChatData.currentUserId;
  }

  //latest proof status ng specific task SA CHAT NA TO lang (by current user today)
  ProofStatus _latestMyTaskProofStatusInChat(
    List<ChatMessage> messages,
    String taskId,
  ) {
    final now = WorldTimeService.currentManilaTime;
    for (int i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      final isMine =
          m.senderId == currentUserUuid ||
          m.senderId == DummyChatData.currentUserId;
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

  // true kung APPROVED or PENDING pa latest proof ng task sa specific chat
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
    //cancel timer pag umalis sa chat screen para di mag-leak sa background
    _chatRefreshTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  // getting real daily tasks ng user from TasksService
  Future<void> _syncDailyTasks(String uuid) async {
    try {
      final apiTasks = await TasksService().getTasks(userUuid: uuid);
      if (mounted == false) return;
      List<UserTask> loadedTasks = [];
      for (var t in apiTasks) {
        // skip step tasks since may sarili nang proof system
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

  //poll sa aws every 4 seconds para regular update for bagong chat or proof ni buddy
  void startChatAutoRefresh() {
    _chatRefreshTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      refreshChatSilently();
    });
  }

  //background reload lang para di lumabas yung loading circle every 4 secs
  void refreshChatSilently() async {
    var uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid == null || uuid.isEmpty) {
      return;
    }

    try {
      var fetchedMessages = await streakProofService.fetchStreakMessages(
        userUuid: uuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );
      var fetchedStreak = await streakProofService.fetchStreak(
        uuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );

      if (mounted == false) return;

      int oldCount = widget.chatRoom.messages.length;
      setState(() {
        streakData = fetchedStreak;
        widget.chatRoom.currentStreak = fetchedStreak.currentStreak;
        if (fetchedMessages.isNotEmpty) {
          widget.chatRoom.messages = fetchedMessages;
        }
      });

      //scroll pababa lang pag may nadagdag na bagong message
      if (fetchedMessages.length > oldCount) {
        scrollToBottom();
      }
    } catch (e) {
      debugPrint('Background chat refresh note: $e');
    }
  }

  //load streak data tas chat history pag bukas ng room
  void loadInitialData() async {
    var uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid == null || uuid.isEmpty) {
      return;
    }

    _loadedTasksForUserUuid = uuid;

    setState(() {
      _isLoadingMessages = true;
    });

    //sabay-sabay i-load tasks, streak, at messages para mas mabilis magbukas screen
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

      if (mounted == false) return;

      final apiTasks = results[0];
      if (apiTasks is List) {
        List<UserTask> loadedTasks = [];
        for (var t in apiTasks) {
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

  //auto scroll sa pinakababa pag may bagong message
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

  //send normal text message then save sa aws
  Future<void> sendText(String text) async {
    var trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }

    //tempMsg muna para lumabas agad sa screen bago pa matapos yung api call
    var tempMsg = ChatMessage(
      id: DateTime.now().toString(),
      senderId: currentUserUuid,
      text: trimmed,
      timestamp: DateTime.now(),
    );

    setState(() {
      widget.chatRoom.messages.add(tempMsg);
    });
    scrollToBottom();

    try {
      var savedMsg = await streakProofService.sendStreakMessage(
        senderUuid: currentUserUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
        messageText: trimmed,
        messageType: 'text',
        streakSnapshot: widget.chatRoom.currentStreak,
      );
      if (mounted == false) return;
      //change tempMsg to actual from db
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

  //used para kunin list ng accepted buddies na pwede ring pag-sendan ng same proof (naka-disable pag pending o approved na sa chat nila today)
  Future<List<ProofBuddyOption>> buildBuddyOptions(String taskId) async {
    List<ProofBuddyOption> options = [
      ProofBuddyOption(
        buddyUuid: widget.chatRoom.buddyUuid,
        buddyName: widget.chatRoom.buddyName,
        alreadyApprovedToday: isTaskLockedInChat(
          widget.chatRoom.messages,
          taskId,
        ),
      ),
    ];

    try {
      final friendsProvider = context.read<FriendsProvider>();
      if (friendsProvider.acceptedFriends.isEmpty &&
          !friendsProvider.isLoadingFriends) {
        await friendsProvider.loadFriends(currentUserUuid);
      }
      var friends = friendsProvider.acceptedFriends;
      for (var f in friends) {
        if (f.friendUuid != widget.chatRoom.buddyUuid &&
            f.friendUuid != currentUserUuid) {
          bool lockedInOtherChat = false;
          try {
            var otherMsgs = await streakProofService.fetchStreakMessages(
              userUuid: currentUserUuid,
              buddyUuid: f.friendUuid,
              limit: 25,
            );
            lockedInOtherChat = isTaskLockedInChat(otherMsgs, taskId);
          } catch (_) {
            //ignore kung di ma-fetch yung ibang chat
          }

          options.add(
            ProofBuddyOption(
              buddyUuid: f.friendUuid,
              buddyName: f.friendUsername,
              alreadyApprovedToday: lockedInOtherChat,
            ),
          );
        }
      }
    } catch (_) {
      //ignore pag wala pang loaded friends sa provider
    }
    return options;
  }

  //open camera para mag-pic ng proof tas forward sa ConfirmProofScreen -> upload sa s3 at chat
  void takeProofPicture(UserTask selectedTask) async {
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

    var options = await buildBuddyOptions(selectedTask.taskId);
    if (mounted == false) return;
    final CameraDescription cameraToUse = activeCamera;

    var result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (context) => TakePictureScreen(
          camera: cameraToUse,
          buddyOptions: options,
          currentBuddyUuid: widget.chatRoom.buddyUuid,
          initialCaption: 'Here is my proof for ${selectedTask.title}',
        ),
      ),
    );

    if (result == null || mounted == false) return;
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

  //pili ng existing photo sa gallery tas pasa sa ConfirmProofScreen para ma-compress bago i-send
  void pickGalleryProof(UserTask selectedTask) async {
    if (_blockIfAlreadyLockedInThisChat(selectedTask)) return;

    try {
      var picker = ImagePicker();
      var picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null || mounted == false) return;

      var options = await buildBuddyOptions(selectedTask.taskId);
      if (mounted == false) return;

      var result = await Navigator.of(context).push<dynamic>(
        MaterialPageRoute(
          builder: (context) => ConfirmProofScreen(
            imagePath: picked.path,
            buddyOptions: options,
            currentBuddyUuid: widget.chatRoom.buddyUuid,
            //default editable text para sa proof
            initialCaption: 'Here is my proof for ${selectedTask.title}',
          ),
        ),
      );

      if (result == null || mounted == false) return;

      if (result is ConfirmProofResult) {
        await uploadAndSendImageProof(
          selectedTask,
          result.imagePath,
          targetBuddyUuids: result.selectedBuddyUuids,
          // na-edit na caption from sa confirmproofscreen
          customProofText: result.caption,
        );
      } else if (result is String) {
        await uploadAndSendImageProof(selectedTask, result);
      }
    } catch (e) {
      if (mounted == false) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gallery error: $e')),
      );
    }
  }

  //shared helper para sa camera at gallery image upload (pwede rin i-send sa multiple buddies)
  Future<void> uploadAndSendImageProof(
    UserTask selectedTask,
    String imagePath, {
    List<String>? targetBuddyUuids,
    String? customProofText,
  }) async {
    if (_blockIfAlreadyLockedInThisChat(selectedTask)) return;

    // using custom text kung na-edit ng user
    var proofText =
        (customProofText != null && customProofText.trim().isNotEmpty)
        ? customProofText.trim()
        : 'Here is my proof for ${selectedTask.title}';
    ChatMessage proofMsg = ChatMessage(
      id: DateTime.now().toString(),
      senderId: currentUserUuid,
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
      //upload muna sa s3 isang beses para makuha yung s3Key
      var s3Key = await streakProofService.submitProof(
        uuid: currentUserUuid,
        taskId: selectedTask.taskId,
        imagePath: imagePath,
      );

      // save sa chat messages table
      await streakProofService.sendStreakMessage(
        senderUuid: currentUserUuid,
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

      // kung may iba pang piniling buddies sa ConfirmProofScreen, sending din same s3Key sa chat nila
      int extraSentCount = 0;
      if (targetBuddyUuids != null) {
        for (var otherBuddyUuid in targetBuddyUuids) {
          if (otherBuddyUuid != widget.chatRoom.buddyUuid &&
              otherBuddyUuid.isNotEmpty) {
            await streakProofService.sendStreakMessage(
              senderUuid: currentUserUuid,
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

      if (mounted == false) return;
      setState(() {
        proofMsg.proofImageKey = s3Key;
      });

      var sentText = 'Proof uploaded to AWS! Waiting for buddy approval.';
      if (extraSentCount > 0) {
        sentText =
            'Proof sent to ${extraSentCount + 1} buddies! Waiting for approval.';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sentText)),
      );
    } catch (e) {
      if (mounted == false) return;
      setState(() {
        widget.chatRoom.messages.remove(proofMsg);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> openLockedTimerProof(UserTask selectedTask) async {
    if (_blockIfAlreadyLockedInThisChat(selectedTask)) return;

    //auto-approve if set timer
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
      // pag auto-approve, sync sa lahat ng eligible buddies
      if (eligibleOptions.isNotEmpty) {
        targetBuddies = eligibleOptions.map((o) => o.buddyUuid).toList();
      }
    } else if (eligibleOptions.length > 1) {
      // option din i-send sa all or ibang buddies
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
          userUuid: currentUserUuid,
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
      }
      refreshChatSilently();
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

  //pag approve/reject cinlick, update status then save sa aws para di mag-reset pag nag-auto refresh
  void handleApproval(ChatMessage msg, bool isApproved) async {
    bool isDummyMessage = false;
    if (msg.senderId.startsWith('user_buddy_')) {
      isDummyMessage = true;
    }
    if (msg.taskId != null && msg.taskId!.startsWith('t_buddy_')) {
      isDummyMessage = true;
    }

    if (isApproved == false) {
      setState(() {
        msg.proofStatus = ProofStatus.rejected;
      });
      if (isDummyMessage == false) {
        try {
          await streakProofService.sendStreakMessage(
            senderUuid: currentUserUuid,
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
      }
      return;
    }

    setState(() {
      msg.proofStatus = ProofStatus.approved;
      widget.chatRoom.bothVerifiedToday = true;
    });

    try {
      if (isDummyMessage == false &&
          msg.taskId != null &&
          msg.taskId!.isNotEmpty) {
        await streakProofService.approveProof(
          taskOwnerUuid: msg.senderId,
          taskId: msg.taskId!,
          approverFriendUuid: currentUserUuid,
        );

        // Check if ALL accepted buddies of the task owner have approved this task today;
        // if not all have approved yet, keep isCompleted = false on the Task Screen
        try {
          final ownerTasks = await TasksService().getTasks(
            userUuid: msg.senderId,
          );
          final matchingTask = ownerTasks.firstWhere(
            (t) => t.taskId == msg.taskId,
          );
          final friendsProvider = context.read<FriendsProvider>();
          final otherBuddies = friendsProvider.acceptedFriends
              .where(
                (f) =>
                    f.friendUuid.isNotEmpty &&
                    f.friendUuid != msg.senderId &&
                    f.friendUuid != currentUserUuid,
              )
              .toList();

          bool allApproved = true;
          for (final b in otherBuddies) {
            final bMsgs = await streakProofService.fetchStreakMessages(
              userUuid: msg.senderId,
              buddyUuid: b.friendUuid,
              limit: 25,
            );
            final now = WorldTimeService.currentManilaTime;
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
              allApproved = false;
              break;
            }
          }

          if (!allApproved && matchingTask.isCompleted) {
            await TasksService().updateTaskStatus(
              task: matchingTask,
              isCompleted: false,
            );
          }
        } catch (_) {
          // Ignore if cross-user task check is restricted
        }
      }

      int latestStreak = widget.chatRoom.currentStreak;
      if (currentUserUuid != DummyChatData.currentUserId &&
          isDummyMessage == false) {
        final senderStreak = await streakProofService.recordCompletion(
          uuid: msg.senderId,
          buddyUuid: currentUserUuid,
        );

        final myStreak = await streakProofService.fetchStreak(
          currentUserUuid,
          buddyUuid: widget.chatRoom.buddyUuid,
        );
        latestStreak = myStreak.currentStreak;

        if (mounted == false) return;
        setState(() {
          streakData = myStreak;
          widget.chatRoom.currentStreak = latestStreak;
        });

        await streakProofService.sendStreakMessage(
          senderUuid: currentUserUuid,
          buddyUuid: widget.chatRoom.buddyUuid,
          messageText: 'Approved ${widget.chatRoom.buddyName}\'s proof!',
          messageType: 'proof_approved',
          streakSnapshot: senderStreak.currentStreak,
          taskId: msg.taskId,
        );
      }

      // confirmation message sa chat
      if (isDummyMessage == false) {
        await streakProofService.sendStreakMessage(
          senderUuid: currentUserUuid,
          buddyUuid: widget.chatRoom.buddyUuid,
          messageText: 'Approved ${widget.chatRoom.buddyName}\'s proof!',
          messageType: 'proof_approved',
          streakSnapshot: latestStreak,
          taskId: msg.taskId,
        );
      }

      if (mounted == false) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Approved ${widget.chatRoom.buddyName}\'s proof!'),
        ),
      );
    } catch (e) {
      if (mounted == false) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  //send reminder message to buddy
  void handleNudge() async {
    await sendText(
      '👋 Hey ${widget.chatRoom.buddyName}, don\'t forget to submit today\'s proof!',
    );
    if (mounted == false) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Nudged ${widget.chatRoom.buddyName}!')),
    );
  }

  //using streak freeze para di maputol streak
  void handleStreakFreeze() async {
    setState(() {
      _isStreakActionLoading = true;
    });
    try {
      var result = await streakProofService.applyFreeze(
        currentUserUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );
      if (mounted == false) return;
      setState(() {
        streakData = result.streak;
        widget.chatRoom.currentStreak = result.streak.currentStreak;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );
    } catch (e) {
      if (mounted == false) return;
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

  //for restore pag may restore balance pa
  void handleStreakRestore() async {
    setState(() {
      _isStreakActionLoading = true;
    });
    try {
      var result = await streakProofService.applyRestore(
        currentUserUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );
      if (mounted == false) return;
      setState(() {
        streakData = result.streak;
        widget.chatRoom.currentStreak = result.streak.currentStreak;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );
    } catch (e) {
      if (mounted == false) return;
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

  // format date header sa pagitan ng mga araw sa chat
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
    //circle loading spinner
    Widget chatBodyContent = ListView.builder(
      controller: _scrollController,
      itemCount: widget.chatRoom.messages.length,
      itemBuilder: (context, index) {
        var currentMsg = widget.chatRoom.messages[index];
        //check kung me nag-send para right aligned yung bubble
        bool isMe = false;
        if (currentMsg.senderId == currentUserUuid ||
            currentMsg.senderId == DummyChatData.currentUserId) {
          isMe = true;
        }

        bool showDateHeader = index == 0 ||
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

    if (_isLoadingMessages == true) {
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