// Contract test: the real Flutter data layer against a running backend.
//   cd backend && npm run dev     (in another terminal)
//   LIVE_API=http://localhost:4000 flutter test test/live
@TestOn('vm')
library;

import 'dart:io';

import 'package:click_up/core/api/api_client.dart';
import 'package:click_up/core/storage/token_storage.dart';
import 'package:click_up/features/auth/data/auth_repository.dart';
import 'package:click_up/features/realtime/realtime_repository.dart';
import 'package:click_up/features/tasks/data/task.dart';
import 'package:click_up/features/tasks/data/task_repository.dart';
import 'package:click_up/features/workspace/data/workspace_models.dart';
import 'package:click_up/features/workspace/data/workspace_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory tokens (the secure-storage plugin isn't available in unit tests).
class MemoryTokens extends TokenStorage {
  String? _a, _r;
  @override
  Future<String?> get accessToken async => _a;
  @override
  Future<String?> get refreshToken async => _r;
  @override
  Future<void> save({required String accessToken, required String refreshToken}) async {
    _a = accessToken;
    _r = refreshToken;
  }
  @override
  Future<void> clear() async => _a = _r = null;
  void corruptAccess() => _a = 'expired.or.bad';
}

void main() {
  final base = Platform.environment['LIVE_API'];
  final skip = base == null ? 'Set LIVE_API to run against a live server' : false;

  test('full client flow against live API', () async {
    final tokens = MemoryTokens();
    final api = ApiClient(baseUrl: base!, tokens: tokens);
    final auth = AuthRepository(api, tokens);
    final wsRepo = WorkspaceRepository(api);
    final tasks = TaskRepository(api);

    final tag = DateTime.now().microsecondsSinceEpoch;
    final user = await auth.signup(name: 'Flutter Tester', email: 'flutter$tag@test.dev', password: 'password123');
    expect((await auth.currentUser())!.id, user.id);

    final ws = await wsRepo.createWorkspace('Flutter WS');
    expect(ws.role, WorkspaceRole.owner);
    final tree = await wsRepo.fetchTree(ws.id);
    final listId = tree.spaces.first.allLists.first.id;
    expect(await wsRepo.fetchMembers(ws.id), hasLength(1));

    // Realtime: connect, join, expect our own task:created echo.
    final realtime = RealtimeRepository(api)..connect();
    realtime.joinWorkspace(ws.id);
    await Future<void>.delayed(const Duration(seconds: 1));
    final echo = realtime.events.firstWhere((e) => e.name == 'task:created').timeout(const Duration(seconds: 5));

    final due = DateTime.now().add(const Duration(days: 2));
    final created = await tasks.createTask(
      listId,
      TaskDraft(title: 'Live task', priority: TaskPriority.high, assigneeId: user.id, dueDate: due),
    );
    expect(created.assignee?.name, 'Flutter Tester');
    expect(created.dueDate!.day, due.day);
    expect((await echo).data['task']['id'], created.id);

    final updated = await tasks.updateTask(created.id, TaskUpdate.status(created, TaskStatus.review).patch);
    expect(updated.status, TaskStatus.review);
    final cleared = await tasks.updateTask(created.id, TaskUpdate.priority(updated, null).patch);
    expect(cleared.priority, isNull);

    await tasks.createTask(listId, const TaskDraft(title: 'Sub'), parentTaskId: created.id);
    final (detail, subs) = await tasks.fetchTaskDetail(created.id);
    expect(detail.subtaskCount, 1);
    expect(subs.single.title, 'Sub');

    await tasks.addComment(created.id, 'Hello from Flutter');
    expect((await tasks.fetchComments(created.id)).single.user.id, user.id);
    expect((await tasks.fetchActivity(created.id)).map((a) => a.action), containsAll(['created', 'status_changed', 'commented']));
    expect((await tasks.search(ws.id, 'live')).single.id, created.id);
    expect(await tasks.fetchTasks(listId), hasLength(1)); // top-level only

    // Expired access token -> ApiClient refreshes transparently and retries.
    tokens.corruptAccess();
    expect((await tasks.fetchTasks(listId)).single.id, created.id);

    await tasks.deleteTask(created.id);
    expect(await tasks.fetchTasks(listId), isEmpty);
    realtime.disconnect();
    await auth.logout();
    expect(await tokens.refreshToken, isNull);
  }, skip: skip, timeout: const Timeout(Duration(seconds: 30)));
}
