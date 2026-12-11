import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/app_config.dart';
import '../../../core/services/world_time_service.dart';
import '../../../models/task_model.dart';

class TaskActionResult {
  final bool success;
  final String message;
  final TaskModel? task;

  const TaskActionResult({
    required this.success,
    required this.message,
    this.task,
  });

  factory TaskActionResult.success({
    required String message,
    TaskModel? task,
  }) {
    return TaskActionResult(success: true, message: message, task: task);
  }

  factory TaskActionResult.failure(String message) {
    return TaskActionResult(success: false, message: message);
  }
}

class TasksService {
  static const String _localTasksPrefix = 'buddysystem_tasks_';

  static const List<String> predeterminedCategories = [
    'School',
    'Work',
    'Physical Activity',
    'Personal',
    'Others',
  ];

  //merge local and remote tasks para di mawala yung mga na-log na tasks
  List<TaskModel> _mergeTasks(
    List<TaskModel> remoteTasks,
    List<TaskModel> localTasks,
  ) {
    final mergedById = <String, TaskModel>{};

    for (final task in localTasks) {
      mergedById[task.taskId] = task;
    }
    for (final task in remoteTasks) {
      final existingLocal = mergedById[task.taskId];
      final preservedRemoveDate =
          task.removeStartingDate ?? existingLocal?.removeStartingDate;

      if (task.isCompleted &&
          task.completedDate == null &&
          existingLocal?.completedDate != null) {
        mergedById[task.taskId] = task.copyWith(
          completedDate: existingLocal!.completedDate,
          removeStartingDate: preservedRemoveDate,
        );
      } else {
        mergedById[task.taskId] = task.copyWith(
          removeStartingDate: preservedRemoveDate,
        );
      }
    }

    return mergedById.values.toList();
  }

  // auto-reset tasks that were completed on a previous Manila date and hide tasks scheduled for removal
  List<TaskModel> _applyDailyReset(List<TaskModel> tasks) {
    final todayKey = WorldTimeService.manilaTodayDateKey;

    final activeTasks = tasks.where((task) {
      final removeDate = task.removeStartingDate;
      if (removeDate != null &&
          removeDate.isNotEmpty &&
          removeDate.compareTo(todayKey) <= 0) {
        return false;
      }
      return true;
    });

    return activeTasks.map((task) {
      if (!task.isCompleted) return task;

      // If server returned isCompleted == true without a completedDate yet, treat it as completed today
      if (task.completedDate == null || task.completedDate!.isEmpty) {
        return task.copyWith(completedDate: todayKey);
      }

      if (task.completedDate != todayKey) {
        final resetTask = task.copyWith(
          isCompleted: false,
          clearCompletedDate: true,
        );
        unawaited(updateTaskStatus(task: resetTask, isCompleted: false));
        return resetTask;
      }

      return task;
    }).toList();
  }

