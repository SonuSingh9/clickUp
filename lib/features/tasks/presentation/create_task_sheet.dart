import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/motion.dart';
import '../../workspace/bloc/workspace_bloc.dart';
import '../data/task.dart';

/// Full "new task" form: title, status, priority, assignee, due date, description.
Future<TaskDraft?> showCreateTaskSheet(BuildContext context, {TaskStatus status = TaskStatus.todo}) {
  return showModalBottomSheet<TaskDraft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => _CreateTaskForm(initialStatus: status),
  );
}

class _CreateTaskForm extends StatefulWidget {
  const _CreateTaskForm({required this.initialStatus});
  final TaskStatus initialStatus;

  @override
  State<_CreateTaskForm> createState() => _CreateTaskFormState();
}

class _CreateTaskFormState extends State<_CreateTaskForm> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  late TaskStatus _status = widget.initialStatus;
  TaskPriority? _priority;
  String? _assigneeId;
  DateTime? _due;
  bool _showDescription = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
  }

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

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Widget _label(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Row(children: [
          Icon(icon, size: 16, color: context.muted),
          const SizedBox(width: 8),
          Text(text, style: context.text.labelLarge?.copyWith(color: context.muted)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final members = context.select((WorkspaceBloc b) => b.state.members);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    bool sameDay(DateTime? a, DateTime b) => a != null && a.year == b.year && a.month == b.month && a.day == b.day;
    final quickDates = [
      ('Today', today),
      ('Tomorrow', today.add(const Duration(days: 1))),
      ('Next week', today.add(Duration(days: 8 - today.weekday))),
    ];
    final customDate = _due != null && !quickDates.any((q) => sameDay(_due, q.$2));

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const IconTile(icon: Icons.add_task_rounded, size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('New task', style: context.text.titleLarge),
                Text('Press Enter to create', style: context.text.bodySmall),
              ]),
            ),
            IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
          ]),
          const SizedBox(height: 18),
          TextField(
            controller: _title,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            style: context.text.titleMedium?.copyWith(fontSize: 18),
            decoration: const InputDecoration(hintText: 'What needs to be done?', contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 18)),
            onSubmitted: (_) => _submit(),
          ),
          _label(Icons.radio_button_checked_rounded, 'Status'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in TaskStatus.values)
              _ColorChoice(
                selected: _status == s,
                color: s.color,
                onTap: () => setState(() => _status = s),
                child: Row(mainAxisSize: MainAxisSize.min, children: [StatusRing(s, size: 15), const SizedBox(width: 7), Text(s.label)]),
              ),
          ]),
          _label(Icons.flag_outlined, 'Priority'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in TaskPriority.values)
              _ColorChoice(
                selected: _priority == p,
                color: p.color,
                onTap: () => setState(() => _priority = _priority == p ? null : p),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.flag_rounded, size: 15, color: p.color),
                  const SizedBox(width: 6),
                  Text(p.label),
                ]),
              ),
          ]),
          if (members.isNotEmpty) ...[
            _label(Icons.person_outline_rounded, 'Assignee'),
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final m in members)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _ColorChoice(
                      selected: _assigneeId == m.id,
                      color: AppColors.accentFor(m.id),
                      onTap: () => setState(() => _assigneeId = _assigneeId == m.id ? null : m.id),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        UserAvatar(m.user, size: 22),
                        const SizedBox(width: 8),
                        Text(m.user.name.split(' ').first),
                      ]),
                    ),
                  ),
              ]),
            ),
          ],
          _label(Icons.event_rounded, 'Due date'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (label, date) in quickDates)
              _ColorChoice(
                selected: sameDay(_due, date),
                color: AppColors.brand,
                onTap: () => setState(() => _due = sameDay(_due, date) ? null : date),
                child: Text(label),
              ),
            _ColorChoice(
              selected: customDate,
              color: AppColors.brand,
              onTap: _pickDate,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.calendar_month_rounded, size: 16),
                const SizedBox(width: 6),
                Text(customDate ? formatDue(_due!) : 'Pick date'),
              ]),
            ),
          ]),
          AnimatedSize(
            duration: AppMotion.medium,
            curve: AppMotion.emphasized,
            alignment: Alignment.topCenter,
            child: _showDescription
                ? Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: TextField(
                      controller: _description,
                      autofocus: true,
                      minLines: 3,
                      maxLines: 6,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Add more detail, links or acceptance criteria…'),
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextButton.icon(
                        onPressed: () => setState(() => _showDescription = true),
                        icon: const Icon(Icons.notes_rounded, size: 18),
                        label: const Text('Add description'),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 22),
          GradientButton(
            label: 'Create task',
            icon: Icons.check_rounded,
            onPressed: _title.text.trim().isEmpty ? null : _submit,
          ),
        ]),
      ),
    );
  }
}

/// Pill that tints with [color] when selected, with a springy check.
class _ColorChoice extends StatelessWidget {
  const _ColorChoice({required this.selected, required this.color, required this.onTap, required this.child});

  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        onTap: onTap,
        hoverLift: 1,
        child: AnimatedContainer(
          duration: AppMotion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: context.isDark ? 0.24 : 0.12) : context.card,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(color: selected ? color : context.hairline, width: selected ? 1.6 : 1.2),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: context.colors.onSurface),
            child: child,
          ),
        ),
      ),
    );
  }
}
