import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/di.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/illustrations.dart';
import '../../../core/widgets/motion.dart';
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
      barrierColor: Colors.black.withValues(alpha: 0.28),
      transitionDuration: AppMotion.slow,
      pageBuilder: (ctx, _, _) => Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            color: ctx.card,
            elevation: 0,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.xl + 2)),
            child: SizedBox(width: 640, height: double.infinity, child: panel(ctx)),
          ),
        ),
      ),
      transitionBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: AppMotion.emphasized, reverseCurve: Curves.easeInCubic);
        return SlideTransition(
          position: Tween(begin: const Offset(0.35, 0), end: Offset.zero).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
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
      appBar: AppBar(
        leading: shellLeading(context) ?? IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.go('/')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: TaskDetailPanel(taskId: taskId, onClose: null, showCloseButton: false),
        ),
      ),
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
        builder: (context, state) => AnimatedSwitcher(
          duration: AppMotion.medium,
          child: switch (state.status) {
            TaskDetailStatus.loading => const _DetailSkeleton(key: ValueKey('loading')),
            TaskDetailStatus.failure => EmptyState(
                key: const ValueKey('failure'),
                spot: Spot.offline,
                title: "Couldn't open this task",
                message: state.notice,
                action: FilledButton.icon(
                  onPressed: () => context.read<TaskDetailBloc>().add(const TaskDetailRequested()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ),
            TaskDetailStatus.deleted => const EmptyState(key: ValueKey('deleted'), spot: Spot.deleted, title: 'This task was deleted'),
            TaskDetailStatus.ready => _DetailBody(key: const ValueKey('ready'), state: state, onClose: showCloseButton ? onClose : null),
          },
        ),
      ),
    );
  }
}

enum _Tab { comments, activity }

class _DetailBody extends StatefulWidget {
  const _DetailBody({super.key, required this.state, this.onClose});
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
    final listName = context.select((WorkspaceBloc b) => b.state.tree?.findList(task.listId)?.name);
    void edit(TaskUpdate u) => bloc.add(TaskDetailEdited(u));
    final doneSubtasks = state.subtasks.where((s) => s.isDone).length;
    final wideProps = MediaQuery.sizeOf(context).width >= 560;

