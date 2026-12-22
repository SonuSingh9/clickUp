import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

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

/// Inline status editor: tap the dot/chip, pick a new status.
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
      itemBuilder: (_) => [
        for (final s in TaskStatus.values)
          PopupMenuItem(value: s, child: Row(children: [StatusDot(s), const SizedBox(width: 10), Text(s.label)])),
      ],
      child: chip ? StatusChip(status) : Padding(padding: const EdgeInsets.all(6), child: StatusDot(status, size: 12)),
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
      onSelected: (i) => onChanged(i < 0 ? null : TaskPriority.values[i]),
      itemBuilder: (_) => [
        for (final p in TaskPriority.values)
          PopupMenuItem(value: p.index, child: PriorityFlag(p, showLabel: true)),
        const PopupMenuDivider(),
        const PopupMenuItem(value: -1, child: Row(children: [Icon(Icons.clear, size: 16), SizedBox(width: 4), Text('Clear')])),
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
    final theme = Theme.of(context);
    final a = assignee;
    return PopupMenuButton<String>(
      tooltip: 'Assign',
      onSelected: (id) => onChanged(id.isEmpty ? null : members.firstWhere((m) => m.id == id).user),
      itemBuilder: (_) => [
        for (final m in members)
          PopupMenuItem(
            value: m.id,
            child: Row(children: [UserAvatar(m.user, size: 24), const SizedBox(width: 10), Text(m.user.name)]),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: '', child: Text('Unassigned')),
      ],
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (a != null)
            UserAvatar(a, size: 24)
          else
            CircleAvatar(
              radius: 12,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              child: Icon(Icons.person_add_alt_1_outlined, size: 14, color: theme.colorScheme.outline),
            ),
          if (showLabel) ...[const SizedBox(width: 8), Text(a?.name ?? 'Unassigned')],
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
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final style = TextStyle(fontSize: 12, color: color);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (task.subtaskCount > 0) ...[
        Icon(Icons.account_tree_outlined, size: 13, color: color),
        const SizedBox(width: 3),
        Text('${task.subtaskCount}', style: style),
        const SizedBox(width: 10),
      ],
      if (task.commentCount > 0) ...[
        Icon(Icons.chat_bubble_outline, size: 13, color: color),
        const SizedBox(width: 3),
        Text('${task.commentCount}', style: style),
      ],
    ]);
  }
}

/// "+ Add task" that turns into an inline text field; Enter creates, Esc/blur cancels.
class QuickAddTask extends StatefulWidget {
  const QuickAddTask({super.key, required this.onSubmit, this.dense = false});

  final ValueChanged<String> onSubmit;
  final bool dense;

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
    if (!_editing) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () {
            setState(() => _editing = true);
            _focus.requestFocus();
          },
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add task'),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.dense ? 0 : 12, vertical: 4),
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        decoration: const InputDecoration(hintText: 'Task name, then Enter'),
        onSubmitted: _submit,
        textInputAction: TextInputAction.done,
      ),
    );
  }
}
