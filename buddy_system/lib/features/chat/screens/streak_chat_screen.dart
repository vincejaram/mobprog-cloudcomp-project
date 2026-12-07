import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
import '../../camera_proof/screens/confirm_proof_screen.dart';
import '../../camera_proof/screens/take_picture_screen.dart';
import '../services/streak_proof_service.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/proof_message_bubble.dart';
import '../widgets/streak_chat_header.dart';

class StreakChatScreen extends StatefulWidget {
  final StreakChatRoom chatRoom;
  final CameraDescription camera;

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

  //list ng daily tasks ng user for proof picker
  var myDailyTasks = DummyChatData.getDummyUserTasks();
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

  @override
  void initState() {
    super.initState();
    loadInitialData();
    startChatAutoRefresh();
  }

  @override
  void dispose() {
    //cancel timer pag umalis sa chat screen para di mag-leak sa background
    _chatRefreshTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  //poll sa aws every 4 seconds para regular update for bagong chat or proof ni buddy
  void startChatAutoRefresh() {
    _chatRefreshTimer = Timer.periodic(Duration(seconds: 4), (timer) {
      refreshChatSilently();
    });
  }

  //background reload lang para di lumabas yung loading circle every 4 secs
  void refreshChatSilently() async {
    var uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid == null || uuid.isEmpty){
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
      if (fetchedMessages.length > oldCount){
        scrollToBottom();
      }
    } catch (e) {
      debugPrint('Background chat refresh note: $e');
    }
  }

  //load streak data tas chat history pag bukas ng room
  void loadInitialData() async {
    var uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid == null || uuid.isEmpty){
      return;
    }

    setState(() {
      _isLoadingMessages = true;
    });

    try {
      var fetchedStreak = await streakProofService.fetchStreak(
        uuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );
      var fetchedMessages = await streakProofService.fetchStreakMessages(
        userUuid: uuid,
        buddyUuid: widget.chatRoom.buddyUuid,
      );

      if (mounted == false) return;

      setState(() {
        streakData = fetchedStreak;
        widget.chatRoom.currentStreak = fetchedStreak.currentStreak;
        if (fetchedMessages.isNotEmpty) {
          widget.chatRoom.messages = fetchedMessages;
        }
      });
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
          duration: Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  //send normal text message thensave sa aws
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
          if (widget.chatRoom.messages[i] == tempMsg){
            widget.chatRoom.messages[i] = savedMsg;
            break;
          }
        }
      });
    } catch (e) {
      debugPrint('Failed to persist message to AWS: $e');
    }
  }

  //open camera para mag-pic ng proof tas upload sa s3 at chat
  void takeProofPicture(UserTask selectedTask) async {
    var resultPath = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (context) => TakePictureScreen(camera: widget.camera),
      ),
    );

    if (resultPath == null || mounted == false) return;
    await uploadAndSendImageProof(selectedTask, resultPath);
  }

  //pili ng existing photo sa gallery tas pasa sa ConfirmProofScreen para ma-compress bago i-send
  void pickGalleryProof(UserTask selectedTask) async {
    try {
      var picker = ImagePicker();
      var picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null || mounted == false) return;

      var confirmedPath = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (context) => ConfirmProofScreen(imagePath: picked.path),
        ),
      );

      if (confirmedPath == null || mounted == false) return;
      await uploadAndSendImageProof(selectedTask, confirmedPath);
    } catch (e) {
      if (mounted == false) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gallery error: $e')),
      );
    }
  }

  //shared helper para sa camera at gallery image upload
  Future<void> uploadAndSendImageProof(UserTask selectedTask, String imagePath) async {
    var proofText = 'Here is my proof for ${selectedTask.title}';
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
      selectedTask.isCompletedToday = true;
      widget.chatRoom.messages.add(proofMsg);
    });
    scrollToBottom();

    try {
      //upload muna sa s3 para makuha yung s3Key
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

      if (mounted == false) return;
      setState(() {
        proofMsg.proofImageKey = s3Key;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Proof uploaded to AWS! Waiting for buddy approval.'),
        ),
      );
    } catch (e) {
      if (mounted == false) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  //placeholder navigation papunta sa step counter screen (ginagawa pa)
  void openStepCounterProof(UserTask selectedTask) {
    //TODO: palitan ng Navigator.push sa StepCounterScreen pag tapos na kina erianne/arvie/maria
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Step Counter proof for "${selectedTask.title}" - coming soon from teammates!'),
      ),
    );
  }

  //locked timer dialog/screen placeholder na bawal i-close till matapos timer
  void openLockedTimerProof(UserTask selectedTask) {
    //TODO: palitan ng Navigator.push sa LockedTimerScreen pag tapos na kina erianne/arvie/maria
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        //PopScope para di ma-back button habang naka-lock yung timer
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text('Focus Timer (${selectedTask.title})'),
            content: Text(
              'In-app timer screen placeholder. Once connected, bawal i-close to hanggang matapos yung timer bago ma-send yung proof!',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                },
                child: Text('Close Placeholder'),
              ),
            ],
          ),
        );
      },
    );
  }

  //pag approve/reject cinlick, update status then save sa aws para di mag-reset pag nag-auto refresh
  void handleApproval(ChatMessage msg, bool isApproved) async {
    bool isDummyMessage = false;
    if (msg.senderId.startsWith('user_buddy_')){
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
            messageText: 'Rejected ${widget.chatRoom.buddyName}\'s proof. Please send a clearer one!',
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
      if (isDummyMessage == false && msg.taskId != null && msg.taskId!.isNotEmpty) {
        await streakProofService.approveProof(
          taskOwnerUuid: msg.senderId,
          taskId: msg.taskId!,
          approverFriendUuid: currentUserUuid,
        );
      }

      int latestStreak = widget.chatRoom.currentStreak;
      if (currentUserUuid != DummyChatData.currentUserId) {
        var updatedStreak = await streakProofService.recordCompletion(
          uuid: currentUserUuid,
          buddyUuid: widget.chatRoom.buddyUuid,
        );
        latestStreak = updatedStreak.currentStreak;

        if (mounted == false) return;
        setState(() {
          streakData = updatedStreak;
          widget.chatRoom.currentStreak = latestStreak;
        });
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
      var streakMsg = 'Proof approved! ($latestStreak/3 days toward starting your streak)';
      if (latestStreak >= 3) {
        streakMsg = 'Proof approved! Streak is now $latestStreak days!';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(streakMsg)),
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
        if (currentMsg.senderId == currentUserUuid || currentMsg.senderId == DummyChatData.currentUserId) {
          isMe = true;
        }

        return ProofMessageBubble(
          message: currentMsg,
          isMe: isMe,
          onApprove: () {
            handleApproval(currentMsg, true);
          },
          onReject: () {
            handleApproval(currentMsg, false);
          },
        );
      },
    );

    if (_isLoadingMessages == true){
      chatBodyContent = Center(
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
            onSendText: sendText,
            onCameraProofTap: takeProofPicture,
            onGalleryProofTap: pickGalleryProof,
            onStepCounterProofTap: openStepCounterProof,
            onTimerProofTap: openLockedTimerProof,
          ),
        ],
      ),
    );
  }
}