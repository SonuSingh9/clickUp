import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/common.dart';
import '../bloc/task_list_bloc.dart';
import '../data/task.dart';
import 'task_widgets.dart';

/// List view: tasks grouped by status, each group ordered by the chosen sort.
class TaskListView extends StatefulWidget {
  const TaskListView({super.key, required this.state});
  final TaskListLoaded state;

  @override
  State<TaskListView> createState() => _TaskListViewState();
}

class _TaskListViewState extends State<TaskListView> {
  final _collapsed = <TaskStatus>{};

  @override
  Widget build(BuildContext context) {
    final visible = widget.state.visible;
    final groups = {for (final s in TaskStatus.values) s: visible.where((t) => t.status == s).toList()};
    final wide = isWide(context);
    final bloc = context.read<TaskListBloc>();
    return RefreshIndicator(
      onRefresh: () async => bloc.add(const LoadTasks()),
      child: CustomScrollView(slivers: [
        if (wide) const SliverToBoxAdapter(child: _ColumnHeaders()),
        for (final status in TaskStatus.values) ...[
          SliverToBoxAdapter(
            child: _GroupHeader(
              status: status,
              count: groups[status]!.length,
              collapsed: _collapsed.contains(status),
              onToggle: () => setState(() => _collapsed.contains(status) ? _collapsed.remove(status) : _collapsed.add(status)),
            ),
          ),
          if (!_collapsed.contains(status)) ...[
            SliverList.builder(
              itemCount: groups[status]!.length,
              itemBuilder: (context, i) {
                final task = groups[status]![i];
                return TaskRow(key: ValueKey(task.id), task: task, wide: wide);
              },
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(left: 28, bottom: 8),
                child: QuickAddTask(onSubmit: (title) => bloc.add(CreateTask(TaskDraft(title: title, status: status)))),
              ),
            ),
          ],
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ]),
    );
  }
}

class _ColumnHeaders extends StatelessWidget {
  const _ColumnHeaders();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(56, 12, 56, 0),
      child: Row(children: [
        Expanded(child: Text('NAME', style: style)),
        SizedBox(width: 110, child: Text('ASSIGNEE', style: style)),
        SizedBox(width: 110, child: Text('DUE DATE', style: style)),
        SizedBox(width: 90, child: Text('PRIORITY', style: style)),
      ]),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.status, required this.count, required this.collapsed, required this.onToggle});

  final TaskStatus status;
  final int count;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 16, 6),
        child: Row(children: [
          Icon(collapsed ? Icons.chevron_right : Icons.expand_more, size: 20),
          const SizedBox(width: 4),
          StatusChip(status),
          const SizedBox(width: 10),
          Text('$count', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

class TaskRow extends StatelessWidget {
  const TaskRow({super.key, required this.task, required this.wide});

  final Task task;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<TaskListBloc>();
    final theme = Theme.of(context);
    void update(TaskUpdate u) => bloc.add(UpdateTask(u));

    final title = Text(
      task.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        decoration: task.isDone ? TextDecoration.lineThrough : null,
        color: task.isDone ? theme.colorScheme.onSurfaceVariant : null,
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => openTask(context, task),
        child: Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)))),
          padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
          child: Row(children: [
            StatusPicker(status: task.status, onChanged: (s) => update(TaskUpdate.status(task, s))),
            const SizedBox(width: 6),
            Expanded(
              child: wide
                  ? Row(children: [Flexible(child: title), const SizedBox(width: 10), TaskCounters(task)])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      title,
                      if (task.dueDate != null || task.subtaskCount > 0 || task.commentCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Wrap(spacing: 10, children: [DueDateLabel(task), TaskCounters(task)]),
                        ),
                    ]),
            ),
            if (wide) ...[
              SizedBox(
                width: 110,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AssigneePicker(assignee: task.assignee, onChanged: (u) => update(TaskUpdate.assignee(task, u))),
                ),
              ),
              SizedBox(width: 110, child: DueDateLabel(task)),
              SizedBox(
                width: 90,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PriorityPicker(priority: task.priority, onChanged: (p) => update(TaskUpdate.priority(task, p))),
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_horiz, size: 18),
                onSelected: (_) async {
                  if (await confirmAction(context, title: 'Delete task?', message: '"${task.title}" will be permanently deleted.')) {
                    bloc.add(DeleteTask(task.id));
                  }
                },
                itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Delete'))],
              ),
            ] else ...[
              if (task.priority != null) PriorityFlag(task.priority),
              const SizedBox(width: 6),
              if (task.assignee != null) UserAvatar(task.assignee!, size: 24),
            ],
          ]),
        ),
      ),
    );
  }
}
