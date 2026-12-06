import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
import '../../friends/providers/friends_provider.dart';
import '../../chat/services/streak_proof_service.dart';
import '../screens/confirm_proof_screen.dart';
import '../screens/take_picture_screen.dart';

class QuickProofHelper {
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

    //TODO: palitan ng real user tasks galing kay ian/karl pag connected na
    var tasks = DummyChatData.getDummyUserTasks();
    openTaskPicker(context, userUuid, tasks);
  }

  // pili daily task
  static void openTaskPicker(
    BuildContext context,
    String userUuid,
    List<UserTask> tasks,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        Widget content = Text('No daily tasks set yet. Add tasks first!');
        if (tasks.isNotEmpty) {
          content = ListView.builder(
            shrinkWrap: true,
            itemCount: tasks.length,
            itemBuilder: (context, index) {
              var task = tasks[index];
              return ListTile(
                leading: Icon(Icons.check_circle_outline, color: Colors.deepOrange),
                title: Text(task.title),
                subtitle: Text(task.category),
                onTap: () {
                  Navigator.pop(ctx);
                  openProofTypeDialog(context, userUuid, task);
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
                Navigator.pop(ctx);
              },
              child: Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  // pili proof option (camera, gallery, step counter, or locked timer)
  static void openProofTypeDialog(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Choose Proof Type'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.camera_alt, color: Colors.deepOrange),
                title: Text('Camera Photo'),
                subtitle: Text('Take a live picture now'),
                onTap: () {
                  Navigator.pop(ctx);
                  pickFromCamera(context, userUuid, selectedTask);
                },
              ),
              ListTile(
                leading: Icon(Icons.photo_library, color: Colors.purple),
                title: Text('Upload from Gallery'),
                subtitle: Text('Pick an existing photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  pickFromGallery(context, userUuid, selectedTask);
                },
              ),
              ListTile(
                leading: Icon(Icons.directions_walk, color: Colors.blue),
                title: Text('Step Counter'),
                subtitle: Text('Verify steps for physical activity'),
                onTap: () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Step Counter proof for "${selectedTask.title}" - coming soon from teammates!'),
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.timer, color: Colors.green),
                title: Text('In-App Focus Timer'),
                subtitle: Text('Locked timer until finished'),
                onTap: () {
                  Navigator.pop(ctx);
                  showDialog(
                    context: context,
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
                                Navigator.pop(timerCtx);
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
                Navigator.pop(ctx);
              },
              child: Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  //using existing TakePictureScreen -> ConfirmProofScreen flow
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
      var resultPath = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (context) => TakePictureScreen(camera: cameras.first),
        ),
      );

      if (resultPath != null && context.mounted){
        openMultiBuddyDialog(
          context: context,
          userUuid: userUuid,
          selectedTask: selectedTask,
          imagePath: resultPath,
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

  //pili ng image sa gallery then pasa sa ConfirmProofScreen para ma-compress din under 4.5mb
  static void pickFromGallery(
    BuildContext context,
    String userUuid,
    UserTask selectedTask,
  ) async {
    try {
      var picker = ImagePicker();
      var picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null || context.mounted == false) return;

      var confirmedPath = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (context) => ConfirmProofScreen(imagePath: picked.path),
        ),
      );

      if (confirmedPath != null && context.mounted){
        openMultiBuddyDialog(
          context: context,
          userUuid: userUuid,
          selectedTask: selectedTask,
          imagePath: confirmedPath,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gallery error: $e')),
        );
      }
    }
  }

  // pili sinong buddies (or all) to send to + share to feed toggle if i-add later on
  static void openMultiBuddyDialog({
    required BuildContext context,
    required String userUuid,
    required UserTask selectedTask,
    required String imagePath,
    String? preselectedBuddyUuid,
  }) {
    var friends = context.read<FriendsProvider>().acceptedFriends;
    //list ng selected buddy uuids
    List<String> selectedUuids = [];
    if (preselectedBuddyUuid != null && preselectedBuddyUuid.isNotEmpty) {
      selectedUuids.add(preselectedBuddyUuid);
    } else {
      for (var f in friends) {
        selectedUuids.add(f.friendUuid);
      }
    }

    bool shareToFeed = true;
    bool isSending = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            bool allChecked = false;
            if (friends.isNotEmpty && selectedUuids.length == friends.length){
              allChecked = true;
            }

            Widget friendsArea = Text(
              'No accepted friends yet. You can still share this proof to the feed!',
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
                      maxHeight: (MediaQuery.sizeOf(context).height)*0.25,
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
                    SizedBox(height: (MediaQuery.sizeOf(context).height)*0.01),
                    friendsArea,
                    Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Share to Friends Feed'),
                      subtitle: Text('Let friends see & cheer your task'),
                      value: shareToFeed,
                      activeColor: Colors.deepOrange,
                      onChanged: (val) {
                        setDialogState(() {
                          shareToFeed = val;
                        });
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSending
                      ? null
                      : () {
                          Navigator.pop(ctx);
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
                          if (selectedUuids.isEmpty && shareToFeed == false) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Pick at least 1 buddy or turn on Share to Feed!'),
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
                              shareToFeed: shareToFeed,
                            );

                            var proofText = 'Here is my proof for ${selectedTask.title}';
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

                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Proof sent to ${selectedUuids.length} buddy(s)!',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            setDialogState(() {
                              isSending = false;
                            });
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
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