import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/json.dart';
import '../../realtime/realtime_repository.dart';
import '../data/task.dart';
import '../data/task_repository.dart';

// ---------- Filter & sort ----------

enum TaskSort {
  manual('Manual'),
  dueDate('Due date'),
  priority('Priority'),
  title('Title'),
  newest('Newest');

  const TaskSort(this.label);
  final String label;
}

class TaskFilter extends Equatable {
  const TaskFilter({this.assigneeId, this.priority, this.hideDone = false, this.query = ''});

  final String? assigneeId;
  final TaskPriority? priority;
  final bool hideDone;
  final String query;

  bool get isActive => assigneeId != null || priority != null || hideDone || query.isNotEmpty;

  bool matches(Task t) =>
      (assigneeId == null || t.assignee?.id == assigneeId) &&
      (priority == null || t.priority == priority) &&
      (!hideDone || !t.isDone) &&
      (query.isEmpty || t.title.toLowerCase().contains(query.toLowerCase()));

  TaskFilter copyWith({String? Function()? assigneeId, TaskPriority? Function()? priority, bool? hideDone, String? query}) =>
      TaskFilter(
        assigneeId: assigneeId != null ? assigneeId() : this.assigneeId,
        priority: priority != null ? priority() : this.priority,
        hideDone: hideDone ?? this.hideDone,
        query: query ?? this.query,
      );

  @override
  List<Object?> get props => [assigneeId, priority, hideDone, query];
}

int _compare(Task a, Task b, TaskSort sort) {
  int byPosition() => a.position.compareTo(b.position);
  return switch (sort) {
    TaskSort.manual => byPosition(),
    TaskSort.dueDate => a.dueDate == null
        ? (b.dueDate == null ? byPosition() : 1)
        : (b.dueDate == null ? -1 : a.dueDate!.compareTo(b.dueDate!)),
    TaskSort.priority => (a.priority?.index ?? 99).compareTo(b.priority?.index ?? 99),
    TaskSort.title => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    TaskSort.newest => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
  };
}

// ---------- Events ----------

sealed class TaskListEvent extends Equatable {
  const TaskListEvent();
  @override
  List<Object?> get props => [];
}

final class LoadTasks extends TaskListEvent {
  const LoadTasks();
}

final class CreateTask extends TaskListEvent {
  const CreateTask(this.draft);
  final TaskDraft draft;
  @override
  List<Object?> get props => [draft.title, draft.status];
}

final class UpdateTask extends TaskListEvent {
  const UpdateTask(this.update);
  final TaskUpdate update;
  @override
  List<Object?> get props => [update];
}

/// Board drag & drop: move [taskId] into [status], before [beforeTaskId] (or to the end).
final class MoveTask extends TaskListEvent {
  const MoveTask(this.taskId, this.status, {this.beforeTaskId});
  final String taskId;
  final TaskStatus status;
  final String? beforeTaskId;
  @override
  List<Object?> get props => [taskId, status, beforeTaskId];
}

final class DeleteTask extends TaskListEvent {
  const DeleteTask(this.taskId);
  final String taskId;
  @override
  List<Object?> get props => [taskId];
}

final class FilterChanged extends TaskListEvent {
  const FilterChanged(this.filter);
  final TaskFilter filter;
  @override
  List<Object?> get props => [filter];
}

final class SortChanged extends TaskListEvent {
  const SortChanged(this.sort);
  final TaskSort sort;
  @override
  List<Object?> get props => [sort];
}

/// A newer copy of a task arrived (realtime push or the detail panel).
final class TaskUpserted extends TaskListEvent {
  const TaskUpserted(this.task);
  final Task task;
  @override
  List<Object?> get props => [task];
}

final class TaskRemoved extends TaskListEvent {
  const TaskRemoved(this.taskId);
  final String taskId;
  @override
  List<Object?> get props => [taskId];
}

final class TaskCountsChanged extends TaskListEvent {
  const TaskCountsChanged(this.taskId, {this.subtasks = 0, this.comments = 0});
  final String taskId;
  final int subtasks;
  final int comments;
  @override
  List<Object?> get props => [taskId, subtasks, comments];
}

// ---------- States ----------

sealed class TaskListState extends Equatable {
  const TaskListState();
  @override
  List<Object?> get props => [];
}

final class TaskListLoading extends TaskListState {
  const TaskListLoading();
}

final class TaskListError extends TaskListState {
  const TaskListError(this.message);
  final String message;
  @override
  List<Object?> get props => [message];
}

final class TaskListLoaded extends TaskListState {
  const TaskListLoaded({
    required this.tasks,
    this.filter = const TaskFilter(),
    this.sort = TaskSort.manual,
    this.refreshing = false,
    this.notice,
  });

  final List<Task> tasks;
  final TaskFilter filter;
  final TaskSort sort;

  /// True while showing cached data and fetching fresh data in the background.
  final bool refreshing;

  /// One-shot message for a snackbar (e.g. a failed optimistic update).
  final String? notice;

  /// Tasks after filter + sort: what the List view renders.
  List<Task> get visible => tasks.where(filter.matches).toList()..sort((a, b) => _compare(a, b, sort));

  /// Filtered tasks in one status, in manual (position) order: a Board column.
  List<Task> column(TaskStatus status) =>
      tasks.where((t) => t.status == status && filter.matches(t)).toList()..sort((a, b) => a.position.compareTo(b.position));

  TaskListLoaded copyWith({List<Task>? tasks, TaskFilter? filter, TaskSort? sort, bool? refreshing, String? notice}) =>
      TaskListLoaded(
        tasks: tasks ?? this.tasks,
        filter: filter ?? this.filter,
        sort: sort ?? this.sort,
        refreshing: refreshing ?? this.refreshing,
        notice: notice,
      );

  @override
  List<Object?> get props => [tasks, filter, sort, refreshing, notice];
}

// ---------- Bloc ----------

/// One instance per open List. Hydrated per list id, so a list opens instantly from cache.
/// The List, Board (and later Calendar) views all render this same state.
class TaskListBloc extends HydratedBloc<TaskListEvent, TaskListState> {
  TaskListBloc({required this.listId, required TaskRepository repository, required RealtimeRepository realtime})
      : _repo = repository,
        super(const TaskListLoading()) {
    on<LoadTasks>(_onLoad);
    on<CreateTask>(_onCreate);
    on<UpdateTask>(_onUpdate);
    on<MoveTask>(_onMove);
    on<DeleteTask>(_onDelete);
    on<FilterChanged>((e, emit) => _whenLoaded(emit, (s) => s.copyWith(filter: e.filter)));
    on<SortChanged>((e, emit) => _whenLoaded(emit, (s) => s.copyWith(sort: e.sort)));
    on<TaskUpserted>((e, emit) => _whenLoaded(emit, (s) => s.copyWith(tasks: _upsert(s.tasks, e.task))));
    on<TaskRemoved>(
      (e, emit) => _whenLoaded(emit, (s) => s.copyWith(tasks: s.tasks.where((t) => t.id != e.taskId).toList())),
    );
    on<TaskCountsChanged>((e, emit) => _whenLoaded(
          emit,
          (s) => s.copyWith(tasks: [
            for (final t in s.tasks)
              t.id == e.taskId
                  ? t.copyWith(
                      subtaskCount: (t.subtaskCount + e.subtasks).clamp(0, 1 << 30),
                      commentCount: (t.commentCount + e.comments).clamp(0, 1 << 30),
                    )
                  : t,
          ]),
        ));

    _sub = realtime.events.listen(_onRealtime);
  }

  final String listId;
  final TaskRepository _repo;
  late final StreamSubscription<RealtimeEvent> _sub;

  @override
  String get id => listId;

  void _onRealtime(RealtimeEvent e) {
    final data = e.data;
    switch (e.name) {
      case 'task:created' || 'task:updated':
        final task = Task.fromJson(Map<String, dynamic>.from(data['task'] as Map));
        if (task.parentTaskId != null) {
          if (e.name == 'task:created' && task.listId == listId) add(TaskCountsChanged(task.parentTaskId!, subtasks: 1));
        } else if (task.listId == listId) {
          add(TaskUpserted(task));
        } else if (data['previousListId'] == listId) {
          add(TaskRemoved(task.id));
        }
      case 'task:deleted' when data['listId'] == listId:
        final parent = data['parentTaskId'] as String?;
        add(parent == null ? TaskRemoved(data['taskId'] as String) : TaskCountsChanged(parent, subtasks: -1));
      case 'comment:created' when data['listId'] == listId:
        add(TaskCountsChanged(data['taskId'] as String, comments: 1));
      case 'comment:deleted':
        add(TaskCountsChanged(data['taskId'] as String, comments: -1));
      default:
        break;
    }
  }

  void _whenLoaded(Emitter<TaskListState> emit, TaskListLoaded Function(TaskListLoaded) change) {
    final s = state;
    if (s is TaskListLoaded) emit(change(s));
  }

  static List<Task> _upsert(List<Task> tasks, Task task) {
    final i = tasks.indexWhere((t) => t.id == task.id);
    if (i == -1) return [...tasks, task];
    return [...tasks]..[i] = task;
  }

  Future<void> _onLoad(LoadTasks event, Emitter<TaskListState> emit) async {
    final current = state;
    if (current is TaskListLoaded) {
      emit(current.copyWith(refreshing: true));
    } else {
      emit(const TaskListLoading());
    }
    try {
      final tasks = await _repo.fetchTasks(listId);
      final s = state;
      emit(s is TaskListLoaded ? s.copyWith(tasks: tasks, refreshing: false) : TaskListLoaded(tasks: tasks));
    } catch (e) {
      final s = state;
      // Keep showing cached tasks when offline; only show a full error with nothing to show.
      emit(s is TaskListLoaded ? s.copyWith(refreshing: false, notice: describeError(e)) : TaskListError(describeError(e)));
    }
  }

  Future<void> _onCreate(CreateTask event, Emitter<TaskListState> emit) async {
    try {
      final task = await _repo.createTask(listId, event.draft);
      _whenLoaded(emit, (s) => s.copyWith(tasks: _upsert(s.tasks, task)));
    } catch (e) {
      _whenLoaded(emit, (s) => s.copyWith(notice: describeError(e)));
    }
  }

  /// Optimistic: apply locally, send to the server, revert on failure.
  Future<void> _onUpdate(UpdateTask event, Emitter<TaskListState> emit) async {
    final s = state;
    if (s is! TaskListLoaded) return;
    final previous = s.tasks.where((t) => t.id == event.update.optimistic.id).firstOrNull;
    emit(s.copyWith(tasks: _upsert(s.tasks, event.update.optimistic)));
    try {
      final saved = await _repo.updateTask(event.update.optimistic.id, event.update.patch);
      _whenLoaded(emit, (s) => s.copyWith(tasks: _upsert(s.tasks, saved)));
    } catch (e) {
      _whenLoaded(emit, (s) => s.copyWith(
            tasks: previous == null ? s.tasks : _upsert(s.tasks, previous),
            notice: describeError(e),
          ));
    }
  }

  Future<void> _onMove(MoveTask event, Emitter<TaskListState> emit) async {
    final s = state;
    if (s is! TaskListLoaded) return;
    final task = s.tasks.where((t) => t.id == event.taskId).firstOrNull;
    if (task == null || event.taskId == event.beforeTaskId) return;
    // Fractional positions: insert between neighbours without renumbering the column.
    final column = s.tasks.where((t) => t.status == event.status && t.id != task.id).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    final idx = event.beforeTaskId == null ? -1 : column.indexWhere((t) => t.id == event.beforeTaskId);
    final double position;
    if (idx == -1) {
      position = (column.lastOrNull?.position ?? 0) + 1000;
    } else {
      final after = column[idx].position;
      final before = idx == 0 ? after - 2000 : column[idx - 1].position;
      position = (before + after) / 2;
    }
    if (task.status == event.status && task.position == position) return;
    add(UpdateTask(TaskUpdate(task.copyWith(status: event.status, position: position), {
      if (task.status != event.status) 'status': event.status.api,
      'position': position,
    })));
  }

  Future<void> _onDelete(DeleteTask event, Emitter<TaskListState> emit) async {
    final s = state;
    if (s is! TaskListLoaded) return;
    final removed = s.tasks.where((t) => t.id == event.taskId).firstOrNull;
    emit(s.copyWith(tasks: s.tasks.where((t) => t.id != event.taskId).toList()));
    try {
      await _repo.deleteTask(event.taskId);
    } catch (e) {
      _whenLoaded(emit, (s) => s.copyWith(
            tasks: removed == null ? s.tasks : _upsert(s.tasks, removed),
            notice: describeError(e),
          ));
    }
  }

  @override
  TaskListState? fromJson(Map<String, dynamic> json) {
    try {
      return TaskListLoaded(
        tasks: [for (final t in json['tasks'] as List) Task.fromJson(deepCastJson(t))],
        sort: TaskSort.values.byName(json['sort'] as String? ?? 'manual'),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(TaskListState state) => switch (state) {
        TaskListLoaded(:final tasks, :final sort) => {
            'tasks': [for (final t in tasks) t.toJson()],
            'sort': sort.name,
          },
        _ => null,
      };

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
