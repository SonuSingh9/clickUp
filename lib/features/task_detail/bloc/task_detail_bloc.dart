import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../realtime/realtime_repository.dart';
import '../../tasks/data/task.dart';
import '../../tasks/data/task_repository.dart';
import '../data/comment.dart';

// ---------- Events ----------

sealed class TaskDetailEvent extends Equatable {
  const TaskDetailEvent();
  @override
  List<Object?> get props => [];
}

final class TaskDetailRequested extends TaskDetailEvent {
  const TaskDetailRequested();
}

/// Edit the task itself or one of its subtasks (matched by id).
final class TaskDetailEdited extends TaskDetailEvent {
  const TaskDetailEdited(this.update);
  final TaskUpdate update;
  @override
  List<Object?> get props => [update];
}

final class SubtaskAdded extends TaskDetailEvent {
  const SubtaskAdded(this.title);
  final String title;
  @override
  List<Object?> get props => [title];
}

final class SubtaskDeleted extends TaskDetailEvent {
  const SubtaskDeleted(this.subtaskId);
  final String subtaskId;
  @override
  List<Object?> get props => [subtaskId];
}

final class CommentAdded extends TaskDetailEvent {
  const CommentAdded(this.body);
  final String body;
  @override
  List<Object?> get props => [body];
}

final class CommentDeleted extends TaskDetailEvent {
  const CommentDeleted(this.commentId);
  final String commentId;
  @override
  List<Object?> get props => [commentId];
}

final class TaskDetailDeleteRequested extends TaskDetailEvent {
  const TaskDetailDeleteRequested();
}

final class _RemoteTask extends TaskDetailEvent {
  const _RemoteTask(this.task);
  final Task task;
  @override
  List<Object?> get props => [task];
}

final class _RemoteTaskDeleted extends TaskDetailEvent {
  const _RemoteTaskDeleted(this.taskId);
  final String taskId;
  @override
  List<Object?> get props => [taskId];
}

final class _RemoteComment extends TaskDetailEvent {
  const _RemoteComment(this.comment);
  final Comment comment;
  @override
  List<Object?> get props => [comment];
}

final class _RemoteCommentDeleted extends TaskDetailEvent {
  const _RemoteCommentDeleted(this.commentId);
  final String commentId;
  @override
  List<Object?> get props => [commentId];
}

// ---------- State ----------

enum TaskDetailStatus { loading, ready, failure, deleted }

class TaskDetailState extends Equatable {
  const TaskDetailState({
    this.status = TaskDetailStatus.loading,
    this.task,
    this.subtasks = const [],
    this.comments = const [],
    this.activity = const [],
    this.notice,
  });

  final TaskDetailStatus status;
  final Task? task;
  final List<Task> subtasks;
  final List<Comment> comments;
  final List<ActivityEntry> activity;
  final String? notice;

  TaskDetailState copyWith({
    TaskDetailStatus? status,
    Task? task,
    List<Task>? subtasks,
    List<Comment>? comments,
    List<ActivityEntry>? activity,
    String? notice,
  }) =>
      TaskDetailState(
        status: status ?? this.status,
        task: task ?? this.task,
        subtasks: subtasks ?? this.subtasks,
        comments: comments ?? this.comments,
        activity: activity ?? this.activity,
        notice: notice,
      );

  @override
  List<Object?> get props => [status, task, subtasks, comments, activity, notice];
}

// ---------- Bloc ----------

/// Detail panel for one task: description, subtasks, comments, activity — live via realtime.
class TaskDetailBloc extends Bloc<TaskDetailEvent, TaskDetailState> {
  TaskDetailBloc({
    required this.taskId,
    required TaskRepository repository,
    required RealtimeRepository realtime,
    this.onTaskChanged,
    this.onTaskDeleted,
  })  : _repo = repository,
        super(const TaskDetailState()) {
    on<TaskDetailRequested>(_onRequested);
    on<TaskDetailEdited>(_onEdited);
    on<SubtaskAdded>(_onSubtaskAdded);
    on<SubtaskDeleted>(_onSubtaskDeleted);
    on<CommentAdded>(_onCommentAdded);
    on<CommentDeleted>(_onCommentDeleted);
    on<TaskDetailDeleteRequested>(_onDelete);
    on<_RemoteTask>((e, emit) => _applyTask(emit, e.task));
    on<_RemoteTaskDeleted>((e, emit) {
      if (e.taskId == taskId) {
        emit(state.copyWith(status: TaskDetailStatus.deleted));
      } else {
        emit(state.copyWith(subtasks: state.subtasks.where((s) => s.id != e.taskId).toList()));
      }
    });
    on<_RemoteComment>((e, emit) {
      if (state.comments.any((c) => c.id == e.comment.id)) return;
      emit(state.copyWith(comments: [...state.comments, e.comment]));
    });
    on<_RemoteCommentDeleted>(
      (e, emit) => emit(state.copyWith(comments: state.comments.where((c) => c.id != e.commentId).toList())),
    );

    _sub = realtime.events.listen((e) {
      final d = e.data;
      switch (e.name) {
        case 'task:created' || 'task:updated':
          final t = Task.fromJson(Map<String, dynamic>.from(d['task'] as Map));
          if (t.id == taskId || t.parentTaskId == taskId) add(_RemoteTask(t));
        case 'task:deleted' when d['taskId'] == taskId || d['parentTaskId'] == taskId:
          add(_RemoteTaskDeleted(d['taskId'] as String));
        case 'comment:created' when d['taskId'] == taskId:
          add(_RemoteComment(Comment.fromJson(Map<String, dynamic>.from(d['comment'] as Map))));
        case 'comment:deleted' when d['taskId'] == taskId:
          add(_RemoteCommentDeleted(d['commentId'] as String));
        default:
          break;
      }
    });
  }