  Future<List<TaskModel>> getTasks({required String userUuid}) async {
    final localTasks = await _loadLocalTasks(userUuid);

    try {
      // gamit uuid query param based on updated Lambda get_user()
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks',
        {'uuid': userUuid},
      );

      final response = await http.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (decoded['tasks'] is List) {
          final remoteTasks = (decoded['tasks'] as List)
              .map((item) => TaskModel.fromJson(item as Map<String, dynamic>))
              .toList();
          final merged = _applyDailyReset(_mergeTasks(remoteTasks, localTasks));
          await _cacheTasksLocally(userUuid, merged);
          return merged;
        }
      }
    } catch (_) {
      // Fallback to local storage when offline
    }

    final resetLocal = _applyDailyReset(localTasks);
    await _cacheTasksLocally(userUuid, resetLocal);
    return resetLocal;
  }

  Future<TaskActionResult> createTask({
    required String userUuid,
    required String title,
    required String description,
    required String category,
    required DateTime dueDate,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final fallbackId = 'task_${DateTime.now().millisecondsSinceEpoch}';

    final draftTask = TaskModel(
      taskId: fallbackId,
      userUuid: userUuid,
      title: title.trim(),
      description: description.trim(),
      category: category.trim(),
      dueDate: dueDate,
      isCompleted: false,
      createdAt: nowIso,
    );

    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks',
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'uuid': userUuid,
          'title': draftTask.title,
          'description': draftTask.description,
          'category': draftTask.category,
          'dueDate': draftTask.dueDate.toUtc().toIso8601String(),
        }),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final saved = decoded['data'] is Map<String, dynamic>
            ? TaskModel.fromJson(decoded['data'] as Map<String, dynamic>)
            : draftTask;
        await _upsertLocalTask(userUuid, saved);
        return TaskActionResult.success(
          message: decoded['message']?.toString() ?? 'Task logged!',
          task: saved,
        );
      }
    } catch (_) {
      // Local fallback
    }

    await _upsertLocalTask(userUuid, draftTask);
    return TaskActionResult.success(
      message: 'Task logged!',
      task: draftTask,
    );
  }

  Future<TaskActionResult> updateTaskStatus({
    required TaskModel task,
    required bool isCompleted,
  }) async {
    final todayKey = WorldTimeService.manilaTodayDateKey;
    final optimisticTask = task.copyWith(
      isCompleted: isCompleted,
      completedDate: isCompleted ? todayKey : null,
      clearCompletedDate: !isCompleted,
    );

    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks/update',
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'uuid': optimisticTask.userUuid,
          'taskId': optimisticTask.taskId,
          'isCompleted': optimisticTask.isCompleted,
          'completedDate': optimisticTask.completedDate,
        }),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final serverTask = decoded['data'] is Map<String, dynamic>
            ? TaskModel.fromJson(decoded['data'] as Map<String, dynamic>)
            : optimisticTask;
        final finalTask = serverTask.copyWith(
          completedDate: isCompleted
              ? (serverTask.completedDate ?? todayKey)
              : null,
          clearCompletedDate: !isCompleted,
        );
        await _upsertLocalTask(finalTask.userUuid, finalTask);
        return TaskActionResult.success(
          message: isCompleted
              ? 'Task marked as Complete!'
              : 'Task marked as ${finalTask.statusLabel}.',
          task: finalTask,
        );
      }
    } catch (_) {
      // Local fallback
    }

    await _upsertLocalTask(optimisticTask.userUuid, optimisticTask);
    return TaskActionResult.success(
      message: isCompleted
          ? 'Task marked as Complete!'
          : 'Task marked as ${optimisticTask.statusLabel}.',
      task: optimisticTask,
    );
  }

  Future<TaskActionResult> scheduleRemovalForTomorrow({
    required String userUuid,
    required String taskId,
    required String removeStartingDate,
  }) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks/update',
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'uuid': userUuid,
          'taskId': taskId,
          'removeStartingDate': removeStartingDate,
        }),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final updated = decoded['data'] is Map<String, dynamic>
            ? TaskModel.fromJson(decoded['data'] as Map<String, dynamic>)
            : null;
        if (updated != null) {
          await _upsertLocalTask(userUuid, updated);
        }
        return TaskActionResult.success(
          message: decoded['message']?.toString() ??
              'Task scheduled for removal tomorrow.',
          task: updated,
        );
      }
    } catch (_) {
      // Local fallback
    }

    final current = await _loadLocalTasks(userUuid);
    final idx = current.indexWhere((t) => t.taskId == taskId);
    TaskModel? fallbackUpdated;
    if (idx >= 0) {
      fallbackUpdated = current[idx].copyWith(
        removeStartingDate: removeStartingDate,
      );
      current[idx] = fallbackUpdated;
      await _cacheTasksLocally(userUuid, current);
    }

    return TaskActionResult.success(
      message: 'Task scheduled for removal tomorrow.',
      task: fallbackUpdated,
    );
  }

  Future<TaskActionResult> deleteTask({
    required String userUuid,
    required String taskId,
  }) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks/delete',
      );

      await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'uuid': userUuid, 'taskId': taskId}),
      );
    } catch (_) {
      // Local fallback
    }

    final current = await _loadLocalTasks(userUuid);
    current.removeWhere((t) => t.taskId == taskId);
    await _cacheTasksLocally(userUuid, current);

    return TaskActionResult.success(message: 'Task deleted.');
  }

  Future<List<TaskModel>> _loadLocalTasks(String userUuid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_localTasksPrefix$userUuid');
    if (raw == null || raw.isEmpty) {
      return [];
    }
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((item) => TaskModel.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> _cacheTasksLocally(
    String userUuid,
    List<TaskModel> tasks,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(tasks.map((t) => t.toJson()).toList());
    await prefs.setString('$_localTasksPrefix$userUuid', encoded);
  }

  Future<void> _upsertLocalTask(String userUuid, TaskModel task) async {
    final current = await _loadLocalTasks(userUuid);
    final index = current.indexWhere((t) => t.taskId == task.taskId);
    if (index >= 0) {
      current[index] = task;
    } else {
      current.insert(0, task);
    }
    await _cacheTasksLocally(userUuid, current);
  }
}