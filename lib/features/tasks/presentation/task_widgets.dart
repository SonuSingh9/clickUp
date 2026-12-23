import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/user.dart';
import '../../task_detail/presentation/task_detail_panel.dart';
import '../../workspace/bloc/workspace_bloc.dart';
import '../bloc/task_list_bloc.dart';
import '../data/task.dart';

/// Opens the detail panel and keeps this list in sync with edits made there.
void openTask(BuildContext context, Task task) {
  final bloc = context.read<TaskListBloc>();
  showTaskDetail(
    context,
    task.id,
    onChanged: (t) => bloc.add(TaskUpserted(t)),
    onDeleted: (id) => bloc.add(TaskRemoved(id)),
  );
}

PopupMenuItem<TaskStatus> _statusItem(TaskStatus s, TaskStatus current) => PopupMenuItem(
      value: s,
      child: Builder(
        builder: (context) => Row(children: [
          StatusRing(s, size: 16),
          const SizedBox(width: 12),
          Expanded(child: Text(s.label, style: TextStyle(fontWeight: s == current ? FontWeight.w700 : FontWeight.w500))),
          if (s == current) Icon(Icons.check_rounded, size: 18, color: context.colors.primary),
        ]),
      ),
    );

/// Inline status editor: tap the ring/chip, pick a new status.
class StatusPicker extends StatelessWidget {
  const StatusPicker({super.key, required this.status, required this.onChanged, this.chip = false});

  final TaskStatus status;
  final ValueChanged<TaskStatus> onChanged;
  final bool chip;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<TaskStatus>(
      tooltip: 'Change status',
      initialValue: status,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      itemBuilder: (_) => [for (final s in TaskStatus.values) _statusItem(s, status)],
      child: chip
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              StatusChip(status),
              const SizedBox(width: 2),
              Icon(Icons.expand_more_rounded, size: 18, color: context.muted),
            ])
          : Padding(padding: const EdgeInsets.all(6), child: StatusRing(status)),
    );
  }
}

class PriorityPicker extends StatelessWidget {
  const PriorityPicker({super.key, required this.priority, required this.onChanged, this.showLabel = false});

  final TaskPriority? priority;
  final ValueChanged<TaskPriority?> onChanged;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: 'Set priority',
      position: PopupMenuPosition.under,
      onSelected: (i) => onChanged(i < 0 ? null : TaskPriority.values[i]),
      itemBuilder: (_) => [
        for (final p in TaskPriority.values)
          PopupMenuItem(
            value: p.index,
            child: Row(children: [
              Expanded(child: PriorityFlag(p, showLabel: true)),
              if (p == priority) Icon(Icons.check_rounded, size: 18, color: context.colors.primary),
            ]),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: -1,
          child: Row(children: [Icon(Icons.block_rounded, size: 16, color: context.muted), const SizedBox(width: 8), const Text('No priority')]),
        ),
      ],
      child: Padding(padding: const EdgeInsets.all(6), child: PriorityFlag(priority, showLabel: showLabel)),
    );
  }
}

class AssigneePicker extends StatelessWidget {
  const AssigneePicker({super.key, required this.assignee, required this.onChanged, this.showLabel = false});

  final User? assignee;
  final ValueChanged<User?> onChanged;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final members = context.select((WorkspaceBloc b) => b.state.members);
    final a = assignee;
    return PopupMenuButton<String>(
      tooltip: 'Assign',
      position: PopupMenuPosition.under,
      onSelected: (id) => onChanged(id.isEmpty ? null : members.firstWhere((m) => m.id == id).user),
      itemBuilder: (_) => [
        for (final m in members)
          PopupMenuItem(
            value: m.id,
            child: Row(children: [
              UserAvatar(m.user, size: 26),
              const SizedBox(width: 10),
              Expanded(child: Text(m.user.name)),
              if (m.id == a?.id) Icon(Icons.check_rounded, size: 18, color: context.colors.primary),
            ]),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: '',
          child: Row(children: [Icon(Icons.person_off_outlined, size: 18, color: context.muted), const SizedBox(width: 10), const Text('Unassigned')]),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (a != null)
            UserAvatar(a, size: 26)
          else
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.outline, width: 1.4, strokeAlign: BorderSide.strokeAlignInside),
              ),
              child: Icon(Icons.person_add_alt_1_rounded, size: 13, color: context.muted),
            ),
          if (showLabel) ...[
            const SizedBox(width: 10),
            Text(a?.name ?? 'Unassigned', style: TextStyle(color: a == null ? context.muted : null, fontWeight: FontWeight.w500)),
          ],
        ]),
      ),
    );
  }
}

/// Subtask & comment counters shown on rows and cards.
class TaskCounters extends StatelessWidget {
  const TaskCounters(this.task, {super.key});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final color = context.muted;
    final style = TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (task.subtaskCount > 0) ...[
        Icon(Icons.account_tree_outlined, size: 13, color: color),
        const SizedBox(width: 3),
        Text('${task.subtaskCount}', style: style),
        const SizedBox(width: 10),
      ],
      if (task.commentCount > 0) ...[
        Icon(Icons.chat_bubble_outline_rounded, size: 13, color: color),
        const SizedBox(width: 3),
        Text('${task.commentCount}', style: style),
      ],
    ]);
  }
}

/// "+ Add task" that turns into an inline text field; Enter creates, Esc/blur cancels.
class QuickAddTask extends StatefulWidget {
  const QuickAddTask({super.key, required this.onSubmit, this.dense = false, this.label = 'Add task'});

  final ValueChanged<String> onSubmit;
  final bool dense;
  final String label;

  @override
  State<QuickAddTask> createState() => _QuickAddTaskState();
}

class _QuickAddTaskState extends State<QuickAddTask> {
  bool _editing = false;
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _controller.text.trim().isEmpty) setState(() => _editing = false);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String v) {
    final title = v.trim();
    if (title.isEmpty) return setState(() => _editing = false);
    widget.onSubmit(title);
    _controller.clear();
    _focus.requestFocus(); // keep adding
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.fast,
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SizeTransition(sizeFactor: anim, axisAlignment: -1, child: child),
      ),
      child: !_editing
          ? Align(
              key: const ValueKey('btn'),
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: context.muted),
                onPressed: () {
                  setState(() => _editing = true);
                  _focus.requestFocus();
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(widget.label),
              ),
            )
          : Padding(
              key: const ValueKey('field'),
              padding: EdgeInsets.symmetric(horizontal: widget.dense ? 0 : 8, vertical: 6),
              child: CallbackShortcuts(
                bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => _focus.unfocus()},
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Task name, then press Enter',
                    prefixIcon: const Icon(Icons.add_task_rounded, size: 19),
                    suffixIcon: IconButton(
                      tooltip: 'Add',
                      icon: Icon(Icons.keyboard_return_rounded, size: 18, color: context.colors.primary),
                      onPressed: () => _submit(_controller.text),
                    ),
                  ),
                  onSubmitted: _submit,
                  textInputAction: TextInputAction.done,
                ),
              ),
            ),
    );
  }
}
