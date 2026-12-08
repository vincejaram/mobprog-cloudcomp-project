// Dependencies (pubspec.yaml):
//   pedometer: ^4.0.2
//   permission_handler: ^11.3.1
//   http: ^1.2.2
//
// Android: add to AndroidManifest.xml
//   <uses-permission android:name="android.permission.ACTIVITY_RECOGNITION"/>
// iOS: add NSMotionUsageDescription to Info.plist

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

class PedoColors {
  static const bg = Color(0xFF0F1222);
  static const card = Color(0xFF1A1E33);
  static const cardLight = Color(0xFF242942);
  static const primary = Color(0xFF6C63FF);
  static const accent = Color(0xFF00E0C6);
  static const orange = Color(0xFFFF8A4C);
  static const pink = Color(0xFFFF5C8A);
  static const text = Colors.white;
  static const muted = Color(0xFF8B90B0);
}

enum ApprovalState { idle, sending, approved, alreadyDone, failed }

class TaskApprovalResult {
  final ApprovalState state;
  final String message;
  const TaskApprovalResult(this.state, this.message);
}

class TaskApprovalService {
  final String approveUrl;
  const TaskApprovalService(this.approveUrl);

  Future<TaskApprovalResult> approve({
    required String userId,
    required String taskId,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse(approveUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'uuid': userId, 'taskid': taskId}),
          )
          .timeout(const Duration(seconds: 15));

      String message = '';
      try {
        message =
            (jsonDecode(res.body) as Map<String, dynamic>)['message']
                ?.toString() ??
            '';
      } catch (_) {}

