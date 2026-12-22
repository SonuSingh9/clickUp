import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../auth/data/user.dart';

enum TaskStatus {
  todo('todo', 'To Do', Color(0xFF87909E)),
  inProgress('in_progress', 'In Progress', Color(0xFF4194F6)),
  review('review', 'Review', Color(0xFFF5A623)),
  done('done', 'Done', Color(0xFF2EA44F));

  const TaskStatus(this.api, this.label, this.color);
  final String api;
  final String label;
  final Color color;

  static TaskStatus parse(String? v) => values.firstWhere((s) => s.api == v, orElse: () => todo);
}

enum TaskPriority {
  urgent('Urgent', Color(0xFFE5484D)),
  high('High', Color(0xFFF5A623)),
  normal('Normal', Color(0xFF4194F6)),
  low('Low', Color(0xFF87909E));

  const TaskPriority(this.label, this.color);
  final String label;
  final Color color;

  static TaskPriority? parse(String? v) => values.where((p) => p.name == v).firstOrNull;
}

class Task extends Equatable {
  const Task({
    required this.id,
    required this.listId,
    required this.title,
    this.description,
    this.status = TaskStatus.todo,
    this.priority,
    this.assignee,
    this.dueDate,
    this.parentTaskId,
    this.position = 0,
    this.subtaskCount = 0,
    this.commentCount = 0,
    this.createdById,
    this.createdAt,
    this.updatedAt,
  });

  factory Task.fromJson(Map<String, dynamic> j) {
    final count = j['_count'] as Map<String, dynamic>?;
    return Task(
      id: j['id'] as String,
      listId: j['listId'] as String,
      title: j['title'] as String,
      description: j['description'] as String?,
      status: TaskStatus.parse(j['status'] as String?),
      priority: TaskPriority.parse(j['priority'] as String?),
      assignee: j['assignee'] == null ? null : User.fromJson(j['assignee'] as Map<String, dynamic>),
      dueDate: DateTime.tryParse(j['dueDate'] as String? ?? '')?.toLocal(),
      parentTaskId: j['parentTaskId'] as String?,
      position: (j['position'] as num?)?.toDouble() ?? 0,
      subtaskCount: (count?['subtasks'] as num?)?.toInt() ?? 0,
      commentCount: (count?['comments'] as num?)?.toInt() ?? 0,
      createdById: j['createdById'] as String?,
      createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '')?.toLocal(),
      updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '')?.toLocal(),
    );
  }

  final String id;
  final String listId;
  final String title;
  final String? description;
  final TaskStatus status;
  final TaskPriority? priority;
  final User? assignee;
  final DateTime? dueDate;
  final String? parentTaskId;
  final double position;
  final int subtaskCount;
  final int commentCount;
  final String? createdById;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isDone => status == TaskStatus.done;

  bool get isOverdue {
    final due = dueDate;
    if (due == null || isDone) return false;
    final now = DateTime.now();
    return due.isBefore(DateTime(now.year, now.month, now.day));
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'listId': listId,
        'title': title,
        'description': description,
        'status': status.api,
        'priority': priority?.name,
        'assignee': assignee?.toJson(),
        'dueDate': dueDate?.toUtc().toIso8601String(),
        'parentTaskId': parentTaskId,
        'position': position,
        '_count': {'subtasks': subtaskCount, 'comments': commentCount},
        'createdById': createdById,
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'updatedAt': updatedAt?.toUtc().toIso8601String(),
      };

  /// Nullable fields take a getter so they can be cleared: `copyWith(priority: () => null)`.
  Task copyWith({
    String? title,
    String? Function()? description,
    TaskStatus? status,
    TaskPriority? Function()? priority,
    User? Function()? assignee,
    DateTime? Function()? dueDate,
    double? position,
    int? subtaskCount,
    int? commentCount,
    String? listId,
  }) =>
      Task(
        id: id,
        listId: listId ?? this.listId,
        title: title ?? this.title,
        description: description != null ? description() : this.description,
        status: status ?? this.status,
        priority: priority != null ? priority() : this.priority,
        assignee: assignee != null ? assignee() : this.assignee,
        dueDate: dueDate != null ? dueDate() : this.dueDate,
        parentTaskId: parentTaskId,
        position: position ?? this.position,
        subtaskCount: subtaskCount ?? this.subtaskCount,
        commentCount: commentCount ?? this.commentCount,
        createdById: createdById,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  @override
  List<Object?> get props => [
        id, listId, title, description, status, priority, assignee, dueDate, //
        parentTaskId, position, subtaskCount, commentCount, createdById, createdAt, updatedAt,
      ];
}

/// One edit: the optimistic local result plus the PATCH body that the server needs.
class TaskUpdate extends Equatable {
  const TaskUpdate(this.optimistic, this.patch);

  factory TaskUpdate.title(Task t, String title) => TaskUpdate(t.copyWith(title: title), {'title': title});

  factory TaskUpdate.description(Task t, String? d) =>
      TaskUpdate(t.copyWith(description: () => d), {'description': d});

  factory TaskUpdate.status(Task t, TaskStatus s, {double? position}) => TaskUpdate(
        t.copyWith(status: s, position: position),
        {'status': s.api, 'position': ?position},
      );

  factory TaskUpdate.priority(Task t, TaskPriority? p) =>
      TaskUpdate(t.copyWith(priority: () => p), {'priority': p?.name});

  factory TaskUpdate.assignee(Task t, User? u) => TaskUpdate(t.copyWith(assignee: () => u), {'assigneeId': u?.id});

  factory TaskUpdate.dueDate(Task t, DateTime? d) =>
      TaskUpdate(t.copyWith(dueDate: () => d), {'dueDate': d?.toUtc().toIso8601String()});

  final Task optimistic;
  final Map<String, Object?> patch;

  @override
  List<Object?> get props => [optimistic, patch];
}

class TaskDraft {
  const TaskDraft({required this.title, this.status = TaskStatus.todo, this.priority, this.assigneeId, this.dueDate, this.description});

  final String title;
  final TaskStatus status;
  final TaskPriority? priority;
  final String? assigneeId;
  final DateTime? dueDate;
  final String? description;

  Map<String, Object?> toJson() => {
        'title': title,
        'status': status.api,
        'priority': ?priority?.name,
        'assigneeId': ?assigneeId,
        'dueDate': ?dueDate?.toUtc().toIso8601String(),
        'description': ?description,
      };
}

class SearchHit {
  const SearchHit({required this.id, required this.title, required this.status, required this.listId, required this.listName});

  factory SearchHit.fromJson(Map<String, dynamic> j) => SearchHit(
        id: j['id'] as String,
        title: j['title'] as String,
        status: TaskStatus.parse(j['status'] as String?),
        listId: j['listId'] as String,
        listName: j['listName'] as String,
      );

  final String id;
  final String title;
  final TaskStatus status;
  final String listId;
  final String listName;
}
