import '../core/services/world_time_service.dart';

enum TaskStatusTag { incomplete, complete, pastDue }

class TaskModel {
  final String taskId;
  final String userUuid;
  final String title;
  final String description;
  final String category;
  final DateTime dueDate;
  final bool isCompleted;
  final String createdAt;
  final int? stepGoal;
  final int? timerMinutes;

  const TaskModel({
    required this.taskId,
    required this.userUuid,
    required this.title,
    this.description = '',
    required this.category,
    required this.dueDate,
    this.isCompleted = false,
    required this.createdAt,
    this.stepGoal,
    this.timerMinutes,
  });

  bool get isStepTask => stepGoal != null && stepGoal! > 0;
  bool get isTimerTask => timerMinutes != null && timerMinutes! > 0;

  // clean description without the internal [steps:XXXX] or [timer:XX] markers
  String get cleanDescription {
    return description
        .replaceAll(RegExp(r'\[steps:\d+\]'), '')
        .replaceAll(RegExp(r'\[timer:\d+\]'), '')
        .trim();
  }

  TaskStatusTag get statusTag {
    if (isCompleted) {
      return TaskStatusTag.complete;
    }
    if (dueDate.isBefore(WorldTimeService.currentManilaTime)) {
      return TaskStatusTag.pastDue;
    }
    return TaskStatusTag.incomplete;
  }

  String get statusLabel {
    switch (statusTag) {
      case TaskStatusTag.complete:
        return 'Complete';
      case TaskStatusTag.pastDue:
        return 'Past Due';
      case TaskStatusTag.incomplete:
        return 'Incomplete';
    }
  }

  static int? extractStepGoal(Map<String, dynamic> json) {
    if (json['stepGoal'] != null) {
      final parsed = int.tryParse(json['stepGoal'].toString());
      if (parsed != null && parsed > 0) return parsed;
    }
    final desc = json['description']?.toString() ?? '';
    final match = RegExp(r'\[steps:(\d+)\]').firstMatch(desc);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  static int? extractTimerMinutes(Map<String, dynamic> json) {
    if (json['timerMinutes'] != null) {
      final parsed = int.tryParse(json['timerMinutes'].toString());
      if (parsed != null && parsed > 0) return parsed;
    }
    final desc = json['description']?.toString() ?? '';
    final match = RegExp(r'\[timer:(\d+)\]').firstMatch(desc);
    if (match != null) {
      return int.tryParse(match.group(1)!);
    }
    return null;
  }

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    final rawCompleted = json['isCompleted'];
    bool parsedCompleted = false;
    if (rawCompleted is bool) {
      parsedCompleted = rawCompleted;
    } else if (rawCompleted != null) {
      parsedCompleted = rawCompleted.toString().toLowerCase() == 'true';
    }

    final parsedDue =
        DateTime.tryParse(json['dueDate']?.toString() ?? '') ??
        WorldTimeService.currentManilaTime.add(const Duration(hours: 6));

    return TaskModel(
      taskId: json['taskId']?.toString() ?? '',
      userUuid: json['uuid']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Others',
      dueDate: parsedDue,
      isCompleted: parsedCompleted,
      createdAt: json['createdAt']?.toString() ?? '',
      stepGoal: extractStepGoal(json),
      timerMinutes: extractTimerMinutes(json),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'taskId': taskId,
      'uuid': userUuid,
      'title': title,
      'description': description,
      'category': category,
      'dueDate': dueDate.toIso8601String(),
      'isCompleted': isCompleted,
      'status': statusLabel,
      'createdAt': createdAt,
      if (stepGoal != null) 'stepGoal': stepGoal,
      if (timerMinutes != null) 'timerMinutes': timerMinutes,
    };
  }

  TaskModel copyWith({
    String? taskId,
    String? userUuid,
    String? title,
    String? description,
    String? category,
    DateTime? dueDate,
    bool? isCompleted,
    String? createdAt,
    int? stepGoal,
    int? timerMinutes,
  }) {
    return TaskModel(
      taskId: taskId ?? this.taskId,
      userUuid: userUuid ?? this.userUuid,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      dueDate: dueDate ?? this.dueDate,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt ?? this.createdAt,
      stepGoal: stepGoal ?? this.stepGoal,
      timerMinutes: timerMinutes ?? this.timerMinutes,
    );
  }
}