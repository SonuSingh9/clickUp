import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../features/auth/data/user.dart';
import '../../features/tasks/data/task.dart';
import '../theme/tokens.dart';
import 'illustrations.dart';
import 'motion.dart';

export 'illustrations.dart' show Spot;

/// Width at which the app switches from the mobile (drawer) to the desktop (sidebar) layout.
const kWideLayoutBreakpoint = 900.0;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= kWideLayoutBreakpoint;

class UserAvatar extends StatelessWidget {
  const UserAvatar(this.user, {super.key, this.size = 28, this.online = false, this.ring = false});

  final User user;
  final double size;
  final bool online;

  /// Draws a surface-coloured ring, for overlapping stacks.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final avatar = Tooltip(
      message: user.name,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: AppColors.gradientFor(user.id),
          shape: BoxShape.circle,
          border: ring ? Border.all(color: context.card, width: 2) : null,
        ),
        child: Text(
          user.initials,
          style: TextStyle(color: Colors.white, fontSize: size * 0.38, fontWeight: FontWeight.w700, letterSpacing: 0.2),
        ),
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
            color: const Color(0xFF22C55E),
            shape: BoxShape.circle,
            border: Border.all(color: context.card, width: 1.8),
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
          Positioned(left: i * size * 0.65, child: UserAvatar(shown[i], size: size, ring: true)),
        if (extra > 0)
          Positioned(
            left: shown.length * size * 0.65,
            child: Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerHigh,
                shape: BoxShape.circle,
                border: Border.all(color: context.card, width: 2),
              ),
              child: Text('+$extra', style: TextStyle(fontSize: size * 0.34, fontWeight: FontWeight.w700)),
            ),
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
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: status.color,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: status.color.withValues(alpha: 0.45), blurRadius: size * 0.6)],
        ),
      );
}

/// Ring-style status marker: an empty ring for to-do, a partial ring while in progress, a check when done.
class StatusRing extends StatelessWidget {
  const StatusRing(this.status, {super.key, this.size = 18});
  final TaskStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fraction = switch (status) {
      TaskStatus.todo => 0.0,
      TaskStatus.inProgress => 0.5,
      TaskStatus.review => 0.75,
      TaskStatus.done => 1.0,
    };
    return AnimatedSwitcher(
      duration: AppMotion.medium,
      transitionBuilder: (child, anim) => ScaleTransition(scale: CurvedAnimation(parent: anim, curve: AppMotion.spring), child: child),
      child: status == TaskStatus.done
          ? Container(
              key: const ValueKey('done'),
              width: size,
              height: size,
              decoration: BoxDecoration(color: status.color, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, size: size * 0.75, color: Colors.white),
            )
          : SizedBox.square(
              key: ValueKey(status),
              dimension: size,
              child: CustomPaint(painter: _RingPainter(status.color, fraction)),
            ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.color, this.fraction);
  final Color color;
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    canvas.drawCircle(
      c,
      r - 1.2,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    if (fraction > 0) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r - 4), -1.5708, 6.2832 * fraction, true, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.color != color || old.fraction != fraction;
}

/// Soft tinted pill with a dot: "● In Progress".
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.dense = false});
  final TaskStatus status;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = status.color;
    final fg = context.isDark ? Color.lerp(c, Colors.white, 0.25)! : HSLColor.fromColor(c).withLightness(0.36).toColor();
    return AnimatedContainer(
      duration: AppMotion.medium,
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(color: c.withValues(alpha: context.isDark ? 0.2 : 0.13), borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(status.label, style: TextStyle(color: fg, fontSize: dense ? 11.5 : 12.5, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class PriorityFlag extends StatelessWidget {
  const PriorityFlag(this.priority, {super.key, this.showLabel = false});
  final TaskPriority? priority;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final p = priority;
    final color = p?.color ?? context.colors.outline;
    final icon = Icon(p == null ? Icons.outlined_flag_rounded : Icons.flag_rounded, size: 16, color: color);
    if (!showLabel) return Tooltip(message: p?.label ?? 'No priority', child: icon);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      icon,
      const SizedBox(width: 6),
      Text(p?.label ?? 'None', style: TextStyle(color: p == null ? context.muted : null, fontWeight: FontWeight.w500)),
    ]);
  }
}

/// Compact pill version of priority, for cards.
class PriorityPill extends StatelessWidget {
  const PriorityPill(this.priority, {super.key});
  final TaskPriority priority;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: priority.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(AppRadii.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.flag_rounded, size: 12, color: priority.color),
          const SizedBox(width: 3),
          Text(priority.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: priority.color)),
        ]),
      );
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
  const DueDateLabel(this.task, {super.key, this.pill = false});
  final Task task;
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final due = task.dueDate;
    if (due == null) return const SizedBox.shrink();
    final overdue = task.isOverdue;
    final today = formatDue(due) == 'Today';
    final color = overdue ? context.colors.error : (today ? const Color(0xFFF59E0B) : context.muted);
    final content = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(overdue ? Icons.schedule_rounded : Icons.event_rounded, size: 13, color: color),
      const SizedBox(width: 4),
      Text(formatDue(due), style: TextStyle(fontSize: 12, color: color, fontWeight: overdue || today ? FontWeight.w700 : FontWeight.w500)),
    ]);
    if (!pill || (!overdue && !today)) return content;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: content,
    );
  }
}

