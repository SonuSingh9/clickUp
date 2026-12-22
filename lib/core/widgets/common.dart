import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../features/auth/data/user.dart';
import '../../features/tasks/data/task.dart';

/// Width at which the app switches from the mobile (drawer) to the desktop (sidebar) layout.
const kWideLayoutBreakpoint = 900.0;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= kWideLayoutBreakpoint;

Color _colorFor(String id) {
  const palette = [
    Color(0xFF7B68EE), Color(0xFFFD7171), Color(0xFF4194F6), Color(0xFF2EA44F), //
    Color(0xFFF5A623), Color(0xFFE056FD), Color(0xFF00B5AD), Color(0xFF795548),
  ];
  return palette[id.codeUnits.fold<int>(0, (a, b) => a + b) % palette.length];
}

class UserAvatar extends StatelessWidget {
  const UserAvatar(this.user, {super.key, this.size = 28, this.online = false});

  final User user;
  final double size;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final avatar = Tooltip(
      message: user.name,
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: _colorFor(user.id),
        child: Text(user.initials, style: TextStyle(color: Colors.white, fontSize: size * 0.38, fontWeight: FontWeight.w600)),
      ),
    );
    if (!online) return avatar;
    return Stack(clipBehavior: Clip.none, children: [
      avatar,
      Positioned(
        right: -1,
        bottom: -1,
        child: Container(
          width: size * 0.34,
          height: size * 0.34,
          decoration: BoxDecoration(
            color: const Color(0xFF2EA44F),
            shape: BoxShape.circle,
            border: Border.all(color: Theme.of(context).colorScheme.surface, width: 1.5),
          ),
        ),
      ),
    ]);
  }
}

/// Overlapping avatars, e.g. who's online right now.
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.users, this.size = 26, this.max = 4});

  final List<User> users;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    final shown = users.take(max).toList();
    final extra = users.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      height: size,
      width: count == 0 ? 0 : size + (count - 1) * size * 0.65,
      child: Stack(children: [
        for (var i = 0; i < shown.length; i++)
          Positioned(left: i * size * 0.65, child: UserAvatar(shown[i], size: size, online: true)),
        if (extra > 0)
          Positioned(
            left: shown.length * size * 0.65,
            child: CircleAvatar(radius: size / 2, child: Text('+$extra', style: TextStyle(fontSize: size * 0.36))),
          ),
      ]),
    );
  }
}

class StatusDot extends StatelessWidget {
  const StatusDot(this.status, {super.key, this.size = 10});
  final TaskStatus status;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: status.color, shape: BoxShape.circle));
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final TaskStatus status;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: status.color, borderRadius: BorderRadius.circular(4)),
        child: Text(
          status.label.toUpperCase(),
          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3),
        ),
      );
}

class PriorityFlag extends StatelessWidget {
  const PriorityFlag(this.priority, {super.key, this.showLabel = false});
  final TaskPriority? priority;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final p = priority;
    final color = p?.color ?? Theme.of(context).colorScheme.outline;
    final icon = Icon(p == null ? Icons.outlined_flag : Icons.flag, size: 16, color: color);
    if (!showLabel) return Tooltip(message: p?.label ?? 'No priority', child: icon);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      icon,
      const SizedBox(width: 4),
      Text(p?.label ?? 'None', style: TextStyle(color: p == null ? color : null)),
    ]);
  }
}

String formatDue(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  return d.year == now.year ? DateFormat.MMMd().format(d) : DateFormat.yMMMd().format(d);
}

class DueDateLabel extends StatelessWidget {
  const DueDateLabel(this.task, {super.key});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final due = task.dueDate;
    if (due == null) return const SizedBox.shrink();
    final color = task.isOverdue ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.calendar_today_outlined, size: 13, color: color),
      const SizedBox(width: 4),
      Text(formatDue(due), style: TextStyle(fontSize: 12, color: color)),
    ]);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: theme.colorScheme.primary.withValues(alpha: 0.6)),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(message!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      ),
    );
  }
}

/// Simple one-field dialog; resolves to the trimmed text or null when cancelled.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String label = 'Name',
  String initial = '',
  String confirm = 'Create',
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      void submit() {
        final v = controller.text.trim();
        if (v.isNotEmpty) Navigator.pop(ctx, v);
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (_) => submit(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: submit, child: Text(confirm)),
        ],
      );
    },
  );
}

Future<bool> confirmAction(BuildContext context, {required String title, required String message, String confirm = 'Delete'}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
