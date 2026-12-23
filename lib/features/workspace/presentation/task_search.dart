import 'package:flutter/material.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/motion.dart';
import '../../tasks/data/task.dart';
import '../../tasks/data/task_repository.dart';

/// Workspace-wide task search, backed by Postgres full-text search on the server.
class TaskSearchDelegate extends SearchDelegate<SearchHit?> {
  TaskSearchDelegate(this._repo, this._workspaceId) : super(searchFieldLabel: 'Search tasks across the workspace');

  final TaskRepository _repo;
  final String _workspaceId;
  final _cache = <String, Future<List<SearchHit>>>{};

  @override
  ThemeData appBarTheme(BuildContext context) {
    final theme = Theme.of(context);
    return theme.copyWith(
      appBarTheme: theme.appBarTheme.copyWith(backgroundColor: context.card),
      inputDecorationTheme: InputDecorationTheme(
        border: InputBorder.none,
        filled: false,
        hintStyle: TextStyle(color: context.muted, fontWeight: FontWeight.w400),
      ),
      textTheme: theme.textTheme.copyWith(titleLarge: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500)),
    );
  }

  @override
  List<Widget> buildActions(BuildContext context) => [
        AnimatedSwitcher(
          duration: AppMotion.fast,
          child: query.isEmpty
              ? const SizedBox(width: 48)
              : IconButton(key: const ValueKey('clear'), tooltip: 'Clear', icon: const Icon(Icons.close_rounded), onPressed: () => query = ''),
        ),
      ];

  @override
  Widget buildLeading(BuildContext context) =>
      IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final q = query.trim();
    if (q.length < 2) {
      return const EmptyState(spot: Spot.search, title: 'Search every list at once', message: 'Type at least 2 characters. Matches task names and descriptions.');
    }
    return FutureBuilder<List<SearchHit>>(
      future: _cache.putIfAbsent(q, () => _repo.search(_workspaceId, q)),
      builder: (context, snap) {
        if (snap.hasError) return EmptyState(spot: Spot.offline, title: 'Search failed', message: describeError(snap.error!));
        if (!snap.hasData) {
          return Shimmer(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              for (var i = 0; i < 5; i++)
                const Padding(padding: EdgeInsets.only(bottom: 12), child: SkeletonBox(height: 60, radius: 14)),
            ]),
          );
        }
        final hits = snap.data!;
        if (hits.isEmpty) {
          return EmptyState(spot: Spot.noResults, title: 'No tasks match “$q”', message: 'Try a different word, or check the spelling.');
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          itemCount: hits.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                child: Text('${hits.length} result${hits.length == 1 ? '' : 's'}', style: context.text.labelSmall),
              );
            }
            final hit = hits[i - 1];
            return FadeSlideIn(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: context.card,
                  borderRadius: BorderRadius.circular(AppRadii.md + 2),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadii.md + 2),
                    onTap: () => close(context, hit),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.md + 2),
                        border: Border.all(color: context.hairline),
                      ),
                      child: Row(children: [
                        StatusRing(hit.status),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(hit.title, style: context.text.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Row(children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(color: AppColors.accentFor(hit.listId), shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Flexible(child: Text(hit.listName, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ]),
                          ]),
                        ),
                        StatusChip(hit.status, dense: true),
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right_rounded, color: context.muted),
                      ]),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
