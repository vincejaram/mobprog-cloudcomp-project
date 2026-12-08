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

  const TaskModel({
    required this.taskId,
    required this.userUuid,
    required this.title,
    this.description = '',
    required this.category,
    required this.dueDate,
    this.isCompleted = false,
    required this.createdAt,
  });

  TaskStatusTag get statusTag {
    if (isCompleted) {
      return TaskStatusTag.complete;
    }
    if (dueDate.isBefore(DateTime.now())) {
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
        DateTime.now().add(const Duration(hours: 6));

    return TaskModel(
      taskId: json['taskId']?.toString() ?? '',
      userUuid: json['uuid']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Others',
      dueDate: parsedDue,
      isCompleted: parsedCompleted,
      createdAt: json['createdAt']?.toString() ?? '',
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
    );
  }
}