/// Friendly empty / error state with an animated illustration.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.spot = Spot.tasks, this.message, this.action, this.compact = false});

  final Spot spot;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 16 : 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FadeSlideIn(child: SpotIllustration(spot, size: compact ? 140 : 200)),
            SizedBox(height: compact ? 8 : 16),
            FadeSlideIn(
              index: 1,
              child: Text(title, style: context.text.titleLarge?.copyWith(fontSize: compact ? 17 : 20), textAlign: TextAlign.center),
            ),
            if (message != null) ...[
              const SizedBox(height: 8),
              FadeSlideIn(
                index: 2,
                child: Text(message!, style: context.text.bodyMedium?.copyWith(color: context.muted, height: 1.45), textAlign: TextAlign.center),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 22), FadeSlideIn(index: 3, child: action!)],
          ]),
        ),
      ),
    );
  }
}

/// Coloured rounded-square icon used in headers, list cards and dialogs.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.gradient = AppColors.brandGradient, this.size = 40, this.iconSize});
  final IconData icon;
  final Gradient gradient;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(size * 0.3),
          boxShadow: [BoxShadow(color: gradient.colors.first.withValues(alpha: 0.35), blurRadius: size * 0.35, offset: Offset(0, size * 0.12))],
        ),
        child: Icon(icon, color: Colors.white, size: iconSize ?? size * 0.5),
      );
}

/// Small grey section label, e.g. "SPACES".
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(text.toUpperCase(), style: context.text.labelSmall)),
        ?trailing,
      ]);
}

/// Simple one-field dialog; resolves to the trimmed text or null when cancelled.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String label = 'Name',
  String initial = '',
  String confirm = 'Create',
  IconData icon = Icons.edit_rounded,
  String? message,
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
        icon: IconTile(icon: icon, size: 48),
        title: Text(title, textAlign: TextAlign.center),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (message != null) ...[
              Text(message, textAlign: TextAlign.center, style: TextStyle(color: ctx.muted)),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(labelText: label),
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => submit(),
            ),
          ]),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: submit, child: Text(confirm)),
        ],
      );
    },
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Delete',
  IconData icon = Icons.delete_outline_rounded,
  bool danger = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: (danger ? ctx.colors.error : ctx.colors.primary).withValues(alpha: 0.12), shape: BoxShape.circle),
        child: Icon(icon, color: danger ? ctx.colors.error : ctx.colors.primary, size: 26),
      ),
      title: Text(title, textAlign: TextAlign.center),
      content: SizedBox(width: 360, child: Text(message, textAlign: TextAlign.center, style: TextStyle(color: ctx.muted, height: 1.4))),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: ctx.colors.error, foregroundColor: Colors.white) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return result ?? false;
}

void showSnack(BuildContext context, String message, {IconData icon = Icons.info_outline_rounded}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(icon, color: Colors.white70, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(message)),
      ]),
    ));
}