    final props = [
      _Property(
        icon: Icons.radio_button_checked_rounded,
        label: 'Status',
        child: StatusPicker(chip: true, status: task.status, onChanged: (s) => edit(TaskUpdate.status(task, s))),
      ),
      _Property(
        icon: Icons.person_outline_rounded,
        label: 'Assignee',
        child: AssigneePicker(showLabel: true, assignee: task.assignee, onChanged: (u) => edit(TaskUpdate.assignee(task, u))),
      ),
      _Property(
        icon: Icons.event_rounded,
        label: 'Due date',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: task.isOverdue ? context.colors.error : context.colors.onSurface,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 34),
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
              child: Text(
                task.dueDate == null ? 'Set date' : DateFormat.MMMEd().format(task.dueDate!),
                style: TextStyle(fontWeight: FontWeight.w500, color: task.dueDate == null ? context.muted : null),
              ),
            ),
          ),
          if (task.dueDate != null)
            IconButton(
              iconSize: 15,
              visualDensity: VisualDensity.compact,
              tooltip: 'Clear date',
              onPressed: () => edit(TaskUpdate.dueDate(task, null)),
              icon: const Icon(Icons.close_rounded),
            ),
        ]),
      ),
      _Property(
        icon: Icons.flag_outlined,
        label: 'Priority',
        child: PriorityPicker(showLabel: true, priority: task.priority, onChanged: (p) => edit(TaskUpdate.priority(task, p))),
      ),
    ];

    return Column(children: [
      // Status-tinted header
      AnimatedContainer(
        duration: AppMotion.slow,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [task.status.color.withValues(alpha: context.isDark ? 0.22 : 0.13), task.status.color.withValues(alpha: 0)],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 10, 4),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: context.card.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: context.hairline),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: AppColors.accentFor(task.listId), shape: BoxShape.circle)),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(listName ?? 'Task', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelLarge?.copyWith(fontSize: 12.5)),
              ),
            ]),
          ),
          if (task.createdAt != null) ...[
            const SizedBox(width: 10),
            Flexible(child: Text('Created ${_ago(task.createdAt!)}', style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          const Spacer(),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (_) async {
              if (await confirmAction(context, title: 'Delete task?', message: '"${task.title}" and its subtasks will be permanently deleted.')) {
                bloc.add(const TaskDetailDeleteRequested());
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'delete',
                child: Row(children: [
                  Icon(Icons.delete_outline_rounded, size: 18, color: context.colors.error),
                  const SizedBox(width: 10),
                  Text('Delete task', style: TextStyle(color: context.colors.error)),
                ]),
              ),
            ],
          ),
          if (widget.onClose != null) IconButton(onPressed: widget.onClose, icon: const Icon(Icons.close_rounded), tooltip: 'Close'),
        ]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          FadeSlideIn(
            child: _CommitField(
              key: ValueKey('title-${task.id}'),
              value: task.title,
              style: context.text.headlineSmall?.copyWith(fontSize: 24, height: 1.25),
              hint: 'Task name',
              onCommit: (v) {
                if (v.isNotEmpty) edit(TaskUpdate.title(task, v));
              },
            ),
          ),
          const SizedBox(height: 14),
          FadeSlideIn(
            index: 1,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: context.isDark ? const Color(0xFF1B1C2D) : const Color(0xFFF7F7FC),
                borderRadius: BorderRadius.circular(AppRadii.lg),
              ),
              child: wideProps
                  ? Column(children: [
                      Row(children: [Expanded(child: props[0]), Expanded(child: props[1])]),
                      Row(children: [Expanded(child: props[2]), Expanded(child: props[3])]),
                    ])
                  : Column(children: props),
            ),
          ),
          const SizedBox(height: 22),
          const FadeSlideIn(index: 2, child: _SectionTitle(icon: Icons.notes_rounded, title: 'Description')),
          const SizedBox(height: 8),
          FadeSlideIn(
            index: 2,
            child: _CommitField(
              key: ValueKey('desc-${task.id}'),
              value: task.description ?? '',
              hint: 'Add a description. Links, context, acceptance criteria…',
              multiline: true,
              onCommit: (v) => edit(TaskUpdate.description(task, v.isEmpty ? null : v)),
            ),
          ),
          const SizedBox(height: 24),
          FadeSlideIn(
            index: 3,
            child: _SectionTitle(
              icon: Icons.account_tree_outlined,
              title: 'Subtasks',
              trailing: state.subtasks.isEmpty
                  ? null
                  : Text('$doneSubtasks of ${state.subtasks.length}', style: context.text.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
            ),
          ),
          if (state.subtasks.isNotEmpty) ...[
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween(end: doneSubtasks / state.subtasks.length),
              duration: AppMotion.slow,
              curve: AppMotion.emphasized,
              builder: (context, v, _) => ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(children: [
                  Container(height: 8, color: context.colors.primary.withValues(alpha: 0.1)),
                  FractionallySizedBox(
                    widthFactor: v,
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(gradient: v >= 1 ? AppColors.mintGradient : AppColors.brandGradient),
                    ),
                  ),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 8),
          for (final s in state.subtasks)
            _SubtaskTile(
              key: ValueKey(s.id),
              task: s,
              onToggle: () => edit(TaskUpdate.status(s, s.isDone ? TaskStatus.todo : TaskStatus.done)),
              onDelete: () => bloc.add(SubtaskDeleted(s.id)),
            ),
          QuickAddTask(dense: true, label: 'Add subtask', onSubmit: (title) => bloc.add(SubtaskAdded(title))),
          const SizedBox(height: 24),
          _TabSwitch(
            tab: _tab,
            commentCount: state.comments.length,
            onTab: (t) => setState(() => _tab = t),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: AppMotion.medium,
            child: _tab == _Tab.comments
                ? Column(key: const ValueKey('comments'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (state.comments.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(children: [
                          const SpotIllustration(Spot.comments, size: 130),
                          const SizedBox(height: 6),
                          Text('No comments yet. Start the conversation.', style: TextStyle(color: context.muted)),
                        ]),
                      ),
                    for (var i = 0; i < state.comments.length; i++)
                      FadeSlideIn(key: ValueKey(state.comments[i].id), index: i, child: _CommentTile(comment: state.comments[i])),
                  ])
                : Column(key: const ValueKey('activity'), children: [
                    for (var i = 0; i < state.activity.length; i++)
                      _ActivityTile(entry: state.activity[i], last: i == state.activity.length - 1),
                  ]),
          ),
        ]),
      ),
      _CommentComposer(onSend: (body) {
        bloc.add(CommentAdded(body));
        if (_tab != _Tab.comments) setState(() => _tab = _Tab.comments);
      }),
    ]);
  }
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  if (d.inDays < 7) return '${d.inDays}d ago';
  return DateFormat.MMMd().format(t);
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title, this.trailing});
  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 18, color: context.colors.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(title, style: context.text.titleSmall?.copyWith(fontSize: 15))),
        ?trailing,
      ]);
}

