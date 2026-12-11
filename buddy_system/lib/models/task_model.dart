import '../core/services/world_time_service.dart';

enum TaskStatusTag { incomplete, complete }

class TaskModel {
  final String taskId;
  final String userUuid;
  final String title;
  final String description;
  final String category;
  final DateTime dueDate;
  final bool isCompleted;
  final String createdAt;
  final String? completedDate;
  final int? stepGoal;
  final int? timerMinutes;
  final String? removeStartingDate;

  const TaskModel({
    required this.taskId,
    required this.userUuid,
    required this.title,
    this.description = '',
    required this.category,
    required this.dueDate,
    this.isCompleted = false,
    required this.createdAt,
    this.completedDate,
    this.stepGoal,
    this.timerMinutes,
    this.removeStartingDate,
  });

  bool get isStepTask => stepGoal != null && stepGoal! > 0;
  bool get isTimerTask => timerMinutes != null && timerMinutes! > 0;
  bool get isScheduledForRemoval =>
      removeStartingDate != null && removeStartingDate!.isNotEmpty;

  // linis description para matanggal [steps:XXXX] or [timer:XX] markers
  String get cleanDescription {
    return description
        .replaceAll(RegExp(r'\[steps:\d+\]'), '')
        .replaceAll(RegExp(r'\[timer:\d+\]'), '')
        .trim();
  }

  TaskStatusTag get statusTag {
    return isCompleted ? TaskStatusTag.complete : TaskStatusTag.incomplete;
  }

  String get statusLabel {
    return isCompleted ? 'Complete' : 'Incomplete';
  }

  static DateTime get todayManilaDeadline {
    final now = WorldTimeService.currentManilaTime;
    return DateTime(now.year, now.month, now.day, 23, 59, 59);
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

  static String? extractManilaDateKey(dynamic raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    if (str.isEmpty) return null;
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(str)) return str;

    DateTime? dt;
    if (raw is num) {
      final ms = raw > 10000000000 ? raw.toInt() : (raw * 1000).toInt();
      dt = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    } else {
      dt = DateTime.tryParse(str)?.toUtc();
    }
    if (dt == null) return null;
    final manila = dt.add(const Duration(hours: 8));
    final y = manila.year.toString().padLeft(4, '0');
    final m = manila.month.toString().padLeft(2, '0');
    final d = manila.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  factory TaskModel.fromJson(Map<String, dynamic> json) {
    final rawCompleted = json['isCompleted'];
    bool parsedCompleted = false;
    if (rawCompleted is bool) {
      parsedCompleted = rawCompleted;
    } else if (rawCompleted != null) {
      parsedCompleted = rawCompleted.toString().toLowerCase() == 'true';
    }

    final parsedCompletedDate = extractManilaDateKey(
      json['completedDate'] ?? json['completedAt'] ?? json['updatedAt'],
    );

    return TaskModel(
      taskId: json['taskId']?.toString() ?? '',
      userUuid: json['uuid']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Others',
      dueDate: todayManilaDeadline,
      isCompleted: parsedCompleted,
      createdAt: json['createdAt']?.toString() ?? '',
      completedDate: parsedCompletedDate,
      stepGoal: extractStepGoal(json),
      timerMinutes: extractTimerMinutes(json),
      removeStartingDate: json['removeStartingDate']?.toString(),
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
      if (completedDate != null) 'completedDate': completedDate,
      if (stepGoal != null) 'stepGoal': stepGoal,
      if (timerMinutes != null) 'timerMinutes': timerMinutes,
      if (removeStartingDate != null) 'removeStartingDate': removeStartingDate,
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
    String? completedDate,
    bool clearCompletedDate = false,
    int? stepGoal,
    int? timerMinutes,
    String? removeStartingDate,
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
      completedDate:
          clearCompletedDate ? null : (completedDate ?? this.completedDate),
      stepGoal: stepGoal ?? this.stepGoal,
      timerMinutes: timerMinutes ?? this.timerMinutes,
      removeStartingDate: removeStartingDate ?? this.removeStartingDate,
    );
  }
}