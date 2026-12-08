// lib/features/dashboard/screens/home_screen.dart
//
// Home screen that lists the user's step tasks and opens PedometerScreen.
// Reads the logged-in user from AuthProvider, so no constructor args needed.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/providers/auth_provider.dart';
import '../../camera_proof/widgets/quick_proof_helper.dart';
import 'pedometer_screen.dart';

// Same API Gateway as ApiAuthService. TODO: replace <approve-route> with the
// route that points to your auto-approve Lambda (e.g. /tasks/approve).
const String kApiBaseUrl =
    'https://n2ifyru5ti.execute-api.ap-southeast-2.amazonaws.com/dev';
const String kApproveTaskUrl = '$kApiBaseUrl/<approve-route>';

/// A step task from the BuddySystem_Tasks table.
class StepTask {
  final String taskId; // "taskid" in DynamoDB
  final String title;
  final int stepGoal;
  final DateTime expiresAt; // "expiresat" in DynamoDB
  final bool approved; // approvalStatus == "approved"

  const StepTask({
    required this.taskId,
    required this.title,
    required this.stepGoal,
    required this.expiresAt,
    this.approved = false,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await AppDialogs.showConfirmation(
      context: context,
      title: 'Logout Confirmation',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

  Future<void> _refresh() async {
    // TODO: fetch tasks for the logged-in user's uuid from your API.
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() => _tasks = List.of(_tasks));
  }

  Future<void> _openPedometer(StepTask task) async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Please log in again.')));
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PedometerScreen(
          userId: user.uuid, // TODO: rename if UserModel uses another field
          taskId: task.taskId,
          stepGoal: task.stepGoal,
          approveUrl: kApproveTaskUrl,
        ),
      ),
    );
    // Reload after returning so approved tasks update.
    _refresh();
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatNumber(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _timeLeft(DateTime t) {
    final d = t.difference(DateTime.now());
    if (d.isNegative) return 'Expired';
    if (d.inDays >= 1) return '${d.inDays}d left';
    if (d.inHours >= 1) return '${d.inHours}h left';
    return '${d.inMinutes}m left';
  }

  //reusable helper para sa malalaking action cards sa home screen para maximize yung screen space
  Widget buildHomeActionCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color cardTintColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    var screenHeight = MediaQuery.sizeOf(context).height;
    var screenWidth = MediaQuery.sizeOf(context).width;

    return Expanded(
      child: Card(
        elevation: 2,
        color: cardTintColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: screenWidth*0.05,
              vertical: screenHeight*0.015,
            ),
            child: Row(
              children: [
                //malaking icon container para mas kita at madali i-tap
                Container(
                  padding: EdgeInsets.all(screenWidth*0.035),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    color: iconColor,
                    size: screenHeight*0.04,
                  ),
                ),
                SizedBox(width: screenWidth*0.04),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: screenHeight*0.005),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: screenHeight*0.035,
                  color: Colors.grey.shade600,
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
    final user = context.watch<AuthProvider>().currentUser;
    final userName = user?.firstName ?? 'Buddy';

    final active = _tasks.where((t) => !t.approved && !t.isExpired).toList();
    final done = _tasks.where((t) => t.approved).length;

    return Theme(
      data: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: PedoColors.bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: PedoColors.primary,
          brightness: Brightness.dark,
        ),
      ),
      child: Scaffold(
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                _buildHeader(userName),
                const SizedBox(height: 24),
                _buildHero(active),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _MiniStat(
                        icon: Icons.pending_actions_rounded,
                        color: PedoColors.orange,
                        value: '${active.length}',
                        label: 'Active tasks',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MiniStat(
                        icon: Icons.check_circle_rounded,
                        color: PedoColors.accent,
                        value: '$done',
                        label: 'Completed',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                const Text(
                  'Step tasks',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (_tasks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'No step tasks yet.',
                        style: TextStyle(color: PedoColors.muted),
                      ),
                    ),
                  ),
                ..._tasks.map(_buildTaskCard),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(String userName) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _greeting(),
                style: const TextStyle(color: PedoColors.muted, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                'Hi, $userName',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        CircleAvatar(
          radius: 24,
          backgroundColor: PedoColors.primary.withValues(alpha: 0.25),
          child: Text(
            userName.isNotEmpty ? userName[0].toUpperCase() : '?',
            style: const TextStyle(
              color: PedoColors.primary,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHero(List<StepTask> active) {
    final next = active.isNotEmpty ? active.first : null;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [PedoColors.primary, Color(0xFF3A8DFF), PedoColors.accent],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  next == null ? 'All caught up!' : 'Next up',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  next == null
                      ? 'No active step tasks'
                      : '${next.title}\n${_formatNumber(next.stepGoal)} steps',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 14),
                if (next != null)
                  FilledButton.icon(
                    onPressed: () => _openPedometer(next),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: PedoColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text(
                      'Start walking',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(
            Icons.directions_walk_rounded,
            size: 72,
            color: Colors.white.withValues(alpha: 0.9),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(StepTask task) {
    final expired = task.isExpired && !task.approved;
    final color = task.approved
        ? PedoColors.accent
        : expired
        ? PedoColors.muted
        : PedoColors.primary;
    final statusText = task.approved ? 'Completed' : _timeLeft(task.expiresAt);
    final canStart = !task.approved && !expired;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: PedoColors.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: canStart ? () => _openPedometer(task) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    task.approved
                        ? Icons.check_rounded
                        : Icons.directions_walk_rounded,
                    color: color,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: expired ? PedoColors.muted : PedoColors.text,
                          decoration: task.approved
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_formatNumber(task.stepGoal)} steps • $statusText',
                        style: const TextStyle(
                          fontSize: 13,
                          color: PedoColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canStart)
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: PedoColors.muted,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _MiniStat({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PedoColors.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: PedoColors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
