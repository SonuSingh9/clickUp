import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/common.dart';
import '../../workspace/bloc/workspace_bloc.dart';
import '../data/task.dart';

/// Full "new task" form: title, status, priority, assignee, due date, description.
Future<TaskDraft?> showCreateTaskSheet(BuildContext context) {
  return showModalBottomSheet<TaskDraft>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (_) => const _CreateTaskForm(),
  );
}

class _CreateTaskForm extends StatefulWidget {
  const _CreateTaskForm();

  @override
  State<_CreateTaskForm> createState() => _CreateTaskFormState();
}

class _CreateTaskFormState extends State<_CreateTaskForm> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  TaskStatus _status = TaskStatus.todo;
  TaskPriority? _priority;
  String? _assigneeId;
  DateTime? _due;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    Navigator.pop(
      context,
      TaskDraft(
        title: title,
        status: _status,
        priority: _priority,
        assigneeId: _assigneeId,
        dueDate: _due,
        description: _description.text.trim().isEmpty ? null : _description.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final members = context.select((WorkspaceBloc b) => b.state.members);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('New task', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Task name'),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          DropdownMenu<TaskStatus>(
            label: const Text('Status'),
            initialSelection: _status,
            onSelected: (v) => setState(() => _status = v ?? TaskStatus.todo),
            dropdownMenuEntries: [
              for (final s in TaskStatus.values) DropdownMenuEntry(value: s, label: s.label, leadingIcon: StatusDot(s)),
            ],
          ),
          DropdownMenu<TaskPriority?>(
            label: const Text('Priority'),
            initialSelection: _priority,
            onSelected: (v) => setState(() => _priority = v),
            dropdownMenuEntries: [
              const DropdownMenuEntry(value: null, label: 'None'),
              for (final p in TaskPriority.values) DropdownMenuEntry(value: p, label: p.label, leadingIcon: PriorityFlag(p)),
            ],
          ),
          DropdownMenu<String?>(
            label: const Text('Assignee'),
            initialSelection: _assigneeId,
            onSelected: (v) => setState(() => _assigneeId = v),
            dropdownMenuEntries: [
              const DropdownMenuEntry(value: null, label: 'Unassigned'),
              for (final m in members) DropdownMenuEntry(value: m.id, label: m.user.name),
            ],
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(_due == null ? 'Due date' : formatDue(_due!)),
            onPressed: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: _due ?? now,
                firstDate: DateTime(now.year - 1),
                lastDate: DateTime(now.year + 5),
              );
              if (picked != null) setState(() => _due = picked);
            },
          ),
        ]),
        const SizedBox(height: 14),
        TextField(
          controller: _description,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Description (optional)'),
        ),
        const SizedBox(height: 18),
        FilledButton(onPressed: _submit, style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)), child: const Text('Create task')),
      ]),
    );
  }
}
