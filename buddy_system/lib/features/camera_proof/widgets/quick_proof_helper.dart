import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/services/world_time_service.dart';
import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
import '../../friends/providers/friends_provider.dart';
import '../../chat/services/streak_proof_service.dart';
import '../../tasks/services/tasks_service.dart';
import '../screens/confirm_proof_screen.dart';
import '../screens/take_picture_screen.dart';

class QuickProofHelper {
  // check kung available/allowed yung camera sa device o browser
  static Future<bool> _isCameraAvailable() async {
    try {
      var cameras = await availableCameras();
      return cameras.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  //seeing kung approved na ng lahat ng accepted streakmates yung task for the day
  static Future<Set<String>> _getTasksApprovedByAllStreakmates(
    String userUuid,
    List<String> buddyUuids,
    List<UserTask> tasks,
  ) async {
    final approvedByAll = <String>{};
    if (buddyUuids.isEmpty || tasks.isEmpty) return approvedByAll;

    final service = StreakProofService();
    final now = WorldTimeService.currentManilaTime;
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
      var everyBuddyApproved = true;
      for (final buddyUuid in buddyUuids) {
        final msgs = messagesByBuddy[buddyUuid] ?? [];
        final approvedForBuddy = msgs.any((m) {
          final isMine = m.senderId == userUuid ||
              m.senderId == DummyChatData.currentUserId;
          final isToday = m.timestamp.year == now.year &&
              m.timestamp.month == now.month &&
              m.timestamp.day == now.day;
          return isMine &&
              isToday &&
              m.taskId == task.taskId &&
              m.proofStatus == ProofStatus.approved;
        });
        if (!approvedForBuddy) {
          everyBuddyApproved = false;
          break;
        }
      }
      if (everyBuddyApproved) {
        approvedByAll.add(task.taskId);
      }
    }

    return approvedByAll;
  }

  //entry point para sa quick proof button sa home screen (or kahit saan)
  static void startQuickProofFlow(BuildContext context) async {
    var userUuid = DummyChatData.currentUserId;
    var loggedUuid = context.read<AuthProvider>().currentUser?.uuid;
    if (loggedUuid != null && loggedUuid.isNotEmpty){
      userUuid = loggedUuid;
    }

    var friendsProvider = context.read<FriendsProvider>();
    if (friendsProvider.acceptedFriends.isEmpty && friendsProvider.isLoadingFriends == false) {
      await friendsProvider.loadFriends(userUuid);
    }

    if (context.mounted == false) return;

    //load real tasks ng user from TasksService para hindi dummy tasks yung nasa Send to All
    List<UserTask> tasks = [];
    try {
      var apiTasks = await TasksService().getTasks(userUuid: userUuid);
      for (var t in apiTasks) {
        if (t.isStepTask) continue;
        tasks.add(
          UserTask(
            taskId: t.taskId,
            title: t.title,
            category: t.category,
            isCompletedToday: t.isCompleted,
          ),
        );
      }
    } catch (_) {
      tasks = DummyChatData.getDummyUserTasks();
    }

    //para malaman kung aling tasks yung approved na ng lahat ng streakmates
    final buddyUuids = friendsProvider.acceptedFriends
        .map((f) => f.friendUuid)
        .where((id) => id.isNotEmpty && id != userUuid)
        .toList();
    final approvedByAllTaskIds = await _getTasksApprovedByAllStreakmates(
      userUuid,
      buddyUuids,
      tasks,
    );

    if (context.mounted == false) return;
    openTaskPicker(
      context,
      userUuid,
      tasks,
      approvedByAllTaskIds: approvedByAllTaskIds,
    );
  }

  //step 1: pili muna ng daily task
  static void openTaskPicker(
    BuildContext context,
    String userUuid,
    List<UserTask> tasks, {
    Set<String> approvedByAllTaskIds = const {},
  }) {
    final rootContext = Navigator.of(context, rootNavigator: true).context;

    showDialog(
      context: rootContext,
      useRootNavigator: true,
      builder: (ctx) {
        Widget content = Text('No daily tasks set yet. Add tasks first!');
        if (tasks.isNotEmpty) {
          content = ListView.builder(
            shrinkWrap: true,
            itemCount: tasks.length,
            itemBuilder: (context, index) {
              var task = tasks[index];
              //check icon, disabled tap lang kung approved na ng lahat ng streakmates
              final isApprovedByAll = approvedByAllTaskIds.contains(task.taskId);

              return ListTile(
                enabled: !isApprovedByAll,
                leading: Icon(
                  isApprovedByAll
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: isApprovedByAll ? Colors.green : Colors.deepOrange,
                ),
                title: Text(task.title),
                subtitle: Text(
                  isApprovedByAll
                      ? '${task.category} • Approved by all streakmates'
                      : task.category,
                ),
                onTap: isApprovedByAll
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
          title: Text('Select Daily Task for Proof'),
          content: SizedBox(
            width: double.maxFinite,
            child: content,
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx, rootNavigator: true).pop();
              },
              child: Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  //step 2: pili ng proof option (naka-disable camera pag blocked sa browser/device)
  static Future<void> openProofTypeDialog(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    var canUseCamera = await _isCameraAvailable();
    if (rootContext.mounted == false) return;

    showDialog(
      context: rootContext,
      useRootNavigator: true,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Choose Proof Type'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                enabled: canUseCamera,
                leading: Icon(
                  canUseCamera ? Icons.camera_alt : Icons.no_photography_outlined,
                  color: canUseCamera ? Colors.deepOrange : Colors.grey,
                ),
                title: Text('Camera Photo'),
                subtitle: Text(
                  canUseCamera
                      ? 'Take a live picture now'
                      : 'Camera blocked or unavailable',
                ),
                onTap: canUseCamera == false
                    ? null
                    : () {
                        Navigator.of(ctx, rootNavigator: true).pop();
                        pickFromCamera(rootContext, userUuid, selectedTask);
                      },
              ),
              ListTile(
                leading: Icon(Icons.photo_library, color: Colors.purple),
                title: Text('Upload from Gallery'),
                subtitle: Text('Pick an existing photo'),
                onTap: () {
                  Navigator.of(ctx, rootNavigator: true).pop();
                  pickFromGallery(rootContext, userUuid, selectedTask);
                },
              ),
              ListTile(
                leading: Icon(Icons.timer, color: Colors.green),
                title: Text('In-App Focus Timer'),
                subtitle: Text('Locked timer until finished'),
                onTap: () {
                  Navigator.of(ctx, rootNavigator: true).pop();
                  showDialog(
                    context: rootContext,
                    useRootNavigator: true,
                    barrierDismissible: false,
                    builder: (timerCtx) {
                      return PopScope(
                        canPop: false,
                        child: AlertDialog(
                          title: Text('Focus Timer (${selectedTask.title})'),
                          content: Text(
                            'In-app timer placeholder. Bawal i-close to hanggang matapos yung timer bago ma-send yung proof!',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () {
                                Navigator.of(timerCtx, rootNavigator: true).pop();
                              },
                              child: Text('Close Placeholder'),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx, rootNavigator: true).pop();
              },
              child: Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  //para gamitin yung existing TakePictureScreen -> ConfirmProofScreen flow
  static void pickFromCamera(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    try {
      var cameras = await availableCameras();
      if (cameras.isEmpty){
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No camera available on this device.')),
          );
        }
        return;
      }

      if (context.mounted == false) return;
      var result = await Navigator.of(context, rootNavigator: true).push<dynamic>(
        MaterialPageRoute(
          builder: (context) => TakePictureScreen(camera: cameras.first),
        ),
      );

      if (result == null || context.mounted == false) return;

      final defaultCaption = 'Here is my proof for ${selectedTask.title}';
      if (result is ConfirmProofResult) {
        openMultiBuddyDialog(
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
        openMultiBuddyDialog(
          context: context,
          userUuid: userUuid,
          selectedTask: selectedTask,
          imagePath: result,
          customProofText: defaultCaption,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Camera error: $e')),
        );
      }
    }
  }

  //pili ng image sa gallery then pasa sa ConfirmProofScreen para ma-compress at ma-edit yung proof text
  static void pickFromGallery(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    try {
      var picker = ImagePicker();
      var picked = await picker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (picked == null || context.mounted == false) return;

      // diretso sa confirmproofscreen na may editable caption bago i-send
      final defaultCaption = 'Here is my proof for ${selectedTask.title}';
      final buddyOptions = context
          .read<FriendsProvider>()
          .acceptedFriends
          .map(
            (f) => ProofBuddyOption(
              buddyUuid: f.friendUuid,
              buddyName: f.friendUsername,
            ),
          )
          .toList();

      var confirmed = await Navigator.of(context, rootNavigator: true).push<dynamic>(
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
          openMultiBuddyDialog(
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
          openMultiBuddyDialog(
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

  //step 3: pili kung sinong buddies (or all) padadalhan
  static void openMultiBuddyDialog({
    required BuildContext context,
    required String userUuid,
    required UserTask selectedTask,
    required String imagePath,
    String? preselectedBuddyUuid,
    List<String>? preselectedBuddyUuids,
    String? customProofText,
  }) {
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final rootContext = rootNavigator.context;
    var friends = context.read<FriendsProvider>().acceptedFriends;
    //list ng selected buddy uuids
    List<String> selectedUuids = [];
    if (preselectedBuddyUuids != null && preselectedBuddyUuids.isNotEmpty) {
      selectedUuids.addAll(preselectedBuddyUuids);
    } else if (preselectedBuddyUuid != null && preselectedBuddyUuid.isNotEmpty) {
      selectedUuids.add(preselectedBuddyUuid);
    } else {
      for (var f in friends) {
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
            bool allChecked = false;
            if (friends.isNotEmpty && selectedUuids.length == friends.length){
              allChecked = true;
            }

            Widget friendsArea = Text(
              'No accepted friends yet. Add buddies first to send proofs!',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            );

            if (friends.isNotEmpty) {
              friendsArea = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Select All Buddies',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    value: allChecked,
                    activeColor: Colors.deepOrange,
                    onChanged: (val) {
                      setDialogState(() {
                        selectedUuids.clear();
                        if (val == true) {
                          for (var f in friends) {
                            selectedUuids.add(f.friendUuid);
                          }
                        }
                      });
                    },
                  ),
                  Divider(),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(dialogContext).height)*0.25,
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: friends.length,
                      itemBuilder: (context, index) {
                        var friend = friends[index];
                        bool isChecked = selectedUuids.contains(friend.friendUuid);

                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(friend.friendUsername),
                          value: isChecked,
                          activeColor: Colors.deepOrange,
                          onChanged: (val) {
                            setDialogState(() {
                              if (val == true){
                                if (selectedUuids.contains(friend.friendUuid) == false) {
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
              title: Text('Send Proof To...'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Task: ${selectedTask.title}',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    SizedBox(height: (MediaQuery.sizeOf(dialogContext).height)*0.01),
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
                  child: Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepOrange,
                    minimumSize: Size(100, 40),
                  ),
                  onPressed: isSending
                      ? null
                      : () async {
                          if (selectedUuids.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text('Pick at least 1 buddy to send your proof!'),
                              ),
                            );
                            return;
                          }

                          setDialogState(() {
                            isSending = true;
                          });

                          try {
                            var service = StreakProofService();
                            //upload once sa s3 para isang s3Key lang gagamitin sa lahat ng napiling chats
                            var s3Key = await service.submitProof(
                              uuid: userUuid,
                              taskId: selectedTask.taskId,
                              imagePath: imagePath,
                            );

                            //using yung na-edit na proof text kung meron
                            var proofText = (customProofText != null &&
                                    customProofText.trim().isNotEmpty)
                                ? customProofText.trim()
                                : 'Here is my proof for ${selectedTask.title}';
                            //loop sa lahat ng napiling buddies para separate approval per chat
                            for (var buddyId in selectedUuids) {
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
                            final dialogNav =
                                Navigator.of(ctx, rootNavigator: true);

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
                                  content: Text(e.toString().replaceFirst('Exception: ', '')),
                                ),
                              );
                            }
                          }
                        },
                  child: isSending
                      ? SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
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