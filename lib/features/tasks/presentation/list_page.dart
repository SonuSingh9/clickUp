import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/motion.dart';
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

  Future<void> _newTask(BuildContext context) async {
    final bloc = context.read<TaskListBloc>();
    final draft = await showCreateTaskSheet(context);
    if (draft != null) bloc.add(CreateTask(draft));
  }

  @override
  Widget build(BuildContext context) {
    final tree = context.select((WorkspaceBloc b) => b.state.tree);
    final list = tree?.findList(widget.listId);
    final space = list == null ? null : tree!.findSpace(list.spaceId);
    final folder = space?.folders.where((f) => f.id == list?.folderId).firstOrNull;
    final bloc = context.read<TaskListBloc>();
    final wide = isWide(context);
    final leading = shellLeading(context);
    final breadcrumb = [?space?.name, ?folder?.name].join('  /  ');

    return Scaffold(
      appBar: AppBar(
        leading: leading,
        toolbarHeight: wide ? 76 : kToolbarHeight,
        titleSpacing: leading == null ? 28 : 0,
        title: Row(children: [
          if (wide) ...[
            IconTile(icon: Icons.checklist_rounded, gradient: AppColors.gradientFor(widget.listId), size: 40),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (breadcrumb.isNotEmpty) Text(breadcrumb, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(list?.name ?? 'List', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleLarge?.copyWith(fontSize: wide ? 22 : 18)),
            ]),
          ),
        ]),
        actions: [
          BlocBuilder<WorkspaceBloc, WorkspaceState>(
            buildWhen: (a, b) => a.online != b.online || a.members != b.members,
            builder: (context, ws) {
              final online = [for (final m in ws.members) if (ws.online.contains(m.id)) m.user];
              if (online.isEmpty || !wide) return const SizedBox.shrink();
              return Padding(padding: const EdgeInsets.only(right: 12), child: AvatarStack(users: online, size: 30));
            },
          ),
          IconButton(tooltip: 'Refresh', onPressed: () => bloc.add(const LoadTasks()), icon: const Icon(Icons.refresh_rounded)),
          SizedBox(width: wide ? 20 : 4),
        ],
      ),
      floatingActionButton: BlocBuilder<TaskListBloc, TaskListState>(
        buildWhen: (a, b) => a.runtimeType != b.runtimeType,
        builder: (context, state) => AnimatedScale(
          scale: state is TaskListLoaded ? 1 : 0,
          duration: AppMotion.medium,
          curve: AppMotion.spring,
          child: GradientButton(
            expand: false,
            height: 54,
            icon: Icons.add_rounded,
            label: 'New task',
            onPressed: () => _newTask(context),
          ),
        ),
      ),
      body: BlocConsumer<TaskListBloc, TaskListState>(
        listenWhen: (_, s) => s is TaskListLoaded && s.notice != null,
        listener: (context, s) => showSnack(context, (s as TaskListLoaded).notice!),
        builder: (context, state) => AnimatedSwitcher(
          duration: AppMotion.medium,
          child: switch (state) {
            TaskListLoading() => const _ListSkeleton(key: ValueKey('loading')),
            TaskListError(:final message) => EmptyState(
                key: const ValueKey('error'),
                spot: Spot.offline,
                title: "Couldn't load tasks",
                message: message,
                action: FilledButton.icon(
                  onPressed: () => bloc.add(const LoadTasks()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ),
            TaskListLoaded() => Column(key: const ValueKey('loaded'), children: [
                _Toolbar(mode: _mode, onMode: (m) => setState(() => _mode = m), state: state),
                AnimatedSwitcher(
                  duration: AppMotion.fast,
                  child: state.refreshing ? const LinearProgressIndicator(minHeight: 2) : const SizedBox(height: 2),
                ),
                Expanded(
                  child: state.tasks.isEmpty
                      ? EmptyState(
                          spot: Spot.tasks,
                          title: 'Nothing here yet',
                          message: 'Add the first task to this list. You can drag it across stages on the board later.',
                          action: GradientButton(expand: false, icon: Icons.add_rounded, label: 'Create a task', onPressed: () => _newTask(context)),
                        )
                      : state.visible.isEmpty
                          ? EmptyState(
                              spot: Spot.noResults,
                              title: 'No tasks match your filters',
                              action: OutlinedButton.icon(
                                onPressed: () => bloc.add(const FilterChanged(TaskFilter())),
                                icon: const Icon(Icons.filter_alt_off_rounded),
                                label: const Text('Clear filters'),
                              ),
                            )
                          : AnimatedSwitcher(
                              duration: AppMotion.medium,
                              switchInCurve: AppMotion.emphasized,
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: ScaleTransition(scale: Tween(begin: 0.985, end: 1.0).animate(anim), child: child),
                              ),
                              child: switch (_mode) {
                                ListViewMode.list => TaskListView(key: const ValueKey('list'), state: state),
                                ListViewMode.board => TaskBoardView(key: const ValueKey('board'), state: state),
                              },
                            ),
                ),
              ]),
          },
        ),
      ),
    );
  }
}

/// Pill switcher with a sliding highlight.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onMode, required this.showLabels});
  final ListViewMode mode;
  final ValueChanged<ListViewMode> onMode;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    const items = [(ListViewMode.list, Icons.view_agenda_outlined, 'List'), (ListViewMode.board, Icons.view_kanban_outlined, 'Board')];
    final itemWidth = showLabels ? 92.0 : 46.0;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.isDark ? const Color(0xFF1B1C2D) : const Color(0xFFEDEDF6),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Stack(children: [
        AnimatedPositioned(
          duration: AppMotion.medium,
          curve: AppMotion.emphasized,
          left: mode == ListViewMode.list ? 0 : itemWidth,
          top: 0,
          bottom: 0,
          width: itemWidth,
          child: Container(
            decoration: BoxDecoration(
              color: context.card,
              borderRadius: BorderRadius.circular(AppRadii.sm + 1),
              boxShadow: softShadow(context, strength: 0.4),
            ),
          ),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (m, icon, label) in items)
            Semantics(
              button: true,
              selected: mode == m,
              label: label,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.sm + 1),
                onTap: () => onMode(m),
                child: SizedBox(
                  width: itemWidth,
                  height: 34,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, size: 18, color: mode == m ? context.colors.primary : context.muted),
                    if (showLabels) ...[
                      const SizedBox(width: 6),
                      Text(label,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: mode == m ? context.colors.onSurface : context.muted,
                          )),
                    ],
                  ]),
                ),
              ),
            ),
        ]),
      ]),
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
    final total = state.tasks.length;
    final done = state.tasks.where((t) => t.isDone).length;
    final activeFilters = [filter.query.isNotEmpty, filter.assigneeId != null, filter.priority != null, filter.hideDone].where((b) => b).length;

    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 28 : 12, 4, wide ? 28 : 12, 8),
      child: Row(children: [
        _ModeSwitch(mode: mode, onMode: onMode, showLabels: wide),
        const SizedBox(width: 16),
        if (total > 0)
          Expanded(
            child: Row(children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: done / total),
                    duration: AppMotion.slow,
                    curve: AppMotion.emphasized,
                    builder: (context, v, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Stack(children: [
                        Container(height: 7, color: context.colors.primary.withValues(alpha: 0.12)),
                        FractionallySizedBox(
                          widthFactor: v,
                          child: Container(height: 7, decoration: const BoxDecoration(gradient: AppColors.mintGradient)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text('$done/$total done', style: context.text.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
            ]),
          )
        else
          const Spacer(),
        if (wide) ...[
          const SizedBox(width: 12),
          SizedBox(
            width: 230,
            child: _QueryField(query: filter.query, onChanged: (q) => bloc.add(FilterChanged(filter.copyWith(query: q)))),
          ),
        ],
        const SizedBox(width: 6),
        Badge(
          isLabelVisible: activeFilters > 0,
          label: Text('$activeFilters'),
          offset: const Offset(-2, 2),
          child: IconButton(
            tooltip: 'Filter',
            icon: Icon(Icons.tune_rounded, color: activeFilters > 0 ? context.colors.primary : null),
            onPressed: () => _showFilterSheet(context, bloc),
          ),
        ),
        PopupMenuButton<TaskSort>(
          tooltip: 'Sort',
          icon: const Icon(Icons.swap_vert_rounded),
          position: PopupMenuPosition.under,
          initialValue: state.sort,
          onSelected: (s) => bloc.add(SortChanged(s)),
          itemBuilder: (_) => [
            for (final s in TaskSort.values)
              PopupMenuItem(
                value: s,
                child: Row(children: [
                  Expanded(child: Text(s.label)),
                  if (s == state.sort) Icon(Icons.check_rounded, size: 18, color: context.colors.primary),
                ]),
              ),
          ],
        ),
      ]),
    );
  }
}

/// Name filter that stays in sync when filters are cleared elsewhere.
class _QueryField extends StatefulWidget {
  const _QueryField({required this.query, required this.onChanged});
  final String query;
  final ValueChanged<String> onChanged;

  @override
  State<_QueryField> createState() => _QueryFieldState();
}

class _QueryFieldState extends State<_QueryField> {
  late final _controller = TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(_QueryField old) {
    super.didUpdateWidget(old);
    if (widget.query != _controller.text) _controller.text = widget.query;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search_rounded, size: 19),
        hintText: 'Filter by name',
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        suffixIcon: widget.query.isEmpty
            ? null
            : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded, size: 16), onPressed: () => widget.onChanged('')),
      ),
      onChanged: widget.onChanged,
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView(padding: const EdgeInsets.fromLTRB(28, 12, 28, 24), physics: const NeverScrollableScrollPhysics(), children: [
        const Row(children: [SkeletonBox(width: 184, height: 42, radius: 12), Spacer(), SkeletonBox(width: 120, height: 10)]),
        const SizedBox(height: 28),
        for (var g = 0; g < 2; g++) ...[
          const SkeletonBox(width: 110, height: 24, radius: 12),
          const SizedBox(height: 14),
          for (var i = 0; i < 4; i++) ...[
            Row(children: [
              const SkeletonBox(width: 18, height: 18, radius: 9),
              const SizedBox(width: 14),
              Expanded(child: SkeletonBox(height: 14, width: 200.0 + i * 40)),
              const SizedBox(width: 40),
              const SkeletonBox(width: 26, height: 26, radius: 13),
            ]),
            const SizedBox(height: 18),
          ],
          const SizedBox(height: 16),
        ],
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
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (_) => BlocBuilder<TaskListBloc, TaskListState>(
      bloc: bloc,
      builder: (context, state) {
        if (state is! TaskListLoaded) return const SizedBox.shrink();
        final f = state.filter;
        void set(TaskFilter nf) => bloc.add(FilterChanged(nf));
        Widget label(IconData icon, String text) => Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 10),
              child: Row(children: [
                Icon(icon, size: 17, color: context.muted),
                const SizedBox(width: 8),
                Text(text, style: context.text.titleSmall),
              ]),
            );
        return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(24, 0, 24, 28), children: [
          Row(children: [
            const IconTile(icon: Icons.tune_rounded, size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text('Filters', style: context.text.titleLarge)),
            TextButton(onPressed: f.isActive ? () => set(const TaskFilter()) : null, child: const Text('Clear all')),
          ]),
          if (!isWide(context)) ...[
            const SizedBox(height: 16),
            TextFormField(
              initialValue: f.query,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Task name contains…'),
              onChanged: (q) => set(f.copyWith(query: q)),
            ),
          ],
          label(Icons.person_outline_rounded, 'Assignee'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(label: const Text('Anyone'), selected: f.assigneeId == null, onSelected: (_) => set(f.copyWith(assigneeId: () => null))),
            if (me != null)
              ChoiceChip(label: const Text('Assigned to me'), selected: f.assigneeId == me, onSelected: (_) => set(f.copyWith(assigneeId: () => me))),
            for (final m in members.where((m) => m.id != me))
              ChoiceChip(
                avatar: UserAvatar(m.user, size: 20),
                label: Text(m.user.name),
                selected: f.assigneeId == m.id,
                onSelected: (_) => set(f.copyWith(assigneeId: () => m.id)),
              ),
          ]),
          label(Icons.flag_outlined, 'Priority'),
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
          const SizedBox(height: 14),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(Icons.task_alt_rounded, color: context.muted),
            title: const Text('Hide completed tasks'),
            value: f.hideDone,
            onChanged: (v) => set(f.copyWith(hideDone: v)),
          ),
        ]);
      },
    ),
  );
}
