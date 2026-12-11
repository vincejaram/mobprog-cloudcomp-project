import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:buddy_system/config/app_config.dart';

import '../providers/pedometer_provider.dart';

class PedoColors {
  static Color background(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor;

  static Color card(BuildContext context) =>
      Theme.of(context).colorScheme.surface;

  static Color border(BuildContext context) =>
      Theme.of(context).colorScheme.outline;

  static Color primary(BuildContext context) =>
      Theme.of(context).colorScheme.primary;

  static Color secondary(BuildContext context) =>
      Theme.of(context).colorScheme.secondary;

  static Color accent(BuildContext context) =>
      Theme.of(context).colorScheme.tertiary;

  static Color success(BuildContext context) => AppColors.success;

  static Color warning(BuildContext context) => AppColors.warning;

  static Color error(BuildContext context) =>
      Theme.of(context).colorScheme.error;

  static Color text(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface;

  static Color muted(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
}

class PedometerScreen extends StatefulWidget {
  final String userId;
  final String taskId;
  final int stepGoal;
  final String approveUrl;

  const PedometerScreen({
    super.key,
    required this.userId,
    required this.taskId,
    required this.stepGoal,
    required this.approveUrl,
  });

  @override
  State<PedometerScreen> createState() => _PedometerScreenState();
}

class _PedometerScreenState extends State<PedometerScreen>
    with SingleTickerProviderStateMixin {
  final double _strideMeters = 0.762;
  final double _kcalPerStep = 0.04;

  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PedometerProvider>().refreshFromServer(widget.userId);
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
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

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final pedo = context.watch<PedometerProvider>();
    final goal = pedo.stepGoal > 0 ? pedo.stepGoal : widget.stepGoal;
    final steps = pedo.dailySteps;
    final progress = goal > 0 ? (steps / goal).clamp(0.0, 1.0) : 0.0;
    final km = steps * _strideMeters / 1000;
    final kcal = steps * _kcalPerStep;
    final minutes = (steps / 100).round();

    return Scaffold(
      backgroundColor: PedoColors.background(context),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => pedo.refreshFromServer(widget.userId),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              _buildHeader(goal),
              const SizedBox(height: 20),
              if (pedo.permissionDenied) _buildPermissionBanner(pedo),
              if (pedo.sensorError != null)
                _Banner(
                  color: PedoColors.error(context),
                  icon: Icons.error_outline_rounded,
                  text: pedo.sensorError!,
                ),
              if (pedo.approvalStatus == StepApprovalStatus.sending)
                _Banner(
                  color: PedoColors.primary(context),
                  icon: Icons.sync_rounded,
                  text: 'Goal reached! Auto-approving for all buddies…',
                ),
              if (pedo.approvalStatus == StepApprovalStatus.approved)
                _Banner(
                  color: PedoColors.success(context),
                  icon: Icons.emoji_events_rounded,
                  text: pedo.approvalMessage.isNotEmpty
                      ? pedo.approvalMessage
                      : 'Goal reached! Your task was approved.',
                ),
              if (pedo.approvalStatus == StepApprovalStatus.failed)
                _Banner(
                  color: PedoColors.error(context),
                  icon: Icons.cloud_off_rounded,
                  text: 'Couldn\'t submit your task: ${pedo.approvalMessage}',
                  actionLabel: 'Retry',
                  onAction: () => pedo.approveGoalForAllStreakmates(),
                ),
              _buildRing(steps, goal, progress),
              const SizedBox(height: 16),
              _buildStatusChip(pedo.pedestrianStatus),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      icon: Icons.local_fire_department_rounded,
                      color: PedoColors.warning(context),
                      value: kcal.toStringAsFixed(0),
                      unit: 'kcal',
                      label: 'Calories',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.place_rounded,
                      color: PedoColors.accent(context),
                      value: km.toStringAsFixed(2),
                      unit: 'km',
                      label: 'Distance',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.timer_rounded,
                      color: PedoColors.success(context),
                      value: '$minutes',
                      unit: 'min',
                      label: 'Active',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _buildActions(pedo),
            ],
          ),
        ),
      ),
    );
  }
    Widget _buildHeader(int goal) {
    final canPop = Navigator.of(context).canPop();
    return Row(
      children: [
        if (canPop) ...[
          Container(
            decoration: BoxDecoration(
              color: PedoColors.card(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _greeting(),
                style: TextStyle(
                  color: PedoColors.muted(context),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                "Let's get moving",
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: PedoColors.card(context),
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.flag_rounded,
                color: PedoColors.accent(context),
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                _formatNumber(goal),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRing(int steps, int goal, double progress) {
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          return SizedBox(
            width: 260,
            height: 260,
            child: CustomPaint(
              painter: _RingPainter(
                progress: value,
                trackColor: PedoColors.border(context),
                primaryColor: PedoColors.primary(context),
                accentColor: PedoColors.accent(context),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.directions_walk_rounded,
                      color: PedoColors.accent(context),
                      size: 32,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatNumber(steps),
                      style: const TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                    Text(
                      'of ${_formatNumber(goal)} steps',
                      style: TextStyle(
                        color: PedoColors.muted(context),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: PedoColors.primary(context).withValues(
                          alpha: 0.2,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${(value * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          color: PedoColors.primary(context),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    final walking = status == 'walking';
    final stopped = status == 'stopped';
    final color = walking
        ? PedoColors.success(context)
        : stopped
            ? PedoColors.warning(context)
            : PedoColors.muted(context);
    final icon = walking
        ? Icons.directions_walk_rounded
        : stopped
            ? Icons.accessibility_new_rounded
            : Icons.help_outline_rounded;
    final label = walking
        ? 'Walking'
        : stopped
            ? 'Stopped'
            : status == 'unavailable'
                ? 'Status unavailable'
                : 'Waiting for movement…';

    return Center(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: PedoColors.card(context),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: color.withValues(
                  alpha: walking ? 0.4 + _pulse.value * 0.6 : 0.4,
                ),
                width: 1.5,
              ),
            ),
            child: child,
          );
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActions(PedometerProvider pedo) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: pedo.approvalStatus == StepApprovalStatus.idle
            ? () => pedo.resetTodaySteps()
            : null,
        icon: const Icon(Icons.restart_alt_rounded),
        label: const Text('Reset'),
        style: OutlinedButton.styleFrom(
          foregroundColor: PedoColors.text(context),
          side: BorderSide(
            color: PedoColors.border(context),
            width: 1.5,
          ),
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionBanner(PedometerProvider pedo) {
    return _Banner(
      color: PedoColors.warning(context),
      icon: Icons.lock_outline_rounded,
      text: 'Activity permission is needed to count your steps.',
      actionLabel: 'Allow',
      onAction: () async {
        final granted = await pedo.requestActivityPermission();
        if (!granted && mounted) {
          await openAppSettings();
        } else if (mounted) {
          await pedo.refreshFromServer(widget.userId);
        }
      },
    );
  }
  }

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String unit;
  final String label;

  const _StatCard({
    required this.icon,
    required this.color,
    required this.value,
    required this.unit,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PedoColors.card(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: PedoColors.text(context),
                    ),
                  ),
                  TextSpan(
                    text: ' $unit',
                    style: TextStyle(
                      fontSize: 12,
                      color: PedoColors.muted(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: PedoColors.muted(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Banner({
    required this.color,
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(color: color),
              ),
            ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color primaryColor;
  final Color accentColor;

  _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.primaryColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 20.0;
    final center = size.center(Offset.zero);
    final radius = (size.width - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, track);

    if (progress <= 0) return;

    final sweep = 2 * math.pi * progress;

    final arc = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: [
          primaryColor,
          accentColor,
          primaryColor,
        ],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      arc,
    );

    final angle = -math.pi / 2 + sweep;

    final dot = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );

    canvas.drawCircle(
      dot,
      stroke / 2 + 4,
      Paint()
        ..color = accentColor.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    canvas.drawCircle(
      dot,
      stroke / 2 - 3,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress ||
      old.trackColor != trackColor ||
      old.primaryColor != primaryColor ||
      old.accentColor != accentColor;
}