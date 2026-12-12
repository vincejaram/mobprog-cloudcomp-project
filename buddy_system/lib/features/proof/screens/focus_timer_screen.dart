import 'dart:async';
import 'dart:math' as math;

import 'package:buddy_system/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/app_feedback.dart';
import '../../../models/chat.dart';
import '../../friends/providers/friends_provider.dart';
import '../../tasks/providers/tasks_provider.dart';
import '../services/streak_proof_service.dart';

enum FocusTimerStatus { running, gracePeriod, completed, failed }

class FocusTimerScreen extends StatefulWidget {
  final String userUuid;
  final String taskId;
  final String taskTitle;
  final String taskCategory;
  final int durationMinutes;
  final int? durationSeconds;
  final List<String> targetBuddyUuids;
  final int gracePeriodSeconds;
  final bool isAutoApprove;

  const FocusTimerScreen({
    super.key,
    required this.userUuid,
    required this.taskId,
    required this.taskTitle,
    required this.taskCategory,
    required this.durationMinutes,
    this.durationSeconds,
    required this.targetBuddyUuids,
    this.gracePeriodSeconds = 5,
    this.isAutoApprove = false,
  });

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen>
    with WidgetsBindingObserver {
  final StreakProofService _streakService = StreakProofService();

  late final int _totalSeconds;
  late int _remainingSeconds;
  Timer? _countdownTimer;

  FocusTimerStatus _status = FocusTimerStatus.running;
  DateTime? _leftAppAt;
  int _graceRemaining = 5;
  Timer? _graceTicker;

  bool _isSubmittingProof = false;
  bool _proofSubmitted = false;
  String? _submitError;
  final Set<String> _sentBuddyUuids = {};

  String get _durationLabel {
    if (_totalSeconds < 60) {
      return '$_totalSeconds-sec';
    }
    final mins = (_totalSeconds / 60).round();
    return '$mins-min';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _totalSeconds =
        widget.durationSeconds != null && widget.durationSeconds! > 0
        ? widget.durationSeconds!
        : math.max(1, widget.durationMinutes) * 60;

    _remainingSeconds = _totalSeconds;
    _graceRemaining = widget.gracePeriodSeconds;
    _startCountdown();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _graceTicker?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _countdownTimer?.cancel();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_status != FocusTimerStatus.running &&
          _status != FocusTimerStatus.gracePeriod) {
        timer.cancel();
        return;
      }

      if (_status != FocusTimerStatus.running) {
        return;
      }

      if (_remainingSeconds <= 1) {
        timer.cancel();
        _graceTicker?.cancel();

        setState(() {
          _remainingSeconds = 0;
          _status = FocusTimerStatus.completed;
        });

        _handleTimerCompleted();
      } else {
        setState(() {
          _remainingSeconds--;
        });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_status == FocusTimerStatus.completed ||
        _status == FocusTimerStatus.failed) {
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (_leftAppAt == null) {
        _leftAppAt = DateTime.now();

        setState(() {
          _status = FocusTimerStatus.gracePeriod;
          _graceRemaining = widget.gracePeriodSeconds;
        });

        _graceTicker?.cancel();

        _graceTicker = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted || _leftAppAt == null) {
            t.cancel();
            return;
          }

          final elapsed = DateTime.now().difference(_leftAppAt!).inSeconds;
          final left = widget.gracePeriodSeconds - elapsed;

          if (left <= 0) {
            t.cancel();
            _failSession(
              'You left the app for more than ${widget.gracePeriodSeconds} seconds.',
            );
          } else {
            setState(() => _graceRemaining = left);
          }
        });
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_leftAppAt != null) {
        final awaySeconds = DateTime.now().difference(_leftAppAt!).inSeconds;

        _graceTicker?.cancel();
        _leftAppAt = null;

        if (awaySeconds > widget.gracePeriodSeconds) {
          _failSession(
            'You were away for ${awaySeconds}s (limit: ${widget.gracePeriodSeconds}s).',
          );
        } else if (_status == FocusTimerStatus.gracePeriod) {
          setState(() {
            _status = FocusTimerStatus.running;
            _graceRemaining = widget.gracePeriodSeconds;
          });

          AppSnackBar.showSuccess(
            context,
            'Welcome back! Timer resumed within ${widget.gracePeriodSeconds}-sec grace period.',
          );
        }
      }
    }
  }

  void _failSession(String reason) {
    _countdownTimer?.cancel();
    _graceTicker?.cancel();

    if (!mounted) return;

    setState(() {
      _status = FocusTimerStatus.failed;
      _submitError = reason;
    });
  }

  void _restartSession() {
    _countdownTimer?.cancel();
    _graceTicker?.cancel();

    setState(() {
      _leftAppAt = null;
      _remainingSeconds = _totalSeconds;
      _graceRemaining = widget.gracePeriodSeconds;
      _status = FocusTimerStatus.running;
      _submitError = null;
      _proofSubmitted = false;
      _sentBuddyUuids.clear();
    });

    _startCountdown();
  }

  /// Always resolve all accepted buddies so Focus Timer is always Send to All
  Future<List<String>> _resolveAllRecipientBuddies() async {
    final friendsProvider = context.read<FriendsProvider>();
    if (friendsProvider.acceptedFriends.isEmpty &&
        !friendsProvider.isLoadingFriends) {
      await friendsProvider.loadFriends(widget.userUuid);
    }

    final merged = <String>{
      ...widget.targetBuddyUuids.where(
        (id) => id.isNotEmpty && id != widget.userUuid,
      ),
      ...friendsProvider.acceptedFriends
          .map((f) => f.friendUuid)
          .where((id) => id.isNotEmpty && id != widget.userUuid),
    };

    return merged.toList();
  }

  Future<void> _handleTimerCompleted() async {
    if (_isSubmittingProof || _proofSubmitted) return;

    setState(() {
      _isSubmittingProof = true;
      _submitError = null;
    });

    try {
      final validBuddies = await _resolveAllRecipientBuddies();

      if (validBuddies.isEmpty) {
        throw Exception('No accepted buddy found to send timer proof.');
      }

      if (widget.isAutoApprove) {
        await _streakService.autoApproveTask(
          uuid: widget.userUuid,
          taskId: widget.taskId,
        );

        // Refresh TasksProvider immediately so TaskScreen shows the task as completed
        if (mounted) {
          await context.read<TasksProvider>().loadTasks(widget.userUuid);
        }
      }

      final proofText = widget.isAutoApprove
          ? 'Completed locked $_durationLabel Focus Timer for "${widget.taskTitle}" (Auto-Approved)'
          : 'Completed $_durationLabel Focus Timer for "${widget.taskTitle}"';

      for (final buddyUuid in validBuddies) {
        if (_sentBuddyUuids.contains(buddyUuid)) {
          continue;
        }

        await _streakService.sendStreakMessage(
          senderUuid: widget.userUuid,
          buddyUuid: buddyUuid,
          messageText: proofText,
          messageType: widget.isAutoApprove
              ? 'proof_approved'
              : 'proof_pending',
          taskId: widget.taskId,
          taskCategory: widget.taskCategory,
          taskTitle: widget.taskTitle,
          proofStatus: widget.isAutoApprove
              ? ProofStatus.approved
              : ProofStatus.pending,
        );

        _sentBuddyUuids.add(buddyUuid);
      }

      if (!mounted) return;

      setState(() {
        _isSubmittingProof = false;
        _proofSubmitted = true;
      });

      AppSnackBar.showSuccess(
        context,
        widget.isAutoApprove
            ? 'Focus goal complete! Task auto-approved & sent to all buddies.'
            : 'Focus session complete! Proof sent to all buddies for approval.',
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isSubmittingProof = false;
        _submitError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _confirmCancel() async {
    if (_status == FocusTimerStatus.completed ||
        _status == FocusTimerStatus.failed) {
      Navigator.of(context).pop(_proofSubmitted);
      return;
    }

    final shouldLeave = await AppDialogs.showConfirmation(
      context: context,
      title: 'Cancel Focus Timer?',
      message:
          'Leaving now will end your $_durationLabel session and discard your progress.',
      confirmLabel: 'Leave & End',
      isDestructive: true,
    );

    if (shouldLeave && mounted) {
      _countdownTimer?.cancel();
      _graceTicker?.cancel();
      Navigator.of(context).pop(false);
    }
  }

  String _formatClock(int totalSecs) {
    final mins = totalSecs ~/ 60;
    final secs = totalSecs % 60;

    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Color get _surfaceColor => Theme.of(context).colorScheme.surface;
  Color get _textColor => Theme.of(context).colorScheme.onSurface;
  Color get _mutedColor =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
  Color get _borderColor => Theme.of(context).colorScheme.outline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final progress = ((_totalSeconds - _remainingSeconds) / _totalSeconds)
        .clamp(0.0, 1.0);

    final isLocked =
        _status == FocusTimerStatus.running ||
        _status == FocusTimerStatus.gracePeriod;

    final primary = AppColors.primary;
    final accent = AppColors.accent;
    final success = AppColors.success;
    final warning = AppColors.warning;
    final error = colorScheme.error;

    final statusColor = _status == FocusTimerStatus.failed
        ? error
        : _status == FocusTimerStatus.completed
        ? success
        : primary;

    return PopScope(
      canPop: !isLocked,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmCancel();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: theme.scaffoldBackgroundColor,
          foregroundColor: colorScheme.onSurface,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: _confirmCancel,
          ),
          title: const Text('Focus Timer'),
          centerTitle: true,
        ),

        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        constraints.maxHeight -
                        48, // 48 = top + bottom padding (24 * 2)
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: _surfaceColor,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: _borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.timer_rounded,
                                    color: accent,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${widget.taskCategory} • $_durationLabel goal',
                                      style: TextStyle(
                                        color: primary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                widget.taskTitle,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: _textColor,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        if (_status == FocusTimerStatus.gracePeriod)
                          _statusBanner(
                            color: warning,
                            icon: Icons.warning_amber_rounded,
                            text:
                                'Return to BuddySystem immediately! Canceling in $_graceRemaining s...',
                          ),

                        if (_status == FocusTimerStatus.failed)
                          _statusBanner(
                            color: error,
                            icon: Icons.cancel_rounded,
                            text:
                                _submitError ??
                                'Focus session was interrupted.',
                          ),

                        if (_status == FocusTimerStatus.completed &&
                            _proofSubmitted)
                          _statusBanner(
                            color: success,
                            icon: Icons.check_circle_rounded,
                            text: widget.isAutoApprove
                                ? 'Session complete! Task auto-approved across all ${_sentBuddyUuids.length} buddy(s).'
                                : 'Session complete! Proof sent to all ${_sentBuddyUuids.length} buddy(s) for approval.',
                          ),

                        if (_status == FocusTimerStatus.completed &&
                            _submitError != null)
                          _statusBanner(
                            color: error,
                            icon: Icons.cloud_off_rounded,
                            text: 'Failed to send proof: $_submitError',
                          ),

                        const Spacer(),

                        SizedBox(
                          width: 250,
                          height: 250,
                          child: CustomPaint(
                            painter: _TimerRingPainter(
                              progress: progress,
                              ringColor: statusColor,
                              trackColor: _borderColor.withValues(alpha: 0.35),
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _status == FocusTimerStatus.completed
                                        ? Icons.verified_rounded
                                        : _status == FocusTimerStatus.failed
                                        ? Icons.lock_open_rounded
                                        : Icons.lock_clock_rounded,
                                    color: _status == FocusTimerStatus.failed
                                        ? error
                                        : accent,
                                    size: 30,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _formatClock(_remainingSeconds),
                                    style: TextStyle(
                                      fontSize: 48,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -1,
                                      color: _textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    switch (_status) {
                                      FocusTimerStatus.running =>
                                        'Stay on this screen to complete',
                                      FocusTimerStatus.gracePeriod =>
                                        'Grace period active...',
                                      FocusTimerStatus.completed =>
                                        'Goal Reached!',
                                      FocusTimerStatus.failed =>
                                        'Session Canceled',
                                    },
                                    style: TextStyle(
                                      color: _mutedColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        const Spacer(),
                        if (isLocked)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              'Leaving the app for more than ${widget.gracePeriodSeconds} seconds resets this session.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _mutedColor,
                                fontSize: 12,
                              ),
                            ),
                          ),

                        if (isLocked)
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _confirmCancel,
                              icon: const Icon(Icons.stop_circle_outlined),
                              label: const Text('Give Up & Cancel'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: error,
                                side: BorderSide(color: error),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          )
                        else if (_status == FocusTimerStatus.failed)
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () =>
                                      Navigator.of(context).pop(false),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _textColor,
                                    side: BorderSide(color: _borderColor),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  child: const Text('Exit'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _restartSession,
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Try Again'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        else if (_status == FocusTimerStatus.completed)
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _isSubmittingProof
                                  ? null
                                  : _submitError != null
                                  ? _handleTimerCompleted
                                  : () => Navigator.of(context).pop(true),
                              icon: _isSubmittingProof
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      _submitError != null
                                          ? Icons.refresh_rounded
                                          : Icons.check_circle_rounded,
                                    ),
                              label: Text(
                                _isSubmittingProof
                                    ? 'Sending Proof...'
                                    : _submitError != null
                                    ? 'Retry Sending Proof'
                                    : 'Done',
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: _submitError != null
                                    ? error
                                    : success,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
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
        ),

        // body: SafeArea(
        //   child: Padding(
        //     padding: const EdgeInsets.all(24),
        //     child: Column(
        //       children: [
        //         Container(
        //           width: double.infinity,
        //           padding: const EdgeInsets.all(16),
        //           decoration: BoxDecoration(
        //             color: _surfaceColor,
        //             borderRadius: BorderRadius.circular(18),
        //             border: Border.all(color: _borderColor),
        //           ),
        //           child: Column(
        //             crossAxisAlignment: CrossAxisAlignment.start,
        //             children: [
        //               Row(
        //                 children: [
        //                   Icon(
        //                     Icons.timer_rounded,
        //                     color: accent,
        //                     size: 18,
        //                   ),
        //                   const SizedBox(width: 8),
        //                   Expanded(
        //                     child: Text(
        //                       '${widget.taskCategory} • $_durationLabel goal',
        //                       style: TextStyle(
        //                         color: primary,
        //                         fontWeight: FontWeight.w600,
        //                         fontSize: 12,
        //                       ),
        //                     ),
        //                   ),
        //                 ],
        //               ),
        //               const SizedBox(height: 6),
        //               Text(
        //                 widget.taskTitle,
        //                 style: TextStyle(
        //                   fontSize: 18,
        //                   fontWeight: FontWeight.bold,
        //                   color: _textColor,
        //                 ),
        //                 maxLines: 2,
        //                 overflow: TextOverflow.ellipsis,
        //               ),
        //             ],
        //           ),
        //         ),
        //         const SizedBox(height: 16),

        //         if (_status == FocusTimerStatus.gracePeriod)
        //           _statusBanner(
        //             color: warning,
        //             icon: Icons.warning_amber_rounded,
        //             text:
        //                 'Return to BuddySystem immediately! Canceling in $_graceRemaining s...',
        //           ),

        //         if (_status == FocusTimerStatus.failed)
        //           _statusBanner(
        //             color: error,
        //             icon: Icons.cancel_rounded,
        //             text: _submitError ?? 'Focus session was interrupted.',
        //           ),

        //         if (_status == FocusTimerStatus.completed && _proofSubmitted)
        //           _statusBanner(
        //             color: success,
        //             icon: Icons.check_circle_rounded,
        //             text: widget.isAutoApprove
        //                 ? 'Session complete! Task auto-approved across all ${_sentBuddyUuids.length} buddy(s).'
        //                 : 'Session complete! Proof sent to all ${_sentBuddyUuids.length} buddy(s) for approval.',
        //           ),

        //         if (_status == FocusTimerStatus.completed &&
        //             _submitError != null)
        //           _statusBanner(
        //             color: error,
        //             icon: Icons.cloud_off_rounded,
        //             text: 'Failed to send proof: $_submitError',
        //           ),

        //         const Spacer(),

        //         SizedBox(
        //           width: 250,
        //           height: 250,
        //           child: CustomPaint(
        //             painter: _TimerRingPainter(
        //               progress: progress,
        //               ringColor: statusColor,
        //               trackColor: _borderColor.withValues(alpha: 0.35),
        //             ),
        //             child: Center(
        //               child: Column(
        //                 mainAxisSize: MainAxisSize.min,
        //                 children: [
        //                   Icon(
        //                     _status == FocusTimerStatus.completed
        //                         ? Icons.verified_rounded
        //                         : _status == FocusTimerStatus.failed
        //                             ? Icons.lock_open_rounded
        //                             : Icons.lock_clock_rounded,
        //                     color: _status == FocusTimerStatus.failed
        //                         ? error
        //                         : accent,
        //                     size: 30,
        //                   ),
        //                   const SizedBox(height: 8),
        //                   Text(
        //                     _formatClock(_remainingSeconds),
        //                     style: TextStyle(
        //                       fontSize: 48,
        //                       fontWeight: FontWeight.w900,
        //                       letterSpacing: -1,
        //                       color: _textColor,
        //                     ),
        //                   ),
        //                   const SizedBox(height: 4),
        //                   Text(
        //                     switch (_status) {
        //                       FocusTimerStatus.running =>
        //                         'Stay on this screen to complete',
        //                       FocusTimerStatus.gracePeriod =>
        //                         'Grace period active...',
        //                       FocusTimerStatus.completed => 'Goal Reached!',
        //                       FocusTimerStatus.failed => 'Session Canceled',
        //                     },
        //                     style: TextStyle(
        //                       color: _mutedColor,
        //                       fontSize: 13,
        //                     ),
        //                   ),
        //                 ],
        //               ),
        //             ),
        //           ),
        //         ),

        //         const Spacer(),
        //         if (isLocked)
        //           Padding(
        //             padding: const EdgeInsets.only(bottom: 16),
        //             child: Text(
        //               'Leaving the app for more than ${widget.gracePeriodSeconds} seconds resets this session.',
        //               textAlign: TextAlign.center,
        //               style: TextStyle(
        //                 color: _mutedColor,
        //                 fontSize: 12,
        //               ),
        //             ),
        //           ),

        //         if (isLocked)
        //           SizedBox(
        //             width: double.infinity,
        //             child: OutlinedButton.icon(
        //               onPressed: _confirmCancel,
        //               icon: const Icon(Icons.stop_circle_outlined),
        //               label: const Text('Give Up & Cancel'),
        //               style: OutlinedButton.styleFrom(
        //                 foregroundColor: error,
        //                 side: BorderSide(color: error),
        //                 padding: const EdgeInsets.symmetric(vertical: 16),
        //                 shape: RoundedRectangleBorder(
        //                   borderRadius: BorderRadius.circular(16),
        //                 ),
        //               ),
        //             ),
        //           )
        //         else if (_status == FocusTimerStatus.failed)
        //           Row(
        //             children: [
        //               Expanded(
        //                 child: OutlinedButton(
        //                   onPressed: () => Navigator.of(context).pop(false),
        //                   style: OutlinedButton.styleFrom(
        //                     foregroundColor: _textColor,
        //                     side: BorderSide(color: _borderColor),
        //                     padding: const EdgeInsets.symmetric(vertical: 16),
        //                     shape: RoundedRectangleBorder(
        //                       borderRadius: BorderRadius.circular(16),
        //                     ),
        //                   ),
        //                   child: const Text('Exit'),
        //                 ),
        //               ),
        //               const SizedBox(width: 12),
        //               Expanded(
        //                 child: FilledButton.icon(
        //                   onPressed: _restartSession,
        //                   icon: const Icon(Icons.refresh_rounded),
        //                   label: const Text('Try Again'),
        //                   style: FilledButton.styleFrom(
        //                     backgroundColor: primary,
        //                     foregroundColor: Colors.white,
        //                     padding: const EdgeInsets.symmetric(vertical: 16),
        //                     shape: RoundedRectangleBorder(
        //                       borderRadius: BorderRadius.circular(16),
        //                     ),
        //                   ),
        //                 ),
        //               ),
        //             ],
        //           )
        //         else if (_status == FocusTimerStatus.completed)
        //           SizedBox(
        //             width: double.infinity,
        //             child: FilledButton.icon(
        //               onPressed: _isSubmittingProof
        //                   ? null
        //                   : _submitError != null
        //                       ? _handleTimerCompleted
        //                       : () => Navigator.of(context).pop(true),
        //               icon: _isSubmittingProof
        //                   ? const SizedBox(
        //                       width: 18,
        //                       height: 18,
        //                       child: CircularProgressIndicator(
        //                         strokeWidth: 2,
        //                         color: Colors.white,
        //                       ),
        //                     )
        //                   : Icon(
        //                       _submitError != null
        //                           ? Icons.refresh_rounded
        //                           : Icons.check_circle_rounded,
        //                     ),
        //               label: Text(
        //                 _isSubmittingProof
        //                     ? 'Sending Proof...'
        //                     : _submitError != null
        //                         ? 'Retry Sending Proof'
        //                         : 'Done',
        //               ),
        //               style: FilledButton.styleFrom(
        //                 backgroundColor:
        //                     _submitError != null ? error : success,
        //                 foregroundColor: Colors.white,
        //                 padding: const EdgeInsets.symmetric(vertical: 16),
        //                 shape: RoundedRectangleBorder(
        //                   borderRadius: BorderRadius.circular(16),
        //                 ),
        //               ),
        //             ),
        //           ),
        //       ],
        //     ),
        //   ),
        // ),
      ),
    );
  }

  Widget _statusBanner({
    required Color color,
    required IconData icon,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color ringColor;
  final Color trackColor;

  _TimerRingPainter({
    required this.progress,
    required this.ringColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 18.0;
    final center = size.center(Offset.zero);
    final radius = (size.width - stroke) / 2;
    final rect = Rect.fromCircle(
      center: center,
      radius: radius,
    );

    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, track);

    if (progress <= 0) return;

    final sweep = 2 * math.pi * progress;

    final arc = Paint()
      ..color = ringColor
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
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter old) =>
      old.progress != progress ||
      old.ringColor != ringColor ||
      old.trackColor != trackColor;
}