      switch (res.statusCode) {
        case 200:
          return TaskApprovalResult(
            ApprovalState.approved,
            message.isEmpty ? 'Task approved' : message,
          );
        case 409:
          return TaskApprovalResult(
            ApprovalState.alreadyDone,
            message.isEmpty
                ? 'Task not found, expired, or already approved'
                : message,
          );
        default:
          return TaskApprovalResult(
            ApprovalState.failed,
            message.isEmpty ? 'Server error (${res.statusCode})' : message,
          );
      }
    } on TimeoutException {
      return const TaskApprovalResult(
        ApprovalState.failed,
        'Request timed out. Check your connection.',
      );
    } catch (_) {
      return const TaskApprovalResult(
        ApprovalState.failed,
        'Could not reach the server.',
      );
    }
  }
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
  StreamSubscription<StepCount>? _stepSub;
  StreamSubscription<PedestrianStatus>? _statusSub;
  int? _baseline;
  int _steps = 0;
  String _status = 'unknown';
  String? _error;
  bool _permissionDenied = false;
  late final int _goal;
  late final TaskApprovalService _approvalService;
  ApprovalState _approval = ApprovalState.idle;
  String _approvalMessage = '';

  final double _strideMeters = 0.762;
  final double _kcalPerStep = 0.04;

  late final AnimationController _pulse;

  // sample lang for weekly history
  final List<int> _weekHistory = [6420, 8210, 10350, 7120, 9450, 4300, 0];
  final List<String> _weekDays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    _goal = widget.stepGoal;
    _approvalService = TaskApprovalService(widget.approveUrl);
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _initPedometer();
  }

  @override
  void dispose() {
    _stepSub?.cancel();
    _statusSub?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Future<bool> _checkPermission() async {
    if (await Permission.activityRecognition.isGranted) return true;
    final result = await Permission.activityRecognition.request();
    return result == PermissionStatus.granted;
  }

  Future<void> _initPedometer() async {
    final granted = await _checkPermission();
    if (!mounted) return;
    if (!granted) {
      setState(() => _permissionDenied = true);
      return;
    }
    setState(() => _permissionDenied = false);

    _statusSub = Pedometer.pedestrianStatusStream.listen(
      (event) {
        if (!mounted) return;
        setState(() => _status = event.status);
      },
      onError: (e) {
        if (!mounted) return;
        setState(() => _status = 'unavailable');
      },
    );

    _stepSub = Pedometer.stepCountStream.listen(
      (event) {
        if (!mounted) return;
        setState(() {
          _baseline ??= event.steps;
          _steps = event.steps - _baseline!;
          _error = null;
        });
        if (_steps >= _goal && _approval == ApprovalState.idle) {
          _approveTask();
        }
      },
      onError: (e) {
        if (!mounted) return;
        setState(() => _error = 'Step counter not available on this device');
      },
    );
  }

  void _resetSteps() {
    setState(() {
      _baseline = _baseline == null ? null : _baseline! + _steps;
      _steps = 0;
    });
  }

  Future<void> _approveTask() async {
    if (_approval == ApprovalState.sending) return;
    setState(() {
      _approval = ApprovalState.sending;
      _approvalMessage = '';
    });
    final result = await _approvalService.approve(
      userId: widget.userId,
      taskId: widget.taskId,
    );
    if (!mounted) return;
    setState(() {
      _approval = result.state;
      _approvalMessage = result.message;
    });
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
    final progress = (_steps / _goal).clamp(0.0, 1.0);
    final km = _steps * _strideMeters / 1000;
    final kcal = _steps * _kcalPerStep;
    final minutes = (_steps / 100).round();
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
            onRefresh: _initPedometer,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                _buildHeader(),
                const SizedBox(height: 20),
                if (_permissionDenied) _buildPermissionBanner(),
                if (_error != null) _buildErrorBanner(_error!),
                if (_approval == ApprovalState.approved)
                  _Banner(
                    color: PedoColors.accent,
                    icon: Icons.emoji_events_rounded,
                    text: 'Goal reached! Your task was approved.',
                  ),
                if (_approval == ApprovalState.alreadyDone)
                  _Banner(
                    color: PedoColors.orange,
                    icon: Icons.info_outline_rounded,
                    text: _approvalMessage,
                  ),
                if (_approval == ApprovalState.failed)
                  _Banner(
                    color: PedoColors.pink,
                    icon: Icons.cloud_off_rounded,
                    text: 'Couldn\'t submit your task: $_approvalMessage',
                    actionLabel: 'Retry',
                    onAction: _approveTask,
                  ),
                _buildRing(progress),
                const SizedBox(height: 16),
                _buildStatusChip(),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        icon: Icons.local_fire_department_rounded,
                        color: PedoColors.orange,
                        value: kcal.toStringAsFixed(0),
                        unit: 'kcal',
                        label: 'Calories',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        icon: Icons.place_rounded,
                        color: PedoColors.accent,
                        value: km.toStringAsFixed(2),
                        unit: 'km',
                        label: 'Distance',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        icon: Icons.timer_rounded,
                        color: PedoColors.pink,
                        value: '$minutes',
                        unit: 'min',
                        label: 'Active',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _buildWeeklyChart(),
                const SizedBox(height: 24),
                _buildActions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final canPop = Navigator.of(context).canPop();
    return Row(
      children: [
        if (canPop) ...[
          Container(
            decoration: BoxDecoration(
              color: PedoColors.card,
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
                style: const TextStyle(color: PedoColors.muted, fontSize: 14),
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
            color: PedoColors.card,
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.flag_rounded,
                color: PedoColors.accent,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                _formatNumber(_goal),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRing(double progress) {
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
              painter: _RingPainter(progress: value),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.directions_walk_rounded,
                      color: PedoColors.accent,
                      size: 32,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatNumber(_steps),
                      style: const TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                    Text(
                      'of ${_formatNumber(_goal)} steps',
                      style: const TextStyle(
                        color: PedoColors.muted,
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
                        color: PedoColors.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${(value * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(
                          color: PedoColors.primary,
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

  Widget _buildStatusChip() {
    final walking = _status == 'walking';
    final stopped = _status == 'stopped';
    final color = walking
        ? PedoColors.accent
        : stopped
        ? PedoColors.orange
        : PedoColors.muted;
    final icon = walking
        ? Icons.directions_walk_rounded
        : stopped
        ? Icons.accessibility_new_rounded
        : Icons.help_outline_rounded;
    final label = walking
        ? 'Walking'
        : stopped
        ? 'Stopped'
        : _status == 'unavailable'
        ? 'Status unavailable'
        : 'Waiting for movement…';

    return Center(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: PedoColors.card,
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

  Widget _buildWeeklyChart() {
    final data = List<int>.from(_weekHistory);
    final todayIndex = DateTime.now().weekday - 1; // Mon = 0
    data[todayIndex] = _steps;
    final maxVal = math.max(data.reduce(math.max), _goal).toDouble();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: PedoColors.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'This week',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                'Avg ${_formatNumber((data.reduce((a, b) => a + b) / 7).round())}',
                style: const TextStyle(color: PedoColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (i) {
                final isToday = i == todayIndex;
                final hitGoal = data[i] >= _goal;
                final h = (data[i] / maxVal) * 110;
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 500),
                        height: math.max(h, 6),
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: isToday
                                ? [PedoColors.primary, PedoColors.accent]
                                : hitGoal
                                ? [
                                    PedoColors.accent.withValues(alpha: 0.5),
                                    PedoColors.accent.withValues(alpha: 0.8),
                                  ]
                                : [PedoColors.cardLight, PedoColors.cardLight],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _weekDays[i],
                        style: TextStyle(
                          color: isToday ? PedoColors.text : PedoColors.muted,
                          fontWeight: isToday
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _approval == ApprovalState.idle ? _resetSteps : null,
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Reset'),
            style: OutlinedButton.styleFrom(
              foregroundColor: PedoColors.text,
              side: const BorderSide(color: PedoColors.cardLight, width: 1.5),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            onPressed: _approval == ApprovalState.failed ? _approveTask : null,
            icon: _approval == ApprovalState.sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    _approval == ApprovalState.approved ||
                            _approval == ApprovalState.alreadyDone
                        ? Icons.check_circle_rounded
                        : _approval == ApprovalState.failed
                        ? Icons.refresh_rounded
                        : Icons.lock_clock_rounded,
                  ),
            label: Text(switch (_approval) {
              ApprovalState.idle =>
                '${_formatNumber(math.max(_goal - _steps, 0))} to go',
              ApprovalState.sending => 'Submitting…',
              ApprovalState.approved => 'Task done',
              ApprovalState.alreadyDone => 'Task closed',
              ApprovalState.failed => 'Retry',
            }),
            style: FilledButton.styleFrom(
              backgroundColor: PedoColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionBanner() {
    return _Banner(
      color: PedoColors.orange,
      icon: Icons.lock_outline_rounded,
      text: 'Activity permission is needed to count your steps.',
      actionLabel: 'Allow',
      onAction: () async {
        final status = await Permission.activityRecognition.request();
        if (status.isPermanentlyDenied) {
          await openAppSettings();
        } else {
          _initPedometer();
        }
      },
    );
  }

  Widget _buildErrorBanner(String msg) {
    return _Banner(
      color: PedoColors.pink,
      icon: Icons.error_outline_rounded,
      text: msg,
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
        color: PedoColors.card,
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
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: PedoColors.text,
                    ),
                  ),
                  TextSpan(
                    text: ' $unit',
                    style: const TextStyle(
                      fontSize: 12,
                      color: PedoColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: PedoColors.muted),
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
              child: Text(actionLabel!, style: TextStyle(color: color)),
            ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  _RingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 20.0;
    final center = size.center(Offset.zero);
    final radius = (size.width - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..color = PedoColors.card
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, track);

    if (progress <= 0) return;

    //progress tracker ni user
    final sweep = 2 * math.pi * progress;
    final arc = Paint()
      ..shader = const SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: [PedoColors.primary, PedoColors.accent, PedoColors.primary],
        transform: GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arc);

    final angle = -math.pi / 2 + sweep;
    final dot = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
    canvas.drawCircle(
      dot,
      stroke / 2 + 4,
      Paint()
        ..color = PedoColors.accent.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(dot, stroke / 2 - 3, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.progress != progress;
}
