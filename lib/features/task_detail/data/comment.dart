import 'package:equatable/equatable.dart';

import '../../auth/data/user.dart';

class Comment extends Equatable {
  const Comment({required this.id, required this.taskId, required this.body, required this.user, required this.createdAt});

  factory Comment.fromJson(Map<String, dynamic> j) => Comment(
        id: j['id'] as String,
        taskId: j['taskId'] as String,
        body: j['body'] as String,
        user: User.fromJson(j['user'] as Map<String, dynamic>),
        createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
      );

  final String id;
  final String taskId;
  final String body;
  final User user;
  final DateTime createdAt;

  @override
  List<Object?> get props => [id, taskId, body, user, createdAt];
}

class ActivityEntry extends Equatable {
  const ActivityEntry({required this.id, required this.action, required this.user, required this.createdAt, this.meta});

  factory ActivityEntry.fromJson(Map<String, dynamic> j) => ActivityEntry(
        id: j['id'] as String,
        action: j['action'] as String,
        user: User.fromJson(j['user'] as Map<String, dynamic>),
        createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
        meta: j['meta'] as Map<String, dynamic>?,
      );

  final String id;
  final String action;
  final User user;
  final DateTime createdAt;
  final Map<String, dynamic>? meta;

  @override
  List<Object?> get props => [id, action, user, createdAt, meta];
}
