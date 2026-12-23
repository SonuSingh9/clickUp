import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/motion.dart';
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
    final hPad = wide ? 28.0 : 12.0;
    var row = 0;

    return RefreshIndicator(
      onRefresh: () async => bloc.add(const LoadTasks()),
      child: CustomScrollView(
        slivers: [
          for (final status in TaskStatus.values)
            // Hide empty "Review" etc. groups only when filtering; otherwise keep every stage visible.
            if (groups[status]!.isNotEmpty || !widget.state.filter.isActive)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 6),
                sliver: SliverToBoxAdapter(
                  child: FadeSlideIn(
                    index: status.index,
                    child: _Group(
                      status: status,
                      tasks: groups[status]!,
                      wide: wide,
                      collapsed: _collapsed.contains(status),
                      rowIndexStart: (row += groups[status]!.length) - groups[status]!.length,
                      onToggle: () => setState(() => _collapsed.contains(status) ? _collapsed.remove(status) : _collapsed.add(status)),
                      onQuickAdd: (title) => bloc.add(CreateTask(TaskDraft(title: title, status: status))),
                    ),
                  ),
                ),
              ),
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    required this.status,
    required this.tasks,
    required this.wide,
    required this.collapsed,
    required this.onToggle,
    required this.onQuickAdd,
    required this.rowIndexStart,
  });

  final TaskStatus status;
  final List<Task> tasks;
  final bool wide;
  final bool collapsed;
  final VoidCallback onToggle;
  final ValueChanged<String> onQuickAdd;
  final int rowIndexStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.card,
        borderRadius: BorderRadius.circular(AppRadii.lg + 2),
        border: Border.all(color: context.hairline),
        boxShadow: softShadow(context, strength: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          InkWell(
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    status.color.withValues(alpha: context.isDark ? 0.16 : 0.09),
                    Colors.transparent,
                  ],
                ),
              ),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: collapsed ? -0.25 : 0,
                    duration: AppMotion.medium,
                    curve: AppMotion.emphasized,
                    child: Icon(Icons.expand_more_rounded, size: 20, color: context.muted),
                  ),
                  const SizedBox(width: 6),
                  StatusChip(status),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: context.colors.onSurface.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      '${tasks.length}',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: context.muted),
                    ),
                  ),
                  const Spacer(),
                  if (wide && !collapsed && tasks.isNotEmpty) ...[
                    SizedBox(width: 120, child: Text('ASSIGNEE', style: context.text.labelSmall)),
                    SizedBox(width: 110, child: Text('DUE', style: context.text.labelSmall)),
                    SizedBox(width: 100, child: Text('PRIORITY', style: context.text.labelSmall)),
                    const SizedBox(width: 40),
                  ],
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: AppMotion.medium,
            curve: AppMotion.emphasized,
            alignment: Alignment.topCenter,
            child: collapsed
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < tasks.length; i++)
                        FadeSlideIn(
                          key: ValueKey(tasks[i].id),
                          index: rowIndexStart + i,
                          offset: const Offset(0, 8),
                          child: TaskRow(task: tasks[i], wide: wide),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                        child: QuickAddTask(onSubmit: onQuickAdd, label: 'Add to ${status.label}'),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class TaskRow extends StatefulWidget {
  const TaskRow({super.key, required this.task, required this.wide});

  final Task task;
  final bool wide;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final wide = widget.wide;
    final bloc = context.read<TaskListBloc>();
    void update(TaskUpdate u) => bloc.add(UpdateTask(u));

    final title = AnimatedDefaultTextStyle(
      duration: AppMotion.medium,
      style: context.text.bodyMedium!.copyWith(
        fontWeight: FontWeight.w500,
        fontSize: 14.5,
        decoration: task.isDone ? TextDecoration.lineThrough : null,
        decorationColor: context.muted,
        color: task.isDone ? context.muted : context.colors.onSurface,
      ),
      child: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => openTask(context, task),
          child: AnimatedContainer(
            duration: AppMotion.fast,
            decoration: BoxDecoration(
              color: _hover ? context.colors.primary.withValues(alpha: context.isDark ? 0.08 : 0.04) : Colors.transparent,
              border: Border(top: BorderSide(color: context.hairline.withValues(alpha: 0.7))),
            ),
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            child: Row(
              children: [
                StatusPicker(status: task.status, onChanged: (s) => update(TaskUpdate.status(task, s))),
                const SizedBox(width: 6),
                Expanded(
                  child: wide
                      ? Row(
                          children: [
                            Flexible(child: title),
                            const SizedBox(width: 10),
                            TaskCounters(task),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            if (task.dueDate != null || task.subtaskCount > 0 || task.commentCount > 0 || task.priority != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Wrap(
                                  spacing: 10,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (task.priority != null) PriorityPill(task.priority!),
                                    DueDateLabel(task, pill: true),
                                    TaskCounters(task),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
                if (wide) ...[
                  SizedBox(
                    width: 120,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AssigneePicker(assignee: task.assignee, onChanged: (u) => update(TaskUpdate.assignee(task, u))),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: Align(alignment: Alignment.centerLeft, child: DueDateLabel(task, pill: true)),
                  ),
                  SizedBox(
                    width: 100,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: PriorityPicker(priority: task.priority, onChanged: (p) => update(TaskUpdate.priority(task, p))),
                    ),
                  ),
                  AnimatedOpacity(
                    duration: AppMotion.fast,
                    opacity: _hover ? 1 : 0.0,
                    child: PopupMenuButton<String>(
                      icon: Icon(Icons.more_horiz_rounded, size: 18, color: context.muted),
                      tooltip: 'More',
                      onSelected: (v) async {
                        if (v == 'open') return openTask(context, task);
                        if (await confirmAction(context, title: 'Delete task?', message: '"${task.title}" will be permanently deleted.')) {
                          bloc.add(DeleteTask(task.id));
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'open', child: Text('Open')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete', style: TextStyle(color: context.colors.error)),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(width: 6),
                  if (task.assignee != null) UserAvatar(task.assignee!, size: 26),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
