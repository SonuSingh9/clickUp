import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/di.dart';
import '../../../core/widgets/common.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../realtime/realtime_repository.dart';
import '../../tasks/data/task.dart';
import '../../tasks/data/task_repository.dart';
import '../../tasks/presentation/task_widgets.dart';
import '../../workspace/bloc/workspace_bloc.dart';
import '../../workspace/presentation/home_shell.dart';
import '../bloc/task_detail_bloc.dart';
import '../data/comment.dart';

/// Side panel on desktop/web, bottom sheet on phones.
Future<void> showTaskDetail(
  BuildContext context,
  String taskId, {
  void Function(Task)? onChanged,
  void Function(String)? onDeleted,
}) {
  Widget panel(BuildContext ctx) => TaskDetailPanel(
        taskId: taskId,
        onChanged: onChanged,
        onDeleted: onDeleted,
        onClose: () => Navigator.of(ctx).pop(),
      );

  if (isWide(context)) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close task',
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, _) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          elevation: 12,
          child: SizedBox(width: 600, height: double.infinity, child: panel(ctx)),
        ),
      ),
      transitionBuilder: (_, anim, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => FractionallySizedBox(heightFactor: 0.94, child: panel(ctx)),
  );
}

/// Full-page detail for deep links: /task/:taskId
class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({super.key, required this.taskId});
  final String taskId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: shellLeading(context) ?? BackButton(onPressed: () => context.go('/'))),
      body: TaskDetailPanel(taskId: taskId, onClose: null, showCloseButton: false),
    );
  }
}

class TaskDetailPanel extends StatelessWidget {
  const TaskDetailPanel({
    super.key,
    required this.taskId,
    this.onChanged,
    this.onDeleted,
    this.onClose,
    this.showCloseButton = true,
  });

  final String taskId;
  final void Function(Task)? onChanged;
  final void Function(String)? onDeleted;
  final VoidCallback? onClose;
  final bool showCloseButton;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => TaskDetailBloc(
        taskId: taskId,
        repository: getIt<TaskRepository>(),
        realtime: getIt<RealtimeRepository>(),
        onTaskChanged: onChanged,
        onTaskDeleted: onDeleted,
      )..add(const TaskDetailRequested()),
      child: BlocConsumer<TaskDetailBloc, TaskDetailState>(
        listenWhen: (a, b) => b.notice != null || (b.status == TaskDetailStatus.deleted && a.status != b.status),
        listener: (context, state) {
          if (state.notice != null) showSnack(context, state.notice!);
          if (state.status == TaskDetailStatus.deleted) {
            if (onClose != null) {
              onClose!();
            } else {
              context.go('/');
            }
          }
        },
        builder: (context, state) => switch (state.status) {
          TaskDetailStatus.loading => const Center(child: CircularProgressIndicator()),
          TaskDetailStatus.failure => EmptyState(
              icon: Icons.error_outline,
              title: "Couldn't open this task",
              message: state.notice,
              action: FilledButton(
                onPressed: () => context.read<TaskDetailBloc>().add(const TaskDetailRequested()),
                child: const Text('Retry'),
              ),
            ),
          TaskDetailStatus.deleted => const EmptyState(icon: Icons.delete_outline, title: 'This task was deleted'),
          TaskDetailStatus.ready => _DetailBody(state: state, onClose: showCloseButton ? onClose : null),
        },
      ),
    );
  }
}

enum _Tab { comments, activity }

class _DetailBody extends StatefulWidget {
  const _DetailBody({required this.state, this.onClose});
  final TaskDetailState state;
  final VoidCallback? onClose;

  @override
  State<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends State<_DetailBody> {
  _Tab _tab = _Tab.comments;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final task = state.task!;
    final bloc = context.read<TaskDetailBloc>();
    final theme = Theme.of(context);
    final listName = context.select((WorkspaceBloc b) => b.state.tree?.findList(task.listId)?.name);
    void edit(TaskUpdate u) => bloc.add(TaskDetailEdited(u));
    final doneSubtasks = state.subtasks.where((s) => s.isDone).length;

    return Column(children: [
      // Header
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
        child: Row(children: [
          Icon(Icons.format_list_bulleted, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(listName ?? '', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          PopupMenuButton<String>(
            onSelected: (_) async {
              if (await confirmAction(context, title: 'Delete task?', message: '"${task.title}" and its subtasks will be permanently deleted.')) {
                bloc.add(const TaskDetailDeleteRequested());
              }
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'delete', child: Text('Delete task'))],
          ),
          if (widget.onClose != null) IconButton(onPressed: widget.onClose, icon: const Icon(Icons.close), tooltip: 'Close'),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
          _CommitField(
            key: ValueKey('title-${task.id}'),
            value: task.title,
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            hint: 'Task name',
            onCommit: (v) {
              if (v.isNotEmpty) edit(TaskUpdate.title(task, v));
            },
          ),
          const SizedBox(height: 12),
          _PropertyRow(
            icon: Icons.radio_button_checked,
            label: 'Status',
            child: Align(
              alignment: Alignment.centerLeft,
              child: StatusPicker(chip: true, status: task.status, onChanged: (s) => edit(TaskUpdate.status(task, s))),
            ),
          ),
          _PropertyRow(
            icon: Icons.person_outline,
            label: 'Assignee',
            child: Align(
              alignment: Alignment.centerLeft,
              child: AssigneePicker(showLabel: true, assignee: task.assignee, onChanged: (u) => edit(TaskUpdate.assignee(task, u))),
            ),
          ),
          _PropertyRow(
            icon: Icons.calendar_today_outlined,
            label: 'Due date',
            child: Row(children: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: task.isOverdue ? theme.colorScheme.error : null,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: task.dueDate ?? now,
                    firstDate: DateTime(now.year - 2),
                    lastDate: DateTime(now.year + 5),
                  );
                  if (picked != null) edit(TaskUpdate.dueDate(task, picked));
                },
                child: Text(task.dueDate == null ? 'Set date' : DateFormat.yMMMEd().format(task.dueDate!)),
              ),
              if (task.dueDate != null)
                IconButton(
                  iconSize: 16,
                  tooltip: 'Clear',
                  onPressed: () => edit(TaskUpdate.dueDate(task, null)),
                  icon: const Icon(Icons.close),
                ),
            ]),
          ),
          _PropertyRow(
            icon: Icons.flag_outlined,
            label: 'Priority',
            child: Align(
              alignment: Alignment.centerLeft,
              child: PriorityPicker(showLabel: true, priority: task.priority, onChanged: (p) => edit(TaskUpdate.priority(task, p))),
            ),
          ),
          const SizedBox(height: 16),
          Text('Description', style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          _CommitField(
            key: ValueKey('desc-${task.id}'),
            value: task.description ?? '',
            hint: 'Add a description…',
            multiline: true,
            onCommit: (v) => edit(TaskUpdate.description(task, v.isEmpty ? null : v)),
          ),
          const SizedBox(height: 20),
          Row(children: [
            Text('Subtasks', style: theme.textTheme.titleSmall),
            const SizedBox(width: 8),
            if (state.subtasks.isNotEmpty)
              Text('$doneSubtasks/${state.subtasks.length}', style: theme.textTheme.bodySmall),
          ]),
          if (state.subtasks.isNotEmpty) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: doneSubtasks / state.subtasks.length, borderRadius: BorderRadius.circular(4)),
          ],
          const SizedBox(height: 4),
          for (final s in state.subtasks)
            ListTile(
              key: ValueKey(s.id),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Checkbox(
                value: s.isDone,
                onChanged: (v) => edit(TaskUpdate.status(s, v == true ? TaskStatus.done : TaskStatus.todo)),
              ),
              title: Text(s.title, style: TextStyle(decoration: s.isDone ? TextDecoration.lineThrough : null)),
              trailing: IconButton(
                iconSize: 18,
                tooltip: 'Delete subtask',
                icon: const Icon(Icons.close),
                onPressed: () => bloc.add(SubtaskDeleted(s.id)),
              ),
            ),
          QuickAddTask(dense: true, onSubmit: (title) => bloc.add(SubtaskAdded(title))),
          const SizedBox(height: 20),
          SegmentedButton<_Tab>(
            segments: [
              ButtonSegment(value: _Tab.comments, label: Text('Comments (${state.comments.length})')),
              const ButtonSegment(value: _Tab.activity, label: Text('Activity')),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
          const SizedBox(height: 12),
          if (_tab == _Tab.comments) ...[
            if (state.comments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text('No comments yet.', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ),
            for (final c in state.comments) _CommentTile(comment: c),
          ] else
            for (final a in state.activity) _ActivityTile(entry: a),
        ]),
      ),
      const Divider(),
      _CommentComposer(onSend: (body) => bloc.add(CommentAdded(body))),
    ]);
  }
}

