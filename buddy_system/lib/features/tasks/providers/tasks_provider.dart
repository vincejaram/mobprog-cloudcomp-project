import 'package:flutter/foundation.dart';

import '../../../core/services/world_time_service.dart';
import '../../../models/task_model.dart';
import '../services/tasks_service.dart';

class TasksProvider extends ChangeNotifier {
  final TasksService _tasksService;

  TasksProvider({required TasksService tasksService})
      : _tasksService = tasksService;

  List<TaskModel> _tasks = [];
  String _selectedCategoryFilter = 'All';
  TaskStatusTag? _selectedStatusFilter;
  String _searchQuery = '';

  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  List<TaskModel> get allTasks => _tasks;
  List<String> get categories => TasksService.predeterminedCategories;
  String get selectedCategoryFilter => _selectedCategoryFilter;
  TaskStatusTag? get selectedStatusFilter => _selectedStatusFilter;
  String get searchQuery => _searchQuery;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  List<TaskModel> get filteredTasks {
    return _tasks.where((task) {
      final matchesCategory = _selectedCategoryFilter == 'All' ||
          task.category.toLowerCase() == _selectedCategoryFilter.toLowerCase();

      final matchesStatus = _selectedStatusFilter == null ||
          task.statusTag == _selectedStatusFilter;

      final query = _searchQuery.trim().toLowerCase();
      final matchesSearch = query.isEmpty ||
          task.title.toLowerCase().contains(query) ||
          task.description.toLowerCase().contains(query) ||
          task.category.toLowerCase().contains(query);

      return matchesCategory && matchesStatus && matchesSearch;
    }).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  }

  int get totalCount => _tasks.length;
  int get completeCount =>
      _tasks.where((t) => t.statusTag == TaskStatusTag.complete).length;
  int get incompleteCount =>
      _tasks.where((t) => t.statusTag == TaskStatusTag.incomplete).length;

  double get completionRate =>
      totalCount == 0 ? 0.0 : completeCount / totalCount;

  Map<String, int> get taskCountByCategory {
    final counts = <String, int>{};
    for (final cat in categories) {
      counts[cat] = 0;
    }
    for (final task in _tasks) {
      counts[task.category] = (counts[task.category] ?? 0) + 1;
    }
    return counts;
  }

  void setCategoryFilter(String category) {
    if (_selectedCategoryFilter == category) return;
    _selectedCategoryFilter = category;
    notifyListeners();
  }

  void setStatusFilter(TaskStatusTag? status) {
    if (_selectedStatusFilter == status) return;
    _selectedStatusFilter = status;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  void resetFilters() {
    _selectedCategoryFilter = 'All';
    _selectedStatusFilter = null;
    _searchQuery = '';
    notifyListeners();
  }

  Future<void> loadTasks(String userUuid) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      //syncing authoritative Manila time before i-load tasks para tama yung Past Due check
      await WorldTimeService.fetchAuthoritativeManilaTime();
      _tasks = await _tasksService.getTasks(userUuid: userUuid);
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<TaskActionResult> createTask({
    required String userUuid,
    required String title,
    required String description,
    required String category,
    required DateTime dueDate,
  }) async {
    if (_isSaving) {
      return TaskActionResult.failure('Saving task in progress.');
    }

    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    final result = await _tasksService.createTask(
      userUuid: userUuid,
      title: title,
      description: description,
      category: category,
      dueDate: dueDate,
    );

    _isSaving = false;
    if (result.success && result.task != null) {
      _tasks.insert(0, result.task!);
    } else {
      _errorMessage = result.message;
    }
    notifyListeners();
    return result;
  }

  Future<TaskActionResult> toggleTaskCompletion(TaskModel task) async {
    final nextState = !task.isCompleted;
    final result = await _tasksService.updateTaskStatus(
      task: task,
      isCompleted: nextState,
    );

    if (result.success && result.task != null) {
      final idx = _tasks.indexWhere((t) => t.taskId == task.taskId);
      if (idx >= 0) {
        _tasks[idx] = result.task!;
        notifyListeners();
      }
    }
    return result;
  }

  Future<TaskActionResult> deleteTask({
    required String userUuid,
    required String taskId,
  }) async {
    final result = await _tasksService.deleteTask(
      userUuid: userUuid,
      taskId: taskId,
    );

    if (result.success) {
      _tasks.removeWhere((t) => t.taskId == taskId);
      notifyListeners();
    }
    return result;
  }

  Future<TaskActionResult> scheduleTaskRemovalForTomorrow({
    required String userUuid,
    required String taskId,
  }) async {
    final tomorrow =
        WorldTimeService.currentManilaTime.add(const Duration(days: 1));
    final tomorrowIsoDate =
        '${tomorrow.year.toString().padLeft(4, '0')}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';

    final result = await _tasksService.scheduleRemovalForTomorrow(
      userUuid: userUuid,
      taskId: taskId,
      removeStartingDate: tomorrowIsoDate,
    );

    if (result.success) {
      final idx = _tasks.indexWhere((t) => t.taskId == taskId);
      if (idx >= 0) {
        _tasks[idx] = result.task ??
            _tasks[idx].copyWith(removeStartingDate: tomorrowIsoDate);
        notifyListeners();
      }
    } else {
      _errorMessage = result.message;
      notifyListeners();
    }
    return result;
  }
}