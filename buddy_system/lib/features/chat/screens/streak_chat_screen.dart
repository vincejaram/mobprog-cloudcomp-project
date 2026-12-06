import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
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
  final StreakProofService _streakProofService = StreakProofService();
  final ScrollController _scrollController = ScrollController();

  List<UserTask> myDailyTasks = DummyChatData.getDummyUserTasks();
  StreakData? _streakData;
  bool _isLoadingMessages = false;
  bool _isStreakActionLoading = false;

  String get _currentUserUuid {
    final uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid != null && uuid.isNotEmpty) return uuid;
    return DummyChatData.currentUserId;
  }

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final uuid = context.read<AuthProvider>().currentUser?.uuid;
    if (uuid == null || uuid.isEmpty) return;

    setState(() => _isLoadingMessages = true);

    try {
      // 1. Fetch live streak independently so /streak-messages errors
      // never prevent the header streak count, freeze, or restore buttons from updating.
      try {
        final fetchedStreak = await _streakProofService.fetchStreak(uuid);
        if (mounted) {
          setState(() {
            _streakData = fetchedStreak;
            widget.chatRoom.currentStreak = fetchedStreak.currentStreak;
          });
        }
      } catch (e) {
        debugPrint('Streak sync note: $e');
      }

      // 2. Fetch chat messages independently
      try {
        final fetchedMessages = await _streakProofService.fetchStreakMessages(
          userUuid: uuid,
          buddyUuid: widget.chatRoom.buddyUuid,
        );
        if (mounted && fetchedMessages.isNotEmpty) {
          setState(() {
            widget.chatRoom.messages = fetchedMessages;
          });
          _scrollToBottom();
        }
      } catch (e) {
        debugPrint('Initial chat sync note: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoadingMessages = false);
    }
  }

  void _scrollToBottom() {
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
    if (trimmed.isEmpty) return;

    final tempMsg = ChatMessage(
      id: DateTime.now().toString(),
      senderId: _currentUserUuid,
      text: trimmed,
      timestamp: DateTime.now(),
    );

    setState(() {
      widget.chatRoom.messages.add(tempMsg);
    });
    _scrollToBottom();

    try {
      final savedMsg = await _streakProofService.sendStreakMessage(
        senderUuid: _currentUserUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
        messageText: trimmed,
        messageType: 'text',
        streakSnapshot: widget.chatRoom.currentStreak,
      );
      if (!mounted) return;
      setState(() {
        final idx = widget.chatRoom.messages.indexOf(tempMsg);
        if (idx != -1) widget.chatRoom.messages[idx] = savedMsg;
      });
    } catch (e) {
      debugPrint('Failed to persist message to AWS: $e');
    }
  }

  Future<void> takeProofPicture(UserTask selectedTask) async {
    final resultPath = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => TakePictureScreen(camera: widget.camera),
      ),
    );

    if (resultPath == null || !mounted) return;

    final proofText = 'Here is my proof for ${selectedTask.title}';
    final ChatMessage proofMsg = ChatMessage(
      id: DateTime.now().toString(),
      senderId: _currentUserUuid,
      text: proofText,
      timestamp: DateTime.now(),
      imagePath: resultPath,
      taskId: selectedTask.taskId,
      taskCategory: selectedTask.category,
      taskTitle: selectedTask.title,
      proofStatus: ProofStatus.pending,
    );

    setState(() {
      selectedTask.isCompletedToday = true;
      widget.chatRoom.messages.add(proofMsg);
    });
    _scrollToBottom();

    try {
      // 1. Upload compressed Base64 proof to S3 + DynamoDB (/proof_submission)
      final s3Key = await _streakProofService.submitProof(
        uuid: _currentUserUuid,
        taskId: selectedTask.taskId,
        imagePath: resultPath,
      );

      // 2. Also log a proof message in buddy_system_streakchats
      await _streakProofService.sendStreakMessage(
        senderUuid: _currentUserUuid,
        buddyUuid: widget.chatRoom.buddyUuid,
        messageText: proofText,
        messageType: 'proof_pending',
        streakSnapshot: widget.chatRoom.currentStreak,
        imagePath: resultPath,
        proofImageKey: s3Key,
        taskId: selectedTask.taskId,
        taskCategory: selectedTask.category,
        taskTitle: selectedTask.title,
        proofStatus: ProofStatus.pending,
      );

      if (!mounted) return;
      setState(() {
        proofMsg.proofImageKey = s3Key;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Proof uploaded to AWS! Waiting for buddy approval.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> handleApproval(ChatMessage msg, bool isApproved) async {
    if (!isApproved) {
      setState(() {
        msg.proofStatus = ProofStatus.rejected;
      });
      return;
    }

    setState(() {
      msg.proofStatus = ProofStatus.approved;
      widget.chatRoom.bothVerifiedToday = true;
    });

    try {
      // 1. Approve buddy's proof in AWS (/proof_approval) for real tasks
      final isDummyMessage = msg.senderId.startsWith('user_buddy_') ||
          (msg.taskId?.startsWith('t_buddy_') ?? false);

      if (!isDummyMessage && msg.taskId != null && msg.taskId!.isNotEmpty) {
        await _streakProofService.approveProof(
          taskOwnerUuid: msg.senderId,
          taskId: msg.taskId!,
          approverFriendUuid: _currentUserUuid,
        );
      }

      // 2. Increment streak counter in AWS (/streak) for real logged-in users
      StreakData? updatedStreak;
      int latestStreak = widget.chatRoom.currentStreak;
      if (_currentUserUuid != DummyChatData.currentUserId) {
        updatedStreak = await _streakProofService.recordCompletion(
          uuid: _currentUserUuid,
        );
        latestStreak = updatedStreak.currentStreak;

        if (!mounted) return;
        setState(() {
          _streakData = updatedStreak;
          widget.chatRoom.currentStreak = latestStreak;
        });
      }

      // 3. Post confirmation message in chat history
      if (!isDummyMessage) {
        await _streakProofService.sendStreakMessage(
          senderUuid: _currentUserUuid,
          buddyUuid: widget.chatRoom.buddyUuid,
          messageText: 'Approved ${widget.chatRoom.buddyName}\'s proof!',
          messageType: 'proof_approved',
          streakSnapshot: latestStreak,
        );
      }

      if (!mounted) return;
      final isUnlocked = updatedStreak?.isStreakUnlocked ?? (latestStreak > 0);
      final qualDays = updatedStreak?.qualificationStreak ?? latestStreak;
      final streakMsg = isUnlocked
          ? 'Proof approved! Streak is now $latestStreak days!'
          : 'Proof approved! ($qualDays/3 days toward starting your streak)';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(streakMsg)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _handleNudge() async {
    await sendText(
      '👋 Hey ${widget.chatRoom.buddyName}, don\'t forget to submit today\'s proof!',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Nudged ${widget.chatRoom.buddyName}!')),
    );
  }

  Future<void> _handleStreakFreeze() async {
    setState(() => _isStreakActionLoading = true);
    try {
      final result = await _streakProofService.applyFreeze(_currentUserUuid);
      if (!mounted) return;
      setState(() {
        _streakData = result.streak;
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
      if (mounted) setState(() => _isStreakActionLoading = false);
    }
  }

  Future<void> _handleStreakRestore() async {
    setState(() => _isStreakActionLoading = true);
    try {
      final result = await _streakProofService.applyRestore(_currentUserUuid);
      if (!mounted) return;
      setState(() {
        _streakData = result.streak;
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
      if (mounted) setState(() => _isStreakActionLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: StreakChatHeader(
        chatRoom: widget.chatRoom,
        streakData: _streakData,
        isStreakActionLoading: _isStreakActionLoading,
        onNudgePressed: _handleNudge,
        onFreezePressed: _handleStreakFreeze,
        onRestorePressed: _handleStreakRestore,
      ),
      body: Column(
        children: [
          if (_isLoadingMessages) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              itemCount: widget.chatRoom.messages.length,
              itemBuilder: (context, index) {
                final ChatMessage currentMsg = widget.chatRoom.messages[index];
                final bool isMe = currentMsg.senderId == _currentUserUuid ||
                    currentMsg.senderId == DummyChatData.currentUserId;

                return ProofMessageBubble(
                  message: currentMsg,
                  isMe: isMe,
                  onApprove: () => handleApproval(currentMsg, true),
                  onReject: () => handleApproval(currentMsg, false),
                );
              },
            ),
          ),
          ChatInputBar(
            userTasks: myDailyTasks,
            onSendText: sendText,
            onCameraProofTap: takeProofPicture,
          ),
        ],
      ),
    );
  }
}