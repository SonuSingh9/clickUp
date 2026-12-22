import 'package:bloc_test/bloc_test.dart';
import 'package:click_up/core/api/api_client.dart';
import 'package:click_up/core/api/api_exception.dart';
import 'package:click_up/core/storage/token_storage.dart';
import 'package:click_up/features/auth/data/user.dart';
import 'package:click_up/features/realtime/realtime_repository.dart';
import 'package:click_up/features/tasks/bloc/task_list_bloc.dart';
import 'package:click_up/features/tasks/data/task.dart';
import 'package:click_up/features/tasks/data/task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:mocktail/mocktail.dart';

class MockTaskRepository extends Mock implements TaskRepository {}

class MockStorage extends Mock implements Storage {}

const alice = User(id: 'u1', email: 'a@x.dev', name: 'Alice');

Task task(String id, {TaskStatus status = TaskStatus.todo, double position = 1000, TaskPriority? priority, User? assignee, String title = ''}) =>
    Task(id: id, listId: 'L1', title: title.isEmpty ? 'Task $id' : title, status: status, position: position, priority: priority, assignee: assignee);

void main() {
  late MockTaskRepository repo;
  late RealtimeRepository realtime;

  setUpAll(() => registerFallbackValue(<String, Object?>{}));

  setUp(() {
    final storage = MockStorage();
    when(() => storage.read(any())).thenReturn(null);
    when(() => storage.write(any(), any<dynamic>())).thenAnswer((_) async {});
    HydratedBloc.storage = storage;
    repo = MockTaskRepository();
    realtime = RealtimeRepository(ApiClient(baseUrl: 'http://test', tokens: TokenStorage()));
  });

  TaskListBloc build() => TaskListBloc(listId: 'L1', repository: repo, realtime: realtime);

  blocTest<TaskListBloc, TaskListState>(
    'LoadTasks emits loading then loaded',
    setUp: () => when(() => repo.fetchTasks('L1')).thenAnswer((_) async => [task('a'), task('b')]),
    build: build,
    act: (b) => b.add(const LoadTasks()),
    expect: () => [
      const TaskListLoading(),
      TaskListLoaded(tasks: [task('a'), task('b')]),
    ],
  );

  blocTest<TaskListBloc, TaskListState>(
    'LoadTasks emits error when nothing is cached',
    setUp: () => when(() => repo.fetchTasks('L1')).thenThrow(const ApiException.network()),
    build: build,
    act: (b) => b.add(const LoadTasks()),
    expect: () => [const TaskListLoading(), isA<TaskListError>()],
  );

  test('filter and sort shape the visible tasks', () {
    final s = TaskListLoaded(
      tasks: [
        task('a', priority: TaskPriority.low, title: 'Zeta'),
        task('b', priority: TaskPriority.urgent, assignee: alice, title: 'Alpha'),
        task('c', status: TaskStatus.done, priority: TaskPriority.high, title: 'Mid'),
      ],
    );
    expect(s.copyWith(sort: TaskSort.priority).visible.map((t) => t.id), ['b', 'c', 'a']);
    expect(s.copyWith(sort: TaskSort.title).visible.map((t) => t.id), ['b', 'c', 'a']);
    expect(s.copyWith(filter: const TaskFilter(hideDone: true)).visible.map((t) => t.id), ['a', 'b']);
    expect(s.copyWith(filter: const TaskFilter(assigneeId: 'u1')).visible.map((t) => t.id), ['b']);
    expect(s.copyWith(filter: const TaskFilter(query: 'zet')).visible.map((t) => t.id), ['a']);
  });

  blocTest<TaskListBloc, TaskListState>(
    'UpdateTask applies optimistically and rolls back on failure',
    setUp: () => when(() => repo.updateTask('a', any())).thenThrow(const ApiException('nope', statusCode: 403)),
    build: build,
    seed: () => TaskListLoaded(tasks: [task('a')]),
    act: (b) => b.add(UpdateTask(TaskUpdate.status(task('a'), TaskStatus.done))),
    expect: () => [
      TaskListLoaded(tasks: [task('a', status: TaskStatus.done)]),
      TaskListLoaded(tasks: [task('a')], notice: 'nope'),
    ],
  );

  blocTest<TaskListBloc, TaskListState>(
    'MoveTask inserts between neighbours with a fractional position',
    setUp: () => when(() => repo.updateTask('x', any())).thenAnswer((inv) async {
      final patch = inv.positionalArguments[1] as Map<String, Object?>;
      return task('x', status: TaskStatus.inProgress, position: patch['position']! as double);
    }),
    build: build,
    seed: () => TaskListLoaded(tasks: [
      task('x'),
      task('p', status: TaskStatus.inProgress, position: 1000),
      task('q', status: TaskStatus.inProgress, position: 2000),
    ]),
    act: (b) => b.add(const MoveTask('x', TaskStatus.inProgress, beforeTaskId: 'q')),
    verify: (_) {
      final patch = verify(() => repo.updateTask('x', captureAny())).captured.single as Map<String, Object?>;
      expect(patch, {'status': 'in_progress', 'position': 1500.0});
    },
  );

  blocTest<TaskListBloc, TaskListState>(
    'realtime events are merged without duplicates',
    build: build,
    seed: () => TaskListLoaded(tasks: [task('a')]),
    act: (b) async {
      final created = {'workspaceId': 'W', 'listId': 'L1', 'task': task('b').toJson()};
      realtime.inject(RealtimeEvent('task:created', created));
      realtime.inject(RealtimeEvent('task:created', created)); // echo of the same task
      realtime.inject(const RealtimeEvent('task:deleted', {'workspaceId': 'W', 'listId': 'L1', 'taskId': 'a'}));
      realtime.inject(RealtimeEvent('task:created', {'listId': 'OTHER', 'task': {...task('z').toJson(), 'listId': 'OTHER'}}));
      await Future<void>.delayed(Duration.zero);
    },
    expect: () => [
      TaskListLoaded(tasks: [task('a'), task('b')]),
      TaskListLoaded(tasks: [task('b')]),
    ],
  );
}
