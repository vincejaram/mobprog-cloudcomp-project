import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/app_config.dart';
import '../../../core/services/world_time_service.dart';
import '../../../models/chat.dart';
import '../../../models/task_model.dart';
import '../../proof/services/streak_proof_service.dart';
import '../../friends/services/api_friends_service.dart';
import '../../tasks/services/tasks_service.dart';

//for auto-approval status ng daily step goal
enum StepApprovalStatus { idle, sending, approved, failed }

//global provider para tuloy-tuloy yung step tracking kahit closed si app
class PedometerProvider extends ChangeNotifier {
  StreamSubscription<StepCount>? _stepSub;
  StreamSubscription<PedestrianStatus>? _statusSub;

  TaskModel? _activeStepTask;
  String? _userUuid;
  int? _baselineHardwareSteps;
  int _dailySteps = 0;
  String _pedestrianStatus = 'unknown';
  String? _sensorError;
  bool _permissionDenied = false;
  bool _isSensorRunning = false;
  StepApprovalStatus _approvalStatus = StepApprovalStatus.idle;
  String _approvalMessage = '';

  TaskModel? get activeStepTask => _activeStepTask;
  bool get hasActiveStepTask => _activeStepTask != null;
  bool get isSensorRunning => _isSensorRunning;
  int get stepGoal => _activeStepTask?.stepGoal ?? 0;
  int get dailySteps => _dailySteps;
  String get pedestrianStatus => _pedestrianStatus;
  String? get sensorError => _sensorError;
  bool get permissionDenied => _permissionDenied;
  StepApprovalStatus get approvalStatus => _approvalStatus;
  String get approvalMessage => _approvalMessage;

  // tinatawag sa homescreen at taskscreen para i-sync kung may naka-log na step task
  Future<void> refreshFromServer(String userUuid) async {
    _userUuid = userUuid;
    try {
      final tasks = await TasksService().getTasks(userUuid: userUuid);
      await syncWithUserTasks(userUuid: userUuid, tasks: tasks);
    } catch (e) {
      debugPrint('Pedometer task sync note: $e');
    }
  }

  // naka-on lang pedometer pag may step task na naka-log, else off
  Future<void> syncWithUserTasks({
    required String userUuid,
    required List<TaskModel> tasks,
  }) async {
    _userUuid = userUuid;

    TaskModel? foundTask;
    for (final t in tasks) {
      if (t.isStepTask && !t.isCompleted) {
        foundTask = t;
        break;
      }
    }
    if (foundTask == null) {
      for (final t in tasks) {
        if (t.isStepTask) {
          foundTask = t;
          break;
        }
      }
    }

    //pag walang step task -> patayin agad pedometer
    if (foundTask == null) {
      _activeStepTask = null;
      _dailySteps = 0;
      _baselineHardwareSteps = null;
      _approvalStatus = StepApprovalStatus.idle;
      await _stopSensors();
      notifyListeners();
      return;
    }

    _activeStepTask = foundTask;
    if (foundTask.isCompleted) {
      _approvalStatus = StepApprovalStatus.approved;
      _approvalMessage = 'Goal reached! Approved for all streakmates.';
    } else if (_approvalStatus == StepApprovalStatus.approved) {
      _approvalStatus = StepApprovalStatus.idle;
    }

    await _loadSavedDailyState(userUuid);
    await _startSensors();
    notifyListeners();
  }

  // sine-save daily baseline per manila date sa sharedpreferences para di mawala steps kahit closed yung app and mag-reset every day
  Future<void> _loadSavedDailyState(String userUuid) async {
    final prefs = await SharedPreferences.getInstance();
    final todayKey = WorldTimeService.manilaTodayDateKey;
    final savedDate = prefs.getString('pedo_date_$userUuid');

    if (savedDate != todayKey) {
      _baselineHardwareSteps = null;
      _dailySteps = 0;
      await prefs.setString('pedo_date_$userUuid', todayKey);
      await prefs.remove('pedo_baseline_$userUuid');
      await prefs.setInt('pedo_steps_$userUuid', 0);
    } else {
      _baselineHardwareSteps = prefs.getInt('pedo_baseline_$userUuid');
      _dailySteps = prefs.getInt('pedo_steps_$userUuid') ?? 0;
    }
  }

  // updated steps sa local storage
  Future<void> _persistDailyState() async {
    if (_userUuid == null) return;
    final prefs = await SharedPreferences.getInstance();
    final todayKey = WorldTimeService.manilaTodayDateKey;
    await prefs.setString('pedo_date_$_userUuid', todayKey);
    if (_baselineHardwareSteps != null) {
      await prefs.setInt('pedo_baseline_$_userUuid', _baselineHardwareSteps!);
    }
    await prefs.setInt('pedo_steps_$_userUuid', _dailySteps);
  }

  Future<bool> requestActivityPermission() async {
    if (kIsWeb) return false;
    if (await Permission.activityRecognition.isGranted) return true;
    final status = await Permission.activityRecognition.request();
    return status == PermissionStatus.granted;
  }

