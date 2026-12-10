import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../../../models/chat.dart';

class ChatInputBar extends StatefulWidget {
  final List<UserTask> userTasks;
  final Set<String> approvedTaskIdsForBuddy;
  final Set<String> pendingTaskIdsForBuddy;
  final Function(String text) onSendText;
  final Function(UserTask selectedTask) onCameraProofTap;
  final Function(UserTask selectedTask)? onGalleryProofTap;
  final Function(UserTask selectedTask)? onStepCounterProofTap;
  final Function(UserTask selectedTask)? onTimerProofTap;

  const ChatInputBar({
    super.key,
    required this.userTasks,
    this.approvedTaskIdsForBuddy = const {},
    this.pendingTaskIdsForBuddy = const {},
    required this.onSendText,
    required this.onCameraProofTap,
    this.onGalleryProofTap,
    this.onStepCounterProofTap,
    this.onTimerProofTap,
  });

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  //send text pag may laman yung input box then clear lang
  void sendMessageText() {
    if (_textController.text.isNotEmpty) {
      widget.onSendText(_textController.text);
      _textController.clear();
    }
  }

  // check kung available/allowed yung camera sa device o browser
  Future<bool> _isCameraAvailable() async {
    try {
      var cameras = await availableCameras();
      return cameras.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  //popup para pumili ng proof method (naka-disable camera pag blocked sa browser/device)
  Future<void> openProofMethodDialog(UserTask selectedTask) async {
    //check if may fixed timer sa log task to know if auto-approve or buddy approval
    final hasPresetTag =
        selectedTask.timerMinutes != null && selectedTask.timerMinutes! > 0;

    var canUseCamera = await _isCameraAvailable();
    if (mounted == false) return;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Choose Proof Type'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              //option 1: camera photo proof (disabled pag blocked o walang camera)
              ListTile(
                enabled: canUseCamera,
                leading: Icon(
                  canUseCamera ? Icons.camera_alt : Icons.no_photography_outlined,
                  color: canUseCamera ? Colors.deepOrange : Colors.grey,
                ),
                title: Text('Camera Photo'),
                subtitle: Text(
                  canUseCamera
                      ? 'Take a picture as proof'
                      : 'Camera blocked or unavailable',
                ),
                onTap: canUseCamera == false
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        widget.onCameraProofTap(selectedTask);
                      },
              ),
              //option 2: gallery upload proof
              ListTile(
                leading: Icon(Icons.photo_library, color: Colors.purple),
                title: Text('Upload from Gallery'),
                subtitle: Text('Pick an existing photo'),
                onTap: () {
                  Navigator.pop(ctx);
                  if (widget.onGalleryProofTap != null) {
                    widget.onGalleryProofTap!(selectedTask);
                  }
                },
              ),
              //option 3: locked in-app timer (bawal i-close hanggang matapos)
              ListTile(
                leading: Icon(Icons.timer, color: Colors.green),
                title: Text('In-App Focus Timer'),
                subtitle: Text(
                  hasPresetTag
                      ? 'Locked ${selectedTask.timerMinutes}-min timer (auto-approves when done)'
                      : 'Choose preset duration (for buddy approval)',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  if (widget.onTimerProofTap != null) {
                    widget.onTimerProofTap!(selectedTask);
                  }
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

  //popup for choosing ng task bago pumili ng proof type
  void openTaskPickerDialog() {
    showDialog(
      context: context,
      builder: (ctx) {
        Widget dialogContent = Text(
          'No daily tasks set yet. Add tasks in your dashboard first!',
        );

        if (widget.userTasks.isNotEmpty) {
          dialogContent = ListView.builder(
            shrinkWrap: true,
            itemCount: widget.userTasks.length,
            itemBuilder: (context, index) {
              var task = widget.userTasks[index];
              final isApproved =
                  widget.approvedTaskIdsForBuddy.contains(task.taskId);
              final isPending =
                  !isApproved &&
                  widget.pendingTaskIdsForBuddy.contains(task.taskId);
              final isLocked = isApproved || isPending;

              //pakita sa task list kung may preset timer na naka-set
              final timerSuffix =
                  (task.timerMinutes != null && task.timerMinutes! > 0)
                      ? ' • ${task.timerMinutes} min timer (auto-approve)'
                      : '';

              IconData statusIcon = Icons.radio_button_unchecked;
              Color statusColor = Colors.deepOrange;
              String subtitleText = '${task.category}$timerSuffix';

              if (isApproved) {
                statusIcon = Icons.check_circle;
                statusColor = Colors.green;
                subtitleText = '${task.category} • Approved';
              } else if (isPending) {
                statusIcon = Icons.hourglass_top_rounded;
                statusColor = Colors.orange;
                subtitleText = '${task.category} • Waiting for approval';
              }

              return ListTile(
                enabled: !isLocked,
                leading: Icon(statusIcon, color: statusColor),
                title: Text(task.title),
                subtitle: Text(subtitleText),
                onTap: isLocked
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        openProofMethodDialog(task);
                      },
              );
            },
          );
        }

        return AlertDialog(
          title: Text('Select Daily Task for Proof'),
          content: SizedBox(
            width: double.maxFinite,
            child: dialogContent,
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

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all((MediaQuery.sizeOf(context).width) * 0.02),
      color: Colors.white,
      child: Row(
        children: [
          //proof button para pumili ng task + proof type (camera / gallery / timer)
          IconButton(
            icon: Icon(Icons.add_task, color: Colors.deepOrange),
            onPressed: () {
              openTaskPickerDialog();
            },
          ),
          Expanded(
            child: TextField(
              controller: _textController,
              decoration: InputDecoration(
                hintText: 'Type a message...',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.send, color: Colors.deepOrange),
            onPressed: () {
              sendMessageText();
            },
          ),
        ],
      ),
    );
  }
}