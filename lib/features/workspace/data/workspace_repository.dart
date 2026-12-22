import '../../../core/api/api_client.dart';
import 'workspace_models.dart';

class WorkspaceRepository {
  WorkspaceRepository(this._api);

  final ApiClient _api;

  Future<List<WorkspaceSummary>> fetchWorkspaces() async {
    final res = await _api.get('/workspaces');
    return [for (final w in res.data as List) WorkspaceSummary.fromJson(w as Map<String, dynamic>)];
  }

  Future<WorkspaceSummary> createWorkspace(String name) async {
    final res = await _api.post('/workspaces', {'name': name});
    return WorkspaceSummary.fromJson(res.data as Map<String, dynamic>);
  }

  Future<WorkspaceTree> fetchTree(String workspaceId) async {
    final res = await _api.get('/workspaces/$workspaceId');
    return WorkspaceTree.fromJson(res.data as Map<String, dynamic>);
  }

  Future<List<Member>> fetchMembers(String workspaceId) async {
    final res = await _api.get('/workspaces/$workspaceId/members');
    return [for (final m in res.data as List) Member.fromJson(m as Map<String, dynamic>)];
  }

  Future<void> inviteMember(String workspaceId, String email, WorkspaceRole role) =>
      _api.post('/workspaces/$workspaceId/members', {'email': email, 'role': role.name});

  Future<void> changeRole(String workspaceId, String userId, WorkspaceRole role) =>
      _api.patch('/workspaces/$workspaceId/members/$userId', {'role': role.name});

  Future<void> removeMember(String workspaceId, String userId) => _api.delete('/workspaces/$workspaceId/members/$userId');

  Future<void> createSpace(String workspaceId, String name) => _api.post('/workspaces/$workspaceId/spaces', {'name': name});

  Future<void> createFolder(String spaceId, String name) => _api.post('/spaces/$spaceId/folders', {'name': name});

  Future<TaskListRef> createList(String spaceId, String name, {String? folderId}) async {
    final res = await _api.post('/spaces/$spaceId/lists', {'name': name, 'folderId': ?folderId});
    return TaskListRef.fromJson(res.data as Map<String, dynamic>);
  }

  Future<void> rename(NodeKind kind, String id, String name) => _api.patch('/${_path(kind)}/$id', {'name': name});

  Future<void> delete(NodeKind kind, String id) => _api.delete('/${_path(kind)}/$id');

  static String _path(NodeKind kind) => switch (kind) {
        NodeKind.space => 'spaces',
        NodeKind.folder => 'folders',
        NodeKind.list => 'lists',
      };
}