class _Property extends StatelessWidget {
  const _Property({required this.icon, required this.label, required this.child});
  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(9), border: Border.all(color: context.hairline)),
          child: Icon(icon, size: 16, color: context.muted),
        ),
        const SizedBox(width: 10),
        SizedBox(width: 72, child: Text(label, style: TextStyle(color: context.muted, fontSize: 13))),
        Flexible(child: Align(alignment: Alignment.centerLeft, child: child)),
      ]),
    );
  }
}

class _TabSwitch extends StatelessWidget {
  const _TabSwitch({required this.tab, required this.commentCount, required this.onTab});
  final _Tab tab;
  final int commentCount;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    Widget item(_Tab t, IconData icon, String label) {
      final sel = tab == t;
      return Expanded(
        child: Semantics(
          button: true,
          selected: sel,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.sm + 2),
            onTap: () => onTab(t),
            child: AnimatedContainer(
              duration: AppMotion.medium,
              curve: AppMotion.emphasized,
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: sel ? context.card : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.sm + 2),
                boxShadow: sel ? softShadow(context, strength: 0.35) : null,
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 17, color: sel ? context.colors.primary : context.muted),
                const SizedBox(width: 7),
                Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: sel ? context.colors.onSurface : context.muted)),
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.isDark ? const Color(0xFF1B1C2D) : const Color(0xFFEDEDF6),
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(children: [
        item(_Tab.comments, Icons.chat_bubble_outline_rounded, commentCount == 0 ? 'Comments' : 'Comments · $commentCount'),
        item(_Tab.activity, Icons.history_rounded, 'Activity'),
      ]),
    );
  }
}

class _SubtaskTile extends StatefulWidget {
  const _SubtaskTile({super.key, required this.task, required this.onToggle, required this.onDelete});
  final Task task;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  State<_SubtaskTile> createState() => _SubtaskTileState();
}

class _SubtaskTileState extends State<_SubtaskTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.task;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.fast,
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(
          color: _hover ? context.colors.primary.withValues(alpha: 0.05) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: context.hairline),
        ),
        child: Row(children: [
          Semantics(
            checked: s.isDone,
            label: s.title,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.onToggle,
              child: Padding(padding: const EdgeInsets.all(11), child: StatusRing(s.isDone ? TaskStatus.done : TaskStatus.todo, size: 20)),
            ),
          ),
          Expanded(
            child: AnimatedDefaultTextStyle(
              duration: AppMotion.medium,
              style: context.text.bodyMedium!.copyWith(
                fontWeight: FontWeight.w500,
                color: s.isDone ? context.muted : context.colors.onSurface,
                decoration: s.isDone ? TextDecoration.lineThrough : null,
                decorationColor: context.muted,
              ),
              child: Text(s.title),
            ),
          ),
          AnimatedOpacity(
            duration: AppMotion.fast,
            opacity: _hover || !isWide(context) ? 1 : 0,
            child: IconButton(
              iconSize: 17,
              tooltip: 'Delete subtask',
              icon: Icon(Icons.close_rounded, color: context.muted),
              onPressed: widget.onDelete,
            ),
          ),
        ]),
      ),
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
      if (mounted) setState(() {});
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
    final focused = _focus.hasFocus;
    return TextField(
      controller: _controller,
      focusNode: _focus,
      style: widget.style,
      minLines: widget.multiline ? 3 : 1,
      maxLines: widget.multiline ? 12 : 3,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: widget.multiline ? TextInputAction.newline : TextInputAction.done,
      onSubmitted: widget.multiline ? null : (_) => _focus.unfocus(),
      decoration: widget.multiline
          ? InputDecoration(hintText: widget.hint, contentPadding: const EdgeInsets.all(14))
          : InputDecoration(
              hintText: widget.hint,
              filled: focused,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment});
  final Comment comment;

  @override
  Widget build(BuildContext context) {
    final me = switch (context.watch<AuthBloc>().state) {
      Authenticated(:final user) => user.id,
      _ => null,
    };
    final mine = comment.user.id == me;
    final canManage = context.select((WorkspaceBloc b) => b.state.canManage);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        UserAvatar(comment.user, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
            decoration: BoxDecoration(
              color: mine
                  ? context.colors.primary.withValues(alpha: context.isDark ? 0.18 : 0.08)
                  : (context.isDark ? const Color(0xFF1B1C2D) : const Color(0xFFF5F5FA)),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
                topLeft: Radius.circular(4),
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(mine ? 'You' : comment.user.name, style: context.text.labelLarge, maxLines: 1, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 8),
                Tooltip(
                  message: DateFormat.yMMMd().add_jm().format(comment.createdAt),
                  child: Text(_ago(comment.createdAt), style: context.text.bodySmall),
                ),
                const Spacer(),
                if (mine || canManage)
                  SizedBox(
                    height: 24,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      iconSize: 15,
                      tooltip: 'Delete comment',
                      icon: Icon(Icons.delete_outline_rounded, color: context.muted),
                      onPressed: () => context.read<TaskDetailBloc>().add(CommentDeleted(comment.id)),
                    ),
                  ),
              ]),
              const SizedBox(height: 4),
              SelectableText(comment.body, style: const TextStyle(height: 1.45)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.entry, required this.last});
  final ActivityEntry entry;
  final bool last;

  (String, IconData, Color) get _info {
    final to = entry.meta?['to'];
    return switch (entry.action) {
      'created' => ('created this task', Icons.add_circle_outline_rounded, AppColors.mint),
      'commented' => ('commented', Icons.chat_bubble_outline_rounded, AppColors.sky),
      'status_changed' => (
          'set status to ${TaskStatus.parse(to as String?).label}',
          Icons.radio_button_checked_rounded,
          TaskStatus.parse(to).color,
        ),
      'priority_changed' => (
          to == null ? 'cleared the priority' : 'set priority to ${TaskPriority.parse(to as String)?.label ?? to}',
          Icons.flag_rounded,
          AppColors.amber,
        ),
      'assigneeId_changed' => (to == null ? 'removed the assignee' : 'changed the assignee', Icons.person_rounded, AppColors.violet),
      'dueDate_changed' => (to == null ? 'removed the due date' : 'changed the due date', Icons.event_rounded, AppColors.pink),
      'title_changed' => ('renamed the task', Icons.edit_rounded, AppColors.brand),
      'listId_changed' => ('moved the task to another list', Icons.drive_file_move_outline, AppColors.sky),
      _ => (entry.action.replaceAll('_', ' '), Icons.bolt_rounded, AppColors.brand),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (text, icon, color) = _info;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 30,
          child: Column(children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
              child: Icon(icon, size: 15, color: color),
            ),
            if (!last) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: context.hairline)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: entry.user.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' $text'),
              ])),
              const SizedBox(height: 2),
              Text(_ago(entry.createdAt), style: context.text.bodySmall),
            ]),
          ),
        ),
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
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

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
    final user = switch (context.watch<AuthBloc>().state) {
      Authenticated(:final user) => user,
      _ => null,
    };
    final canSend = _controller.text.trim().isNotEmpty;
    final pill = BorderRadius.circular(AppRadii.pill);
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 12, 12 + MediaQuery.viewInsetsOf(context).bottom),
      decoration: BoxDecoration(color: context.card, border: Border(top: BorderSide(color: context.hairline))),
      child: Row(children: [
        if (user != null) ...[UserAvatar(user, size: 32), const SizedBox(width: 10)],
        Expanded(
          child: TextField(
            controller: _controller,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Write a comment…',
              border: OutlineInputBorder(borderRadius: pill, borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: pill, borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: pill, borderSide: BorderSide(color: context.colors.primary, width: 1.4)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            onSubmitted: (_) => _send(),
          ),
        ),
        const SizedBox(width: 8),
        AnimatedScale(
          scale: canSend ? 1 : 0.85,
          duration: AppMotion.fast,
          curve: AppMotion.spring,
          child: AnimatedOpacity(
            duration: AppMotion.fast,
            opacity: canSend ? 1 : 0.45,
            child: Tooltip(
              message: 'Send',
              child: Semantics(
                button: true,
                label: 'Send comment',
                child: Pressable(
                  onTap: canSend ? _send : null,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      shape: BoxShape.circle,
                      boxShadow: canSend ? [BoxShadow(color: AppColors.brand.withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 5))] : null,
                    ),
                    child: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView(padding: const EdgeInsets.all(24), physics: const NeverScrollableScrollPhysics(), children: const [
          Row(children: [SkeletonBox(width: 120, height: 26, radius: 13), Spacer(), SkeletonBox(width: 26, height: 26, radius: 13)]),
          SizedBox(height: 24),
          SkeletonBox(width: 320, height: 26),
          SizedBox(height: 24),
          SkeletonBox(height: 110, radius: 16),
          SizedBox(height: 28),
          SkeletonBox(width: 120),
          SizedBox(height: 12),
          SkeletonBox(height: 90, radius: 14),
          SizedBox(height: 28),
          SkeletonBox(width: 100),
          SizedBox(height: 12),
          SkeletonBox(height: 46, radius: 12),
          SizedBox(height: 8),
          SkeletonBox(height: 46, radius: 12),
        ]),
      );
}