  final String taskId;
  final TaskRepository _repo;

  /// Lets the list behind the panel update immediately, even without a realtime connection.
  final void Function(Task task)? onTaskChanged;
  final void Function(String taskId)? onTaskDeleted;

  late final StreamSubscription<RealtimeEvent> _sub;

  Future<void> _onRequested(TaskDetailRequested event, Emitter<TaskDetailState> emit) async {
    try {
      final (task, subtasks) = await _repo.fetchTaskDetail(taskId);
      emit(state.copyWith(status: TaskDetailStatus.ready, task: task, subtasks: subtasks));
      final comments = await _repo.fetchComments(taskId);
      final activity = await _repo.fetchActivity(taskId);
      emit(state.copyWith(comments: comments, activity: activity));
    } catch (e) {
      if (state.task == null) {
        emit(state.copyWith(status: TaskDetailStatus.failure, notice: describeError(e)));
      } else {
        emit(state.copyWith(notice: describeError(e)));
      }
    }
  }

  void _applyTask(Emitter<TaskDetailState> emit, Task t) {
    if (t.id == taskId) {
      emit(state.copyWith(task: t));
    } else {
      final i = state.subtasks.indexWhere((s) => s.id == t.id);
      emit(state.copyWith(subtasks: i == -1 ? [...state.subtasks, t] : ([...state.subtasks]..[i] = t)));
    }
  }

  Future<void> _refreshActivity(Emitter<TaskDetailState> emit) async {
    try {
      emit(state.copyWith(activity: await _repo.fetchActivity(taskId)));
    } catch (_) {
      // Activity is secondary; ignore.
    }
  }

  Future<void> _onEdited(TaskDetailEdited event, Emitter<TaskDetailState> emit) async {
    final target = event.update.optimistic;
    final previous = target.id == taskId ? state.task : state.subtasks.where((s) => s.id == target.id).firstOrNull;
    _applyTask(emit, target);
    try {
      final saved = await _repo.updateTask(target.id, event.update.patch);
      _applyTask(emit, saved);
      if (saved.id == taskId) onTaskChanged?.call(saved);
      await _refreshActivity(emit);
    } catch (e) {
      if (previous != null) _applyTask(emit, previous);
      emit(state.copyWith(notice: describeError(e)));
    }
  }

  Future<void> _onSubtaskAdded(SubtaskAdded event, Emitter<TaskDetailState> emit) async {
    final task = state.task;
    if (task == null) return;
    try {
      final sub = await _repo.createTask(task.listId, TaskDraft(title: event.title), parentTaskId: taskId);
      _applyTask(emit, sub);
    } catch (e) {
      emit(state.copyWith(notice: describeError(e)));
    }
  }

  Future<void> _onSubtaskDeleted(SubtaskDeleted event, Emitter<TaskDetailState> emit) async {
    final before = state.subtasks;
    emit(state.copyWith(subtasks: before.where((s) => s.id != event.subtaskId).toList()));
    try {
      await _repo.deleteTask(event.subtaskId);
    } catch (e) {
      emit(state.copyWith(subtasks: before, notice: describeError(e)));
    }
  }

  Future<void> _onCommentAdded(CommentAdded event, Emitter<TaskDetailState> emit) async {
    try {
      final c = await _repo.addComment(taskId, event.body);
      if (!state.comments.any((x) => x.id == c.id)) emit(state.copyWith(comments: [...state.comments, c]));
      await _refreshActivity(emit);
    } catch (e) {
      emit(state.copyWith(notice: describeError(e)));
    }
  }

  Future<void> _onCommentDeleted(CommentDeleted event, Emitter<TaskDetailState> emit) async {
    final before = state.comments;
    emit(state.copyWith(comments: before.where((c) => c.id != event.commentId).toList()));
    try {
      await _repo.deleteComment(event.commentId);
    } catch (e) {
      emit(state.copyWith(comments: before, notice: describeError(e)));
    }
  }

  Future<void> _onDelete(TaskDetailDeleteRequested event, Emitter<TaskDetailState> emit) async {
    try {
      await _repo.deleteTask(taskId);
      onTaskDeleted?.call(taskId);
      emit(state.copyWith(status: TaskDetailStatus.deleted));
    } catch (e) {
      emit(state.copyWith(notice: describeError(e)));
    }
  }

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