class _PropertyRow extends StatelessWidget {
  const _PropertyRow({required this.icon, required this.label, required this.child});
  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        SizedBox(width: 90, child: Text(label, style: TextStyle(color: color))),
        Expanded(child: child),
      ]),
    );
  }
}

/// Borderless text field that saves when it loses focus (or on Enter for single-line).
class _CommitField extends StatefulWidget {
  const _CommitField({super.key, required this.value, required this.onCommit, this.style, this.hint, this.multiline = false});

  final String value;
  final ValueChanged<String> onCommit;
  final TextStyle? style;
  final String? hint;
  final bool multiline;

  @override
  State<_CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends State<_CommitField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_CommitField old) {
    super.didUpdateWidget(old);
    // Accept remote changes, but never clobber what the user is typing.
    if (!_focus.hasFocus && widget.value != _controller.text) _controller.text = widget.value;
  }

  void _commit() {
    final v = _controller.text.trim();
    if (v != widget.value.trim()) widget.onCommit(v);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focus,
      style: widget.style,
      minLines: widget.multiline ? 3 : 1,
      maxLines: widget.multiline ? 12 : 3,
      textInputAction: widget.multiline ? TextInputAction.newline : TextInputAction.done,
      onSubmitted: widget.multiline ? null : (_) => _focus.unfocus(),
      decoration: InputDecoration(
        hintText: widget.hint,
        border: widget.multiline ? const OutlineInputBorder() : InputBorder.none,
        isDense: true,
        contentPadding: widget.multiline ? const EdgeInsets.all(12) : const EdgeInsets.symmetric(vertical: 8),
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment});
  final Comment comment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = switch (context.watch<AuthBloc>().state) {
      Authenticated(:final user) => user.id,
      _ => null,
    };
    final canManage = context.select((WorkspaceBloc b) => b.state.canManage);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        UserAvatar(comment.user, size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(comment.user.name, style: theme.textTheme.labelLarge),
              const SizedBox(width: 8),
              Text(DateFormat.MMMd().add_jm().format(comment.createdAt), style: theme.textTheme.bodySmall),
              const Spacer(),
              if (comment.user.id == me || canManage)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  tooltip: 'Delete comment',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => context.read<TaskDetailBloc>().add(CommentDeleted(comment.id)),
                ),
            ]),
            const SizedBox(height: 2),
            SelectableText(comment.body),
          ]),
        ),
      ]),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.entry});
  final ActivityEntry entry;

  String get _text {
    final to = entry.meta?['to'];
    return switch (entry.action) {
      'created' => 'created this task',
      'commented' => 'commented',
      'status_changed' => 'set status to ${TaskStatus.parse(to as String?).label}',
      'priority_changed' => to == null ? 'cleared the priority' : 'set priority to ${TaskPriority.parse(to as String)?.label ?? to}',
      'assigneeId_changed' => to == null ? 'removed the assignee' : 'changed the assignee',
      'dueDate_changed' => to == null ? 'removed the due date' : 'changed the due date',
      'title_changed' => 'renamed the task',
      'listId_changed' => 'moved the task to another list',
      _ => entry.action.replaceAll('_', ' '),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        UserAvatar(entry.user, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: entry.user.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            TextSpan(text: ' $_text'),
          ])),
        ),
        Text(DateFormat.MMMd().add_jm().format(entry.createdAt), style: theme.textTheme.bodySmall),
      ]),
    );
  }
}

class _CommentComposer extends StatefulWidget {
  const _CommentComposer({required this.onSend});
  final ValueChanged<String> onSend;

  @override
  State<_CommentComposer> createState() => _CommentComposerState();
}

class _CommentComposerState extends State<_CommentComposer> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final body = _controller.text.trim();
    if (body.isEmpty) return;
    widget.onSend(body);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 8, 8 + MediaQuery.viewInsetsOf(context).bottom),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _controller,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(hintText: 'Write a comment…'),
            onSubmitted: (_) => _send(),
          ),
        ),
        const SizedBox(width: 6),
        IconButton.filled(onPressed: _send, icon: const Icon(Icons.send), tooltip: 'Send'),
      ]),
    );
  }
}
