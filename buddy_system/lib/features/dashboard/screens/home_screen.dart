import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/services/world_time_service.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../models/chat.dart';
import '../../auth/providers/auth_provider.dart';
import '../../camera_proof/widgets/quick_proof_helper.dart';
import '../../chat/screens/streak_chat_list_screen.dart';
import '../../chat/services/streak_proof_service.dart';
import '../../friends/screens/friends_screen.dart';
import '../../friends/services/api_friends_service.dart';
import '../../pedometer/providers/pedometer_provider.dart';
import '../../pedometer/screens/pedometer_screen.dart';
import '../../profile/screens/profile_screen.dart';
import '../../reporting/screens/issue_report_screen.dart';
import '../../tasks/screens/task_screen.dart';
import '../../tasks/services/tasks_service.dart';
import '../../settings/screens/settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // flag para sa Send to All check icon kapag approved na ng lahat ng streakmates
  bool _approvedByAllStreakmates = false;
  //flag para maiwasan double-tap sa streak chats. nagawa ko kasi before
  bool _isOpeningChats = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncHomeStatus();
    });
  }

  //chine-check kung may active step task at kung approved na ng lahat ng accepted streakmates
  Future<void> _syncHomeStatus() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || !mounted) return;

    final pedoProvider = context.read<PedometerProvider>();
    await pedoProvider.refreshFromServer(user.uuid);

    try {
      final tasks = await TasksService().getTasks(userUuid: user.uuid);
      final friends = await ApiFriendsService().getFriends(userUuid: user.uuid);
      final acceptedFriends = friends
          .where(
            (f) =>
                f.status.toLowerCase() == 'accepted' &&
                f.friendUuid.isNotEmpty &&
                f.friendUuid != user.uuid,
          )
          .toList();

      if (acceptedFriends.isEmpty || tasks.isEmpty) {
        if (mounted) {
          setState(() => _approvedByAllStreakmates = false);
        }
        return;
      }

      // chine-check sa messages accepted streakmates kung approved na kahit isang task for the day
      final streakService = StreakProofService();
      final now = WorldTimeService.currentManilaTime;
      //to check na non-step tasks lang sa send to all
      final taskIds = tasks
          .where((t) => !t.isStepTask)
          .map((t) => t.taskId)
          .toSet();
      var anyTaskApprovedByAll = false;

      for (final taskId in taskIds) {
        var approvedInAllChats = true;
        for (final friend in acceptedFriends) {
          final msgs = await streakService.fetchStreakMessages(
            userUuid: user.uuid,
            buddyUuid: friend.friendUuid,
          );
          final approvedForBuddy = msgs.any((m) {
            final isMine = m.senderId == user.uuid ||
                m.senderId == DummyChatData.currentUserId;
            final isToday = m.timestamp.year == now.year &&
                m.timestamp.month == now.month &&
                m.timestamp.day == now.day;
            return isMine &&
                isToday &&
                m.taskId == taskId &&
                m.proofStatus == ProofStatus.approved;
          });
          if (!approvedForBuddy) {
            approvedInAllChats = false;
            break;
          }
        }
        if (approvedInAllChats) {
          anyTaskApprovedByAll = true;
          break;
        }
      }

      if (mounted) {
        setState(() => _approvedByAllStreakmates = anyTaskApprovedByAll);
      }
    } catch (_) {
      // Panatilihin ang kasalukuyang state kung may transient error
    }
  }

  //logout confirmation dialog
  Future<void> handleLogout() async {
    bool confirmed = await AppDialogs.showConfirmation(
      context: context,
      title: 'Logout Confirmation',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

    if (confirmed == false || mounted == false) {
      return;
    }

    await context.read<AuthProvider>().logout();
  }

  //for opening StreakChatListScreen kahit walang camera o naka-block ang camera permission
  Future<void> openStreakChats() async {
    //para pigilan sabay-sabay na pag-push ng chat list screen
    if (_isOpeningChats) return;
    _isOpeningChats = true;

    try {
      CameraDescription? firstCamera;
      try {
        var cameras = await availableCameras();
        if (cameras.isNotEmpty) {
          firstCamera = cameras.first;
        }
      } catch (e) {
        // huwag i-block ang pagbukas ng chat list kahit denied ang camera permission
        debugPrint('Camera unavailable for chats: $e');
      }

      if (mounted == false) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => StreakChatListScreen(camera: firstCamera),
        ),
      );
      if (mounted) {
        await _syncHomeStatus();
      }
    } finally {
      _isOpeningChats = false;
    }
  }

  // ni-remove ko step modal. diretso sa pedometerscreen kung may naka-set na step task sa Daily Tasks
  Future<void> openStepCounterScreen() async {
    final user = context.read<AuthProvider>().currentUser;
    final pedoProvider = context.read<PedometerProvider>();
    final activeStepTask = pedoProvider.activeStepTask;

    if (user == null ||
        !pedoProvider.hasActiveStepTask ||
        activeStepTask == null) {
      AppSnackBar.showError(
        context,
        'Log a step task in Daily Tasks first to use the Step Counter.',
      );
      return;
    }

    final approveUrl = '${AppConfig.baseUrl}/auto_approval';

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PedometerScreen(
          userId: user.uuid,
          taskId: activeStepTask.taskId,
          stepGoal: pedoProvider.stepGoal > 0 ? pedoProvider.stepGoal : 5000,
          approveUrl: approveUrl,
        ),
      ),
    );
    if (mounted) {
      await _syncHomeStatus();
    }
  }

  String getGreeting() {
    var hour = WorldTimeService.currentManilaTime.hour;
    if (hour < 12) {
      return 'Good morning!';
    } else if (hour < 18) {
      return 'Good afternoon!';
    }
    return 'Good evening!';
  }

  //reusable helper para sa action cards sa home screen
  Widget buildHomeActionCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color cardTintColor,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
    bool showApprovedCheck = false,
    bool isDisabled = false,
  }) {
    var screenHeight = MediaQuery.sizeOf(context).height;
    var screenWidth = MediaQuery.sizeOf(context).width;
    final effectiveTint = isDisabled ? Colors.grey.shade200 : cardTintColor;
    final effectiveColor = isDisabled ? Colors.grey.shade500 : iconColor;

    return Expanded(
      child: Card(
        elevation: isDisabled ? 0 : 2,
        color: effectiveTint,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isDisabled ? null : onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: screenWidth * 0.035,
              vertical: screenHeight * 0.012,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                //header row para sa icon at check icon kapag approved na ng lahat
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: EdgeInsets.all(screenWidth * 0.025),
                      decoration: BoxDecoration(
                        color: effectiveColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        icon,
                        color: effectiveColor,
                        size: screenHeight * 0.032,
                      ),
                    ),
                    if (showApprovedCheck)
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.success,
                        size: 22,
                      ),
                  ],
                ),
                SizedBox(height: screenHeight * 0.01),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDisabled ? Colors.grey.shade600 : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var user = context.watch<AuthProvider>().currentUser;
    final pedoProvider = context.watch<PedometerProvider>();
    final stepTaskEnabled = pedoProvider.hasActiveStepTask;

    var userName = 'Buddy';
    if (user != null) {
      if (user.firstName.trim().isNotEmpty) {
        userName = user.firstName.trim();
      } else if (user.username.trim().isNotEmpty) {
        userName = user.username.trim();
      }
    }

    var screenWidth = MediaQuery.sizeOf(context).width;
    var screenHeight = MediaQuery.sizeOf(context).height;

    return Scaffold(
      appBar: AppBar(
        title: Text('BuddySystem'),
        actions: [
          // profile button gamit DiceBear API avatar
          IconButton(
            tooltip: 'Profile',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ProfileScreen(),
                ),
              );
            },
            icon: UserAvatar(
              imageUrl: user?.profilePicUrl ?? '',
              seed: user?.uuid ?? 'buddy',
              radius: 16,
            ),
          ),
          //binalik lang quick settings icon sa appbar
          IconButton(
            tooltip: 'Settings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const SettingsScreen(),
                ),
              );
            },
            icon: Icon(Icons.settings_rounded),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: () {
              handleLogout();
            },
            icon: Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: screenWidth * 0.04,
            vertical: screenHeight * 0.015,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                getGreeting(),
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Hi, $userName!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: screenHeight * 0.015),
              // Row 1: Streak Chats & Send Proof to All
              Expanded(
                child: Row(
                  children: [
                    buildHomeActionCard(
                      context: context,
                      icon: Icons.local_fire_department_rounded,
                      iconColor: Colors.deepOrange,
                      cardTintColor: Colors.orange.shade50,
                      title: 'Streak Chats',
                      subtitle: 'Chat with buddies & verify proofs',
                      onTap: () {
                        openStreakChats();
                      },
                    ),
                    SizedBox(width: screenWidth * 0.03),
                    //check icon lalabas lang kapag approved na ng lahat ng streakmates
                    buildHomeActionCard(
                      context: context,
                      icon: Icons.send_to_mobile_rounded,
                      iconColor: Colors.indigo,
                      cardTintColor: Colors.indigo.shade50,
                      title: 'Send to All',
                      subtitle: 'Broadcast daily proof to buddies',
                      showApprovedCheck: _approvedByAllStreakmates,
                      onTap: () {
                        QuickProofHelper.startQuickProofFlow(context);
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(height: screenHeight * 0.012),
              // Row 2: Daily Tasks & Step Counter
              Expanded(
                child: Row(
                  children: [
                    buildHomeActionCard(
                      context: context,
                      icon: Icons.checklist_rounded,
                      iconColor: Colors.blue,
                      cardTintColor: Colors.blue.shade50,
                      title: 'Daily Tasks',
                      subtitle: 'Manage shared daily tasks',
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const TaskScreen(),
                          ),
                        );
                        if (mounted) {
                          await _syncHomeStatus();
                        }
                      },
                    ),
                    SizedBox(width: screenWidth * 0.03),
                    // naka-disable kung walang piniling step task sa daily rasks
                    buildHomeActionCard(
                      context: context,
                      icon: Icons.directions_walk_rounded,
                      iconColor: Colors.teal,
                      cardTintColor: Colors.teal.shade50,
                      title: 'Step Counter',
                      subtitle: stepTaskEnabled
                          ? '${pedoProvider.dailySteps} / ${pedoProvider.stepGoal} steps'
                          : 'Set a step task in Daily Tasks',
                      isDisabled: !stepTaskEnabled,
                      onTap: () {
                        openStepCounterScreen();
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(height: screenHeight * 0.012),
              // Row 3: Friends & Report an Issue
              Expanded(
                child: Row(
                  children: [
                    buildHomeActionCard(
                      context: context,
                      icon: Icons.group_rounded,
                      iconColor: Colors.purple,
                      cardTintColor: Colors.purple.shade50,
                      title: 'Friends',
                      subtitle: 'Find buddies & requests',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const FriendsScreen(),
                          ),
                        );
                      },
                    ),
                    SizedBox(width: screenWidth * 0.03),
                    buildHomeActionCard(
                      context: context,
                      icon: Icons.bug_report_outlined,
                      iconColor: Colors.red.shade700,
                      cardTintColor: Colors.red.shade50,
                      title: 'Report Issue',
                      subtitle: 'Report bugs or app problems',
                      onTap: () {
                        if (user == null) {
                          AppSnackBar.showError(context, 'Please log in first.');
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                IssueReportScreen(userId: user.uuid),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}