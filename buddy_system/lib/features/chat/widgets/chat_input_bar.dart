import 'package:flutter/material.dart';
import '../../../models/chat.dart';

class ChatInputBar extends StatefulWidget {
  final List<UserTask> userTasks;
  final Function(String text) onSendText;
  final Function(UserTask selectedTask) onCameraProofTap;
  final Function(UserTask selectedTask)? onGalleryProofTap;
  final Function(UserTask selectedTask)? onStepCounterProofTap;
  final Function(UserTask selectedTask)? onTimerProofTap;

  const ChatInputBar({
    super.key,
    required this.userTasks,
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
    if (_textController.text.isNotEmpty){
      widget.onSendText(_textController.text);
      _textController.clear();
    }
  }

  //popup para pumili ng proof method (camera, gallery, step counter, or locked timer) after pumili ng task
  void openProofMethodDialog(UserTask selectedTask) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Choose Proof Type'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              //option 1: camera photo proof
              ListTile(
                leading: Icon(Icons.camera_alt, color: Colors.deepOrange),
                title: Text('Camera Photo'),
                subtitle: Text('Take a picture as proof'),
                onTap: () {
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
                  if (widget.onGalleryProofTap != null){
                    widget.onGalleryProofTap!(selectedTask);
                  }
                },
              ),
              //option 3: step counter proof (ginagawa pa rn)
              ListTile(
                leading: Icon(Icons.directions_walk, color: Colors.blue),
                title: Text('Step Counter'),
                subtitle: Text('Verify steps for physical activity'),
                onTap: () {
                  Navigator.pop(ctx);
                  if (widget.onStepCounterProofTap != null){
                    widget.onStepCounterProofTap!(selectedTask);
                  }
                },
              ),
              //option 4: locked in-app timer (bawal i-close hanggang matapos)
              ListTile(
                leading: Icon(Icons.timer, color: Colors.green),
                title: Text('In-App Focus Timer'),
                subtitle: Text('Locked timer until finished'),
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

              return ListTile(
                leading: Icon(
                  Icons.check_circle_outline,
                  color: Colors.deepOrange,
                ),
                title: Text(task.title),
                subtitle: Text(task.category),
                onTap: () {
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
      padding: EdgeInsets.all((MediaQuery.sizeOf(context).width)*0.02),
      color: Colors.white,
      child: Row(
        children: [
          //proof button para pumili ng task + proof type (camera / gallery / steps / timer)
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