import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/illustrations.dart';
import '../../../core/widgets/motion.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/workspace_bloc.dart';
import '../data/workspace_models.dart';
import 'home_shell.dart';
import 'members_sheet.dart';
import 'sidebar.dart';

class WorkspaceHomePage extends StatelessWidget {
  const WorkspaceHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final name = switch (context.watch<AuthBloc>().state) {
      Authenticated(:final user) => user.name.split(' ').first,
      _ => '',
    };
    final leading = shellLeading(context);
    return Scaffold(
      appBar: leading == null
          ? null
          : AppBar(
              leading: leading,
              title: const AppWordmark(size: 26),
              actions: [
                IconButton(tooltip: 'Search', icon: const Icon(Icons.search_rounded), onPressed: () => openTaskSearch(context)),
                const SizedBox(width: 4),
              ],
            ),
      body: BlocBuilder<WorkspaceBloc, WorkspaceState>(builder: (context, state) {
        final bloc = context.read<WorkspaceBloc>();
        if (state.tree == null && (state.status == WorkspaceStatus.loading || state.status == WorkspaceStatus.initial)) {
          return const _HomeSkeleton();
        }
        if (state.status == WorkspaceStatus.failure && state.tree == null) {
          return EmptyState(
            spot: Spot.offline,
            title: "Couldn't reach the server",
            message: 'The server may be waking up after a break. This can take up to a minute.',
            action: FilledButton.icon(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => bloc.add(const WorkspacesRequested()),
              label: const Text('Try again'),
            ),
          );
        }
        if (state.workspaces.isEmpty) {
          return EmptyState(
            spot: Spot.workspace,
            title: 'Create your first workspace',
            message: 'A workspace holds your spaces, lists and tasks. Invite your team once it exists.',
            action: GradientButton(
              expand: false,
              icon: Icons.rocket_launch_rounded,
              label: 'New workspace',
              onPressed: () async {
                final n = await promptText(context, title: 'New workspace', icon: Icons.rocket_launch_rounded, initial: name.isEmpty ? '' : "$name's Workspace");
                if (n != null) bloc.add(WorkspaceCreated(n));
              },
            ),
          );
        }
        final tree = state.tree!;
        final lists = [for (final s in tree.spaces) for (final l in s.allLists) (s, l)];
        final online = [for (final m in state.members) if (state.online.contains(m.id)) m.user];
        final wide = isWide(context);

        Future<void> newList() async {
          if (tree.spaces.isEmpty) {
            final n = await promptText(context, title: 'New space', icon: Icons.workspaces_rounded,
                message: 'Create a space first. Spaces group related lists.');
            if (n != null) bloc.add(SpaceCreated(n));
            return;
          }
          final n = await promptText(context, title: 'New list', icon: Icons.checklist_rounded, message: 'In ${tree.spaces.first.name}');
          if (n != null) bloc.add(ListCreated(tree.spaces.first.id, n));
        }

        return RefreshIndicator(
          onRefresh: () async => bloc.add(const WorkspaceRefreshed()),
          child: ListView(
            padding: EdgeInsets.fromLTRB(wide ? 32 : 16, wide ? 28 : 8, wide ? 32 : 16, 40),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    FadeSlideIn(
                      child: _HeroBanner(
                        name: name,
                        workspace: tree.name,
                        wide: wide,
                        canManage: state.canManage,
                        onNewList: newList,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _StatsRow(
                      stats: [
                        _Stat('Spaces', tree.spaces.length, Icons.workspaces_rounded, AppColors.brandGradient),
                        _Stat('Lists', lists.length, Icons.checklist_rounded, AppColors.oceanGradient),
                        _Stat('Members', state.members.length, Icons.groups_rounded, AppColors.sunsetGradient),
                        _Stat('Online now', online.length, Icons.bolt_rounded, AppColors.mintGradient),
                      ],
                    ),
                    const SizedBox(height: 32),
                    FadeSlideIn(
                      index: 4,
                      child: Row(children: [
                        Expanded(child: Text('Your lists', style: context.text.titleLarge)),
                        if (state.canManage)
                          TextButton.icon(onPressed: newList, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('New list')),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    if (lists.isEmpty)
                      _Panel(
                        child: EmptyState(
                          compact: true,
                          spot: Spot.lists,
                          title: 'No lists yet',
                          message: state.canManage ? 'Lists hold your tasks. Create one to get going.' : 'Ask an admin to create a list.',
                          action: state.canManage ? FilledButton.icon(onPressed: newList, icon: const Icon(Icons.add_rounded), label: const Text('Create a list')) : null,
                        ),
                      )
                    else
                      LayoutBuilder(builder: (context, c) {
                        final cols = (c.maxWidth / 280).floor().clamp(1, 4);
                        final w = (c.maxWidth - (cols - 1) * 14) / cols;
                        return Wrap(spacing: 14, runSpacing: 14, children: [
                          for (var i = 0; i < lists.length; i++)
                            SizedBox(
                              width: w,
                              child: FadeSlideIn(index: 5 + i, child: _ListCard(space: lists[i].$1, list: lists[i].$2)),
                            ),
                        ]);
                      }),
                    const SizedBox(height: 32),
                    FadeSlideIn(
                      index: 6,
                      child: _TeamPanel(state: state, online: online.length),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

String _greeting() {
  final h = DateTime.now().hour;
  if (h < 5) return 'Working late';
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.name, required this.workspace, required this.wide, required this.canManage, required this.onNewList});

  final String name;
  final String workspace;
  final bool wide;
  final bool canManage;
  final VoidCallback onNewList;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('EEEE, d MMMM').format(DateTime.now());
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(AppRadii.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wb_sunny_rounded, color: Colors.white, size: 14),
          const SizedBox(width: 6),
          Text(date, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ),
      const SizedBox(height: 14),
      Text(
        name.isEmpty ? '${_greeting()}!' : '${_greeting()}, $name',
        style: context.text.headlineMedium?.copyWith(color: Colors.white, fontSize: wide ? 32 : 26),
      ),
      const SizedBox(height: 6),
      Text(
        'Here’s what’s happening in $workspace.',
        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 15),
      ),
      const SizedBox(height: 20),
      Wrap(spacing: 10, runSpacing: 10, children: [
        if (canManage)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.brandDeep),
            onPressed: onNewList,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New list'),
          ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withValues(alpha: 0.5))),
          onPressed: () => openTaskSearch(context),
          icon: const Icon(Icons.search_rounded, size: 18),
          label: const Text('Find a task'),
        ),
      ]),
    ]);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.xl + 4),
      child: AuroraBackground(
        child: Padding(
          padding: EdgeInsets.all(wide ? 32 : 22),
          child: wide
              ? Row(children: [
                  Expanded(child: text),
                  const SizedBox(width: 24),
                  const SizedBox(height: 200, child: FittedBox(child: HeroBoardIllustration(width: 380))),
                ])
              : text,
        ),
      ),
    );
  }
}

class _Stat {
  const _Stat(this.label, this.value, this.icon, this.gradient);
  final String label;
  final int value;
  final IconData icon;
  final Gradient gradient;
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});
  final List<_Stat> stats;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 720 ? 4 : 2;
      final w = (c.maxWidth - (cols - 1) * 14) / cols;
      return Wrap(spacing: 14, runSpacing: 14, children: [
        for (var i = 0; i < stats.length; i++)
          SizedBox(
            width: w,
            child: FadeSlideIn(
              index: i + 1,
              child: _Panel(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  IconTile(icon: stats[i].icon, gradient: stats[i].gradient, size: 42),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CountUp(stats[i].value, style: context.text.headlineSmall?.copyWith(height: 1.1)),
                      Text(stats[i].label, style: context.text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ]);
    });
  }
}

/// Card surface with a hairline and soft shadow.
class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: context.card,
          borderRadius: BorderRadius.circular(AppRadii.lg + 2),
          border: Border.all(color: context.hairline),
          boxShadow: softShadow(context, strength: 0.6),
        ),
        child: child,
      );
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.space, required this.list});
  final Space space;
  final TaskListRef list;

  @override
  Widget build(BuildContext context) {
    final gradient = AppColors.gradientFor(list.id);
    return Pressable(
      onTap: () => context.go('/list/${list.id}'),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.card,
          borderRadius: BorderRadius.circular(AppRadii.lg + 2),
          border: Border.all(color: context.hairline),
          boxShadow: softShadow(context, strength: 0.7),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(height: 5, decoration: BoxDecoration(gradient: gradient)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
            child: Row(children: [
              IconTile(icon: Icons.checklist_rounded, gradient: gradient, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(list.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                  const SizedBox(height: 2),
                  Row(children: [
                    Icon(Icons.workspaces_rounded, size: 13, color: context.muted),
                    const SizedBox(width: 4),
                    Flexible(child: Text(space.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall)),
                  ]),
                ]),
              ),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: context.colors.primary.withValues(alpha: 0.08), shape: BoxShape.circle),
                child: Icon(Icons.arrow_forward_rounded, size: 17, color: context.colors.primary),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _TeamPanel extends StatelessWidget {
  const _TeamPanel({required this.state, required this.online});
  final WorkspaceState state;
  final int online;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(20),
      child: Row(children: [
        const IconTile(icon: Icons.groups_rounded, gradient: AppColors.sunsetGradient, size: 46),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your team', style: context.text.titleMedium),
            const SizedBox(height: 2),
            Text(
              online > 0 ? '$online of ${state.members.length} online right now' : '${state.members.length} member${state.members.length == 1 ? '' : 's'}',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 10),
            AvatarStack(users: [for (final m in state.members) m.user], size: 30, max: 6),
          ]),
        ),
        if (state.canManage)
          FilledButton.tonalIcon(
            onPressed: () => showMembersSheet(context),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('Invite'),
          )
        else
          TextButton(onPressed: () => showMembersSheet(context), child: const Text('View')),
      ]),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView(padding: const EdgeInsets.all(24), physics: const NeverScrollableScrollPhysics(), children: [
        const SkeletonBox(height: 190, radius: 26),
        const SizedBox(height: 20),
        Row(children: [
          for (var i = 0; i < 4; i++) ...[
            const Expanded(child: SkeletonBox(height: 74, radius: 18)),
            if (i < 3) const SizedBox(width: 14),
          ],
        ]),
        const SizedBox(height: 32),
        const SkeletonBox(width: 140, height: 20),
        const SizedBox(height: 14),
        for (var i = 0; i < 3; i++) ...[const SkeletonBox(height: 76, radius: 18), const SizedBox(height: 14)],
      ]),
    );
  }
}