  // binubuksan hardware step sensor stream
  Future<void> _startSensors() async {
    if (_isSensorRunning) return;
    if (kIsWeb) {
      _sensorError = 'Step sensor requires Android or iOS device.';
      return;
    }

    final granted = await requestActivityPermission();
    if (!granted) {
      _permissionDenied = true;
      notifyListeners();
      return;
    }

    _permissionDenied = false;
    _isSensorRunning = true;

    _statusSub = Pedometer.pedestrianStatusStream.listen(
      (event) {
        _pedestrianStatus = event.status;
        notifyListeners();
      },
      onError: (_) {
        _pedestrianStatus = 'unavailable';
        notifyListeners();
      },
    );

    _stepSub = Pedometer.stepCountStream.listen(
      (event) async {
        //auto-reset pag nag-midnight manila time while nakabukas app
        if (_userUuid != null) {
          final prefs = await SharedPreferences.getInstance();
          final savedDate = prefs.getString('pedo_date_$_userUuid');
          if (savedDate != WorldTimeService.manilaTodayDateKey) {
            _baselineHardwareSteps = event.steps;
            _dailySteps = 0;
          }
        }

        //safe reset if nag-reboot yung phone
        if (_baselineHardwareSteps == null ||
            event.steps < _baselineHardwareSteps!) {
          _baselineHardwareSteps = event.steps;
        }

        _dailySteps = event.steps - _baselineHardwareSteps!;
        _sensorError = null;
        await _persistDailyState();
        notifyListeners();

        //auto-approve task for all streakmates pag na-reach na target steps
        if (_activeStepTask != null &&
            !_activeStepTask!.isCompleted &&
            _dailySteps >= stepGoal &&
            _approvalStatus == StepApprovalStatus.idle) {
          await approveGoalForAllStreakmates();
        }
      },
      onError: (_) {
        _sensorError = 'Step counter not available on this device.';
        notifyListeners();
      },
    );
  }

  // pinapatay yung sensor pag walang step task
  Future<void> _stopSensors() async {
    await _stepSub?.cancel();
    await _statusSub?.cancel();
    _stepSub = null;
    _statusSub = null;
    _isSensorRunning = false;
  }

  Future<void> resetTodaySteps() async {
    if (_baselineHardwareSteps != null) {
      _baselineHardwareSteps = _baselineHardwareSteps! + _dailySteps;
    }
    _dailySteps = 0;
    await _persistDailyState();
    notifyListeners();
  }

  //auto-approve task + send approved step proof sa LAHAT ng accepted streakmates
  Future<void> approveGoalForAllStreakmates() async {
    final task = _activeStepTask;
    final userUuid = _userUuid;
    if (task == null || userUuid == null || userUuid.isEmpty) return;
    if (_approvalStatus == StepApprovalStatus.sending) return;

    _approvalStatus = StepApprovalStatus.sending;
    _approvalMessage = '';
    notifyListeners();

    try {
      // 1. call backend /auto_approval
      final approveUri = Uri.parse('${AppConfig.baseUrl}/auto_approval');
      await http
          .post(
            approveUri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'uuid': userUuid, 'taskid': task.taskId}),
          )
          .timeout(const Duration(seconds: 15));

      // 2. mark task completed in TasksService
      await TasksService().updateTaskStatus(task: task, isCompleted: true);
      _activeStepTask = task.copyWith(isCompleted: true);

      // 3. broadcast approved step proof to ALL accepted streakmates
      final friendsList =
          await ApiFriendsService().getFriends(userUuid: userUuid);
      // filter accepted friends using status string from friendmodel
      final acceptedFriends = friendsList
          .where((f) => f.status.toString().toLowerCase() == 'accepted')
          .toList();
      final streakService = StreakProofService();
      final proofMsg =
          '👟 Completed $_dailySteps / ${task.stepGoal} steps for "${task.title}"! (Auto-approved)';

      for (final friend in acceptedFriends) {
        if (friend.friendUuid.isEmpty || friend.friendUuid == userUuid) continue;
        try {
          await streakService.sendStreakMessage(
            senderUuid: userUuid,
            buddyUuid: friend.friendUuid,
            messageText: proofMsg,
            messageType: 'proof_approved',
            taskId: task.taskId,
            taskCategory: task.category,
            taskTitle: task.title,
            proofStatus: ProofStatus.approved,
          );
          await streakService.recordCompletion(
            uuid: userUuid,
            buddyUuid: friend.friendUuid,
          );
        } catch (e) {
          debugPrint('Streakmate step notify note (${friend.friendUuid}): $e');
        }
      }

      _approvalStatus = StepApprovalStatus.approved;
      _approvalMessage =
          'Goal reached! "${task.title}" auto-approved for all streakmates.';
    } catch (e) {
      _approvalStatus = StepApprovalStatus.failed;
      _approvalMessage = e.toString().replaceFirst('Exception: ', '');
    }

    notifyListeners();
  }

  @override
  void dispose() {
    _stopSensors();
    super.dispose();
  }
}