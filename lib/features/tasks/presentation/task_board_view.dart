import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/common.dart';
import '../bloc/task_list_bloc.dart';
import '../data/task.dart';
import 'task_widgets.dart';

/// Kanban board: one column per status. Drag a card onto a column (append) or onto another
/// card (insert before it). Long-press to drag on touch screens so scrolling still works.
class TaskBoardView extends StatelessWidget {
  const TaskBoardView({super.key, required this.state});
  final TaskListLoaded state;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final columnWidth = wide ? 290.0 : MediaQuery.sizeOf(context).width * 0.82;
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(12),
      children: [
        for (final status in TaskStatus.values)
          _BoardColumn(status: status, tasks: state.column(status), width: columnWidth, touch: !wide),
      ],
    );
  }
}

class _BoardColumn extends StatelessWidget {
  const _BoardColumn({required this.status, required this.tasks, required this.width, required this.touch});

  final TaskStatus status;
  final List<Task> tasks;
  final double width;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<TaskListBloc>();
    final theme = Theme.of(context);
    return DragTarget<Task>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => bloc.add(MoveTask(d.data.id, status)),
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: width,
          margin: const EdgeInsets.only(right: 12),
          decoration: BoxDecoration(
            color: hovering ? status.color.withValues(alpha: 0.10) : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border(top: BorderSide(color: status.color, width: 3)),
          ),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Row(children: [
                StatusChip(status),
                const SizedBox(width: 8),
                Text('${tasks.length}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final t in tasks) _DraggableCard(key: ValueKey(t.id), task: t, width: width - 16, touch: touch),
                  QuickAddTask(dense: true, onSubmit: (title) => bloc.add(CreateTask(TaskDraft(title: title, status: status)))),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _DraggableCard extends StatelessWidget {
  const _DraggableCard({super.key, required this.task, required this.width, required this.touch});

  final Task task;
  final double width;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<TaskListBloc>();
    final card = TaskCard(task: task);
    final feedback = Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(width: width, child: Opacity(opacity: 0.95, child: TaskCard(task: task))),
    );
    final dragging = Opacity(opacity: 0.35, child: card);

    final draggable = touch
        ? LongPressDraggable<Task>(data: task, feedback: feedback, childWhenDragging: dragging, child: card)
        : Draggable<Task>(data: task, feedback: feedback, childWhenDragging: dragging, child: card);

    return DragTarget<Task>(
      onWillAcceptWithDetails: (d) => d.data.id != task.id,
      onAcceptWithDetails: (d) => bloc.add(MoveTask(d.data.id, task.status, beforeTaskId: task.id)),
      builder: (context, candidates, _) => Column(children: [
        // Drop indicator above the card we'd insert before.
        AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          height: candidates.isNotEmpty ? 4 : 0,
          margin: EdgeInsets.only(bottom: candidates.isNotEmpty ? 6 : 0),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(2)),
        ),
        Padding(padding: const EdgeInsets.only(bottom: 8), child: draggable),
      ]),
    );
  }
}

class TaskCard extends StatelessWidget {
  const TaskCard({super.key, required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMeta = task.priority != null || task.dueDate != null || task.subtaskCount > 0 || task.commentCount > 0 || task.assignee != null;
    return Card(
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openTask(context, task),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              task.title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                decoration: task.isDone ? TextDecoration.lineThrough : null,
              ),
            ),
            if (hasMeta) ...[
              const SizedBox(height: 10),
              Row(children: [
                if (task.priority != null) ...[PriorityFlag(task.priority), const SizedBox(width: 8)],
                DueDateLabel(task),
                const SizedBox(width: 8),
                TaskCounters(task),
                const Spacer(),
                if (task.assignee != null) UserAvatar(task.assignee!, size: 22),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
