import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/motion.dart';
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
    final columnWidth = wide ? 300.0 : MediaQuery.sizeOf(context).width * 0.84;
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(wide ? 28 : 12, 8, wide ? 28 : 12, 16),
      children: [
        for (final status in TaskStatus.values)
          FadeSlideIn(
            index: status.index,
            offset: const Offset(18, 0),
            child: _BoardColumn(status: status, tasks: state.column(status), width: columnWidth, touch: !wide),
          ),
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
    return DragTarget<Task>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => bloc.add(MoveTask(d.data.id, status)),
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: AppMotion.medium,
          curve: AppMotion.emphasized,
          width: width,
          margin: const EdgeInsets.only(right: 14),
          decoration: BoxDecoration(
            color: hovering
                ? status.color.withValues(alpha: context.isDark ? 0.16 : 0.10)
                : (context.isDark ? const Color(0xFF13141F) : const Color(0xFFEFEFF6)),
            borderRadius: BorderRadius.circular(AppRadii.lg + 4),
            border: Border.all(color: hovering ? status.color.withValues(alpha: 0.7) : Colors.transparent, width: 1.6),
          ),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 8, 10),
              child: Row(children: [
                StatusChip(status),
                const SizedBox(width: 8),
                Text('${tasks.length}', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700)),
                const Spacer(),
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(color: status.color, shape: BoxShape.circle),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                children: [
                  for (var i = 0; i < tasks.length; i++)
                    FadeSlideIn(
                      key: ValueKey(tasks[i].id),
                      index: i,
                      child: _DraggableCard(task: tasks[i], width: width - 20, touch: touch),
                    ),
                  if (tasks.isEmpty)
                    AnimatedContainer(
                      duration: AppMotion.medium,
                      height: 90,
                      margin: const EdgeInsets.only(bottom: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.md + 2),
                        border: Border.all(color: hovering ? status.color : context.colors.outline.withValues(alpha: 0.5), width: 1.4),
                      ),
                      child: Text(hovering ? 'Drop here' : 'No tasks', style: TextStyle(color: hovering ? status.color : context.muted, fontWeight: FontWeight.w600)),
                    ),
                  QuickAddTask(dense: true, onSubmit: (title) => bloc.add(CreateTask(TaskDraft(title: title, status: status)))),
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
  const _DraggableCard({required this.task, required this.width, required this.touch});

  final Task task;
  final double width;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<TaskListBloc>();
    final card = TaskCard(task: task);
    final feedback = Transform.rotate(
      angle: 0.035,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md + 2),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 28, offset: const Offset(0, 16))],
          ),
          child: TaskCard(task: task, lifted: true),
        ),
      ),
    );
    final dragging = Opacity(
      opacity: 0.4,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.md + 2),
          border: Border.all(color: context.colors.primary.withValues(alpha: 0.6), width: 1.5),
        ),
        child: card,
      ),
    );

    final draggable = touch
        ? LongPressDraggable<Task>(data: task, feedback: feedback, childWhenDragging: dragging, hapticFeedbackOnStart: true, child: card)
        : Draggable<Task>(data: task, feedback: feedback, childWhenDragging: dragging, child: card);

    return DragTarget<Task>(
      onWillAcceptWithDetails: (d) => d.data.id != task.id,
      onAcceptWithDetails: (d) => bloc.add(MoveTask(d.data.id, task.status, beforeTaskId: task.id)),
      builder: (context, candidates, _) => Column(children: [
        // Drop indicator above the card we'd insert before.
        AnimatedContainer(
          duration: AppMotion.fast,
          height: candidates.isNotEmpty ? 4 : 0,
          margin: EdgeInsets.only(bottom: candidates.isNotEmpty ? 8 : 0),
          decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(2)),
        ),
        Padding(padding: const EdgeInsets.only(bottom: 10), child: draggable),
      ]),
    );
  }
}

class TaskCard extends StatefulWidget {
  const TaskCard({super.key, required this.task, this.lifted = false});
  final Task task;
  final bool lifted;

  @override
  State<TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<TaskCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final hasMeta = task.priority != null || task.dueDate != null || task.subtaskCount > 0 || task.commentCount > 0 || task.assignee != null;
    final up = _hover || widget.lifted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.fast,
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, up ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: context.card,
          borderRadius: BorderRadius.circular(AppRadii.md + 2),
          border: Border.all(color: up ? context.colors.primary.withValues(alpha: 0.35) : context.hairline),
          boxShadow: softShadow(context, strength: up ? 1 : 0.45),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.md + 2),
            onTap: widget.lifted ? null : () => openTask(context, task),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: context.text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                        height: 1.35,
                        color: task.isDone ? context.muted : null,
                        decoration: task.isDone ? TextDecoration.lineThrough : null,
                        decorationColor: context.muted,
                      ),
                    ),
                  ),
                  if (task.isDone) ...[const SizedBox(width: 8), StatusRing(task.status, size: 18)],
                ]),
                if (task.description != null && task.description!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(task.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(height: 1.4)),
                ],
                if (hasMeta) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (task.priority != null) PriorityPill(task.priority!),
                        DueDateLabel(task, pill: true),
                        TaskCounters(task),
                      ]),
                    ),
                    if (task.assignee != null) UserAvatar(task.assignee!, size: 26),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
