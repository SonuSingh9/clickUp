import 'package:flutter/material.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/widgets/common.dart';
import '../../tasks/data/task.dart';
import '../../tasks/data/task_repository.dart';

/// Workspace-wide task search, backed by Postgres full-text search on the server.
class TaskSearchDelegate extends SearchDelegate<SearchHit?> {
  TaskSearchDelegate(this._repo, this._workspaceId) : super(searchFieldLabel: 'Search tasks');

  final TaskRepository _repo;
  final String _workspaceId;
  final _cache = <String, Future<List<SearchHit>>>{};

  @override
  List<Widget> buildActions(BuildContext context) =>
      [if (query.isNotEmpty) IconButton(icon: const Icon(Icons.clear), onPressed: () => query = '')];

  @override
  Widget buildLeading(BuildContext context) => BackButton(onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final q = query.trim();
    if (q.length < 2) {
      return const EmptyState(icon: Icons.search, title: 'Search across every list', message: 'Type at least 2 characters');
    }
    return FutureBuilder<List<SearchHit>>(
      future: _cache.putIfAbsent(q, () => _repo.search(_workspaceId, q)),
      builder: (context, snap) {
        if (snap.hasError) return EmptyState(icon: Icons.cloud_off, title: describeError(snap.error!));
        if (!snap.hasData) return const LinearProgressIndicator();
        final hits = snap.data!;
        if (hits.isEmpty) return EmptyState(icon: Icons.search_off, title: 'No tasks match "$q"');
        return ListView.separated(
          itemCount: hits.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, i) => ListTile(
            leading: StatusDot(hits[i].status),
            title: Text(hits[i].title),
            subtitle: Text(hits[i].listName),
            onTap: () => close(context, hits[i]),
          ),
        );
      },
    );
  }
}
