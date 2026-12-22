import '../../../core/api/api_client.dart';
import '../../task_detail/data/comment.dart';
import 'task.dart';

class TaskRepository {
  TaskRepository(this._api);

  final ApiClient _api;

  /// All top-level tasks in a list (follows pagination).
  Future<List<Task>> fetchTasks(String listId) async {
    final tasks = <Task>[];
    var page = 1;
    while (true) {
      final res = await _api.get('/lists/$listId/tasks', query: {'page': '$page', 'pageSize': '200'});
      tasks.addAll([for (final t in res.data as List) Task.fromJson(t as Map<String, dynamic>)]);
      final total = (res.meta?['total'] as num?)?.toInt() ?? tasks.length;
      if (tasks.length >= total || (res.data as List).isEmpty) return tasks;
      page++;
    }
  }

  Future<Task> createTask(String listId, TaskDraft draft, {String? parentTaskId}) async {
    final res = await _api.post('/lists/$listId/tasks', {...draft.toJson(), 'parentTaskId': ?parentTaskId});
    return Task.fromJson(res.data as Map<String, dynamic>);
  }

  Future<Task> updateTask(String taskId, Map<String, Object?> patch) async {
    final res = await _api.patch('/tasks/$taskId', patch);
    return Task.fromJson(res.data as Map<String, dynamic>);
  }

  Future<void> deleteTask(String taskId) => _api.delete('/tasks/$taskId');

  /// The task plus its subtasks.
  Future<(Task, List<Task>)> fetchTaskDetail(String taskId) async {
    final res = await _api.get('/tasks/$taskId');
    final data = res.data as Map<String, dynamic>;
    return (
      Task.fromJson(data),
      [for (final s in data['subtasks'] as List? ?? const []) Task.fromJson(s as Map<String, dynamic>)],
    );
  }

  Future<List<Comment>> fetchComments(String taskId) async {
    final res = await _api.get('/tasks/$taskId/comments', query: {'pageSize': '200'});
    return [for (final c in res.data as List) Comment.fromJson(c as Map<String, dynamic>)];
  }

  Future<Comment> addComment(String taskId, String body) async {
    final res = await _api.post('/tasks/$taskId/comments', {'body': body});
    return Comment.fromJson(res.data as Map<String, dynamic>);
  }

  Future<void> deleteComment(String commentId) => _api.delete('/comments/$commentId');

  Future<List<ActivityEntry>> fetchActivity(String taskId) async {
    final res = await _api.get('/tasks/$taskId/activity');
    return [for (final a in res.data as List) ActivityEntry.fromJson(a as Map<String, dynamic>)];
  }

  Future<List<SearchHit>> search(String workspaceId, String query) async {
    final res = await _api.get('/workspaces/$workspaceId/search', query: {'q': query});
    return [for (final h in res.data as List) SearchHit.fromJson(h as Map<String, dynamic>)];
  }
}
