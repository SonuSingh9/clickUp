import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di.dart';
import '../../../core/widgets/common.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../realtime/realtime_repository.dart';
import '../../workspace/bloc/workspace_bloc.dart';
import '../../workspace/presentation/home_shell.dart';
import '../bloc/task_list_bloc.dart';
import '../data/task.dart';
import '../data/task_repository.dart';
import 'create_task_sheet.dart';
import 'task_board_view.dart';
import 'task_list_view.dart';

enum ListViewMode { list, board }

class ListPage extends StatelessWidget {
  const ListPage({super.key, required this.listId});
  final String listId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => TaskListBloc(listId: listId, repository: getIt<TaskRepository>(), realtime: getIt<RealtimeRepository>())
        ..add(const LoadTasks()),
      child: _ListScaffold(listId: listId),
    );
  }
}

class _ListScaffold extends StatefulWidget {
  const _ListScaffold({required this.listId});
  final String listId;

  @override
  State<_ListScaffold> createState() => _ListScaffoldState();
}

class _ListScaffoldState extends State<_ListScaffold> {
  ListViewMode _mode = ListViewMode.list;

  @override
  Widget build(BuildContext context) {
    final tree = context.select((WorkspaceBloc b) => b.state.tree);
    final list = tree?.findList(widget.listId);
    final space = list == null ? null : tree!.findSpace(list.spaceId);
    final folder = space?.folders.where((f) => f.id == list?.folderId).firstOrNull;
    final bloc = context.read<TaskListBloc>();

    return Scaffold(
      appBar: AppBar(
        leading: shellLeading(context),
        titleSpacing: shellLeading(context) == null ? 20 : 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(list?.name ?? 'List'),
          if (space != null)
            Text(
              [space.name, ?folder?.name].join(' / '),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
        ]),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: () => bloc.add(const LoadTasks()), icon: const Icon(Icons.refresh)),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final draft = await showCreateTaskSheet(context);
          if (draft != null) bloc.add(CreateTask(draft));
        },
        icon: const Icon(Icons.add),
        label: const Text('Task'),
      ),
      body: BlocConsumer<TaskListBloc, TaskListState>(
        listenWhen: (_, s) => s is TaskListLoaded && s.notice != null,
        listener: (context, s) => showSnack(context, (s as TaskListLoaded).notice!),
        builder: (context, state) => switch (state) {
          TaskListLoading() => const Center(child: CircularProgressIndicator()),
          TaskListError(:final message) => EmptyState(
              icon: Icons.cloud_off,
              title: "Couldn't load tasks",
              message: message,
              action: FilledButton(onPressed: () => bloc.add(const LoadTasks()), child: const Text('Retry')),
            ),
          TaskListLoaded() => Column(children: [
              _Toolbar(mode: _mode, onMode: (m) => setState(() => _mode = m), state: state),
              if (state.refreshing) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
              Expanded(
                child: state.tasks.isEmpty
                    ? EmptyState(
                        icon: Icons.task_alt,
                        title: 'No tasks yet',
                        message: 'Create the first task in this list.',
                        action: FilledButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('New task'),
                          onPressed: () async {
                            final draft = await showCreateTaskSheet(context);
                            if (draft != null) bloc.add(CreateTask(draft));
                          },
                        ),
                      )
                    : switch (_mode) {
                        ListViewMode.list => TaskListView(state: state),
                        ListViewMode.board => TaskBoardView(state: state),
                      },
              ),
            ]),
        },
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.mode, required this.onMode, required this.state});

  final ListViewMode mode;
  final ValueChanged<ListViewMode> onMode;
  final TaskListLoaded state;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<TaskListBloc>();
    final wide = isWide(context);
    final filter = state.filter;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Row(children: [
        SegmentedButton<ListViewMode>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: ListViewMode.list, icon: const Icon(Icons.view_list_outlined), label: wide ? const Text('List') : null),
            ButtonSegment(value: ListViewMode.board, icon: const Icon(Icons.view_kanban_outlined), label: wide ? const Text('Board') : null),
          ],
          selected: {mode},
          onSelectionChanged: (s) => onMode(s.first),
        ),
        const Spacer(),
        if (wide)
          SizedBox(
            width: 220,
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 18), hintText: 'Filter by name'),
              onChanged: (q) => bloc.add(FilterChanged(filter.copyWith(query: q))),
            ),
          ),
        const SizedBox(width: 6),
        Badge(
          isLabelVisible: filter.isActive,
          smallSize: 8,
          child: IconButton(
            tooltip: 'Filter',
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showFilterSheet(context, bloc),
          ),
        ),
        PopupMenuButton<TaskSort>(
          tooltip: 'Sort',
          icon: const Icon(Icons.sort),
          initialValue: state.sort,
          onSelected: (s) => bloc.add(SortChanged(s)),
          itemBuilder: (_) => [for (final s in TaskSort.values) PopupMenuItem(value: s, child: Text('Sort: ${s.label}'))],
        ),
      ]),
    );
  }
}

void _showFilterSheet(BuildContext context, TaskListBloc bloc) {
  final me = switch (context.read<AuthBloc>().state) {
    Authenticated(:final user) => user.id,
    _ => null,
  };
  final members = context.read<WorkspaceBloc>().state.members;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => BlocBuilder<TaskListBloc, TaskListState>(
      bloc: bloc,
      builder: (context, state) {
        if (state is! TaskListLoaded) return const SizedBox.shrink();
        final f = state.filter;
        void set(TaskFilter nf) => bloc.add(FilterChanged(nf));
        return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Row(children: [
            Expanded(child: Text('Filters', style: Theme.of(context).textTheme.titleMedium)),
            TextButton(onPressed: f.isActive ? () => set(const TaskFilter()) : null, child: const Text('Clear all')),
          ]),
          if (!isWide(context)) ...[
            const SizedBox(height: 8),
            TextFormField(
              initialValue: f.query,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Task name contains…'),
              onChanged: (q) => set(f.copyWith(query: q)),
            ),
          ],
          const SizedBox(height: 16),
          const Text('Assignee'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(label: const Text('Anyone'), selected: f.assigneeId == null, onSelected: (_) => set(f.copyWith(assigneeId: () => null))),
            if (me != null)
              ChoiceChip(label: const Text('Me'), selected: f.assigneeId == me, onSelected: (_) => set(f.copyWith(assigneeId: () => me))),
            for (final m in members.where((m) => m.id != me))
              ChoiceChip(
                avatar: UserAvatar(m.user, size: 20),
                label: Text(m.user.name),
                selected: f.assigneeId == m.id,
                onSelected: (_) => set(f.copyWith(assigneeId: () => m.id)),
              ),
          ]),
          const SizedBox(height: 16),
          const Text('Priority'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(label: const Text('Any'), selected: f.priority == null, onSelected: (_) => set(f.copyWith(priority: () => null))),
            for (final p in TaskPriority.values)
              ChoiceChip(
                avatar: PriorityFlag(p),
                label: Text(p.label),
                selected: f.priority == p,
                onSelected: (_) => set(f.copyWith(priority: () => p)),
              ),
          ]),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hide completed tasks'),
            value: f.hideDone,
            onChanged: (v) => set(f.copyWith(hideDone: v)),
          ),
        ]);
      },
    ),
  );
}
