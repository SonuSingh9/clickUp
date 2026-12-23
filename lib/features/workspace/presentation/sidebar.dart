import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/illustrations.dart';
import '../../../core/widgets/motion.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../tasks/data/task_repository.dart';
import '../bloc/workspace_bloc.dart';
import '../data/workspace_models.dart';
import 'members_sheet.dart';
import 'task_search.dart';

/// Opens workspace search and navigates to the picked task.
Future<void> openTaskSearch(BuildContext context, {VoidCallback? onNavigate}) async {
  final tree = context.read<WorkspaceBloc>().state.tree;
  if (tree == null) return;
  final hit = await showSearch(context: context, delegate: TaskSearchDelegate(getIt<TaskRepository>(), tree.id));
  if (hit != null && context.mounted) {
    onNavigate?.call();
    context.go('/task/${hit.id}');
  }
}

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, required this.currentPath, this.onNavigate});

  final String currentPath;
  final VoidCallback? onNavigate;

  void _go(BuildContext context, String path) {
    onNavigate?.call();
    context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.isDark ? const Color(0xFF111220) : Colors.white,
      child: SafeArea(
        right: false,
        child: BlocBuilder<WorkspaceBloc, WorkspaceState>(builder: (context, state) {
          final tree = state.tree;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(padding: EdgeInsets.fromLTRB(18, 18, 18, 14), child: AppWordmark(size: 28)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _WorkspaceSwitcher(state: state, onNavigate: onNavigate),
            ),
            const SizedBox(height: 12),
            if (tree != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _SearchButton(onTap: () => openTaskSearch(context, onNavigate: onNavigate)),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12), children: [
                _NavTile(icon: Icons.space_dashboard_rounded, label: 'Home', selected: currentPath == '/', onTap: () => _go(context, '/')),
                if (tree != null) ...[
                  _NavTile(
                    icon: Icons.groups_rounded,
                    label: 'Members',
                    trailing: AvatarStack(
                      users: [for (final m in state.members) if (state.online.contains(m.id)) m.user],
                      size: 22,
                      max: 3,
                    ),
                    onTap: () => showMembersSheet(context),
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.only(left: 10, bottom: 4),
                    child: SectionLabel(
                      'Spaces',
                      trailing: state.canManage
                          ? _TinyIconButton(
                              tooltip: 'New space',
                              icon: Icons.add_rounded,
                              onTap: () async {
                                final name = await promptText(context, title: 'New space', icon: Icons.workspaces_rounded,
                                    message: 'Spaces group related lists, like a team or a product area.');
                                if (name != null && context.mounted) context.read<WorkspaceBloc>().add(SpaceCreated(name));
                              },
                            )
                          : null,
                    ),
                  ),
                  for (var i = 0; i < tree.spaces.length; i++)
                    FadeSlideIn(
                      index: i,
                      child: _SpaceSection(
                        key: ValueKey(tree.spaces[i].id),
                        space: tree.spaces[i],
                        canManage: state.canManage,
                        currentPath: currentPath,
                        go: (p) => _go(context, p),
                      ),
                    ),
                  if (tree.spaces.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('No spaces yet', style: TextStyle(color: context.muted)),
                    ),
                ] else if (state.status == WorkspaceStatus.loading)
                  const _SidebarSkeleton(),
              ]),
            ),
            const _UserFooter(),
          ]);
        }),
      ),
    );
  }
}

class _SidebarSkeleton extends StatelessWidget {
  const _SidebarSkeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final w in [140.0, 110.0, 160.0, 90.0, 130.0]) ...[
              Row(children: [const SkeletonBox(width: 20, height: 20, radius: 6), const SizedBox(width: 10), SkeletonBox(width: w)]),
              const SizedBox(height: 16),
            ],
          ]),
        ),
      );
}

class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final mac = Theme.of(context).platform == TargetPlatform.macOS || Theme.of(context).platform == TargetPlatform.iOS;
    return Material(
      color: context.isDark ? const Color(0xFF1B1C2D) : const Color(0xFFF4F4FA),
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            Icon(Icons.search_rounded, size: 19, color: context.muted),
            const SizedBox(width: 10),
            Expanded(child: Text('Search tasks', style: TextStyle(color: context.muted))),
            if (isWide(context))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: context.card,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: context.hairline),
                ),
                child: Text(mac ? '⌘K' : 'Ctrl K', style: TextStyle(fontSize: 11, color: context.muted, fontWeight: FontWeight.w600)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _WorkspaceSwitcher extends StatelessWidget {
  const _WorkspaceSwitcher({required this.state, this.onNavigate});
  final WorkspaceState state;
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context) {
    final current = state.workspaces.where((w) => w.id == state.selectedId).firstOrNull;
    return PopupMenuButton<String>(
      tooltip: 'Switch workspace',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      constraints: const BoxConstraints(minWidth: 240),
      onSelected: (value) async {
        final bloc = context.read<WorkspaceBloc>();
        if (value == '__new') {
          final name = await promptText(context, title: 'New workspace', icon: Icons.rocket_launch_rounded,
              message: 'A workspace holds your team’s spaces, lists and tasks.');
          if (name != null) bloc.add(WorkspaceCreated(name));
        } else {
          bloc.add(WorkspaceSelected(value));
        }
        onNavigate?.call();
        if (context.mounted) context.go('/');
      },
      itemBuilder: (_) => [
        for (final w in state.workspaces)
          PopupMenuItem(
            value: w.id,
            child: Row(children: [
              _WorkspaceTile(name: w.name, id: w.id, size: 26),
              const SizedBox(width: 10),
              Expanded(child: Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (w.id == state.selectedId) Icon(Icons.check_rounded, size: 18, color: context.colors.primary),
            ]),
          ),
        if (state.workspaces.isNotEmpty) const PopupMenuDivider(),
        const PopupMenuItem(
          value: '__new',
          child: Row(children: [Icon(Icons.add_rounded, size: 20), SizedBox(width: 10), Text('New workspace')]),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.md + 2),
          border: Border.all(color: context.hairline),
        ),
        child: Row(children: [
          _WorkspaceTile(name: current?.name ?? 'W', id: current?.id ?? 'w', size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(current?.name ?? 'No workspace', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
              if (current != null) Text(current.role.label, style: context.text.bodySmall),
            ]),
          ),
          Icon(Icons.unfold_more_rounded, size: 18, color: context.muted),
        ]),
      ),
    );
  }
}

class _WorkspaceTile extends StatelessWidget {
  const _WorkspaceTile({required this.name, required this.id, required this.size});
  final String name;
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(gradient: AppColors.gradientFor(id), borderRadius: BorderRadius.circular(size * 0.28)),
        child: Text(
          name.isEmpty ? 'W' : name[0].toUpperCase(),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.45),
        ),
      );
}

class _TinyIconButton extends StatelessWidget {
  const _TinyIconButton({required this.icon, required this.onTap, required this.tooltip});
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(4), child: Icon(icon, size: 17, color: context.muted)),
        ),
      );
}

class _NavTile extends StatefulWidget {
  const _NavTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.trailing,
    this.indent = 0,
    this.leading,
    this.dense = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;
  final double indent;
  final Widget? leading;
  final bool dense;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final sel = widget.selected;
    final bg = sel
        ? primary.withValues(alpha: context.isDark ? 0.22 : 0.10)
        : (_hover ? context.colors.onSurface.withValues(alpha: 0.05) : Colors.transparent);
    final fg = sel ? primary : context.colors.onSurface;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.md - 2),
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: AppMotion.fast,
              padding: EdgeInsets.fromLTRB(10 + widget.indent, widget.dense ? 7 : 9, 6, widget.dense ? 7 : 9),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.md - 2)),
              child: Row(children: [
                widget.leading ?? Icon(widget.icon, size: 19, color: sel ? primary : context.muted),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontWeight: sel ? FontWeight.w700 : FontWeight.w500, fontSize: 14),
                  ),
                ),
                if (widget.trailing != null)
                  AnimatedOpacity(
                    duration: AppMotion.fast,
                    // Overflow menus fade in on hover (always visible on touch / when selected).
                    opacity: (widget.trailing is _NodeMenu && !_hover && !sel && isWide(context)) ? 0 : 1,
                    child: widget.trailing!,
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

enum _NodeAction { newList, newFolder, rename, delete }

class _NodeMenu extends StatelessWidget {
  const _NodeMenu({required this.kind, required this.id, required this.name, required this.spaceId});

  final NodeKind kind;
  final String id;
  final String name;
  final String spaceId;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 24,
      child: PopupMenuButton<_NodeAction>(
        icon: Icon(Icons.more_horiz_rounded, size: 18, color: context.muted),
        tooltip: 'More',
        padding: EdgeInsets.zero,
        iconSize: 18,
        onSelected: (action) async {
          final bloc = context.read<WorkspaceBloc>();
          switch (action) {
            case _NodeAction.newList:
              final n = await promptText(context, title: 'New list', icon: Icons.checklist_rounded);
              if (n != null) bloc.add(ListCreated(spaceId, n, folderId: kind == NodeKind.folder ? id : null));
            case _NodeAction.newFolder:
              final n = await promptText(context, title: 'New folder', icon: Icons.folder_rounded);
              if (n != null) bloc.add(FolderCreated(spaceId, n));
            case _NodeAction.rename:
              final n = await promptText(context, title: 'Rename ${kind.name}', initial: name, confirm: 'Save');
              if (n != null) bloc.add(NodeRenamed(kind, id, n));
            case _NodeAction.delete:
              final ok = await confirmAction(
                context,
                title: 'Delete "$name"?',
                message: 'This permanently deletes the ${kind.name} and every task inside it.',
              );
              if (ok) {
                bloc.add(NodeDeleted(kind, id));
                if (context.mounted) context.go('/');
              }
          }
        },
        itemBuilder: (_) => [
          if (kind != NodeKind.list) _item(_NodeAction.newList, Icons.checklist_rounded, 'New list'),
          if (kind == NodeKind.space) _item(_NodeAction.newFolder, Icons.create_new_folder_outlined, 'New folder'),
          _item(_NodeAction.rename, Icons.edit_outlined, 'Rename'),
          const PopupMenuDivider(),
          _item(_NodeAction.delete, Icons.delete_outline_rounded, 'Delete', danger: true),
        ],
      ),
    );
  }

  PopupMenuItem<_NodeAction> _item(_NodeAction v, IconData icon, String label, {bool danger = false}) => PopupMenuItem(
        value: v,
        child: Builder(builder: (context) {
          final c = danger ? context.colors.error : null;
          return Row(children: [Icon(icon, size: 18, color: c ?? context.muted), const SizedBox(width: 10), Text(label, style: TextStyle(color: c))]);
        }),
      );
}

class _SpaceSection extends StatefulWidget {
  const _SpaceSection({super.key, required this.space, required this.canManage, required this.currentPath, required this.go});

  final Space space;
  final bool canManage;
  final String currentPath;
  final void Function(String path) go;

  @override
  State<_SpaceSection> createState() => _SpaceSectionState();
}

class _SpaceSectionState extends State<_SpaceSection> {
  bool _open = true;
  final _openFolders = <String>{};
  bool _foldersInit = false;

  Widget _list(TaskListRef list, {double indent = 0}) {
    final color = AppColors.accentFor(list.id);
    return _NavTile(
      key: ValueKey(list.id),
      icon: Icons.circle,
      dense: true,
      leading: Container(width: 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 5.5), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      label: list.name,
      indent: indent,
      selected: widget.currentPath == '/list/${list.id}',
      trailing: widget.canManage ? _NodeMenu(kind: NodeKind.list, id: list.id, name: list.name, spaceId: widget.space.id) : null,
      onTap: () => widget.go('/list/${list.id}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final space = widget.space;
    if (!_foldersInit) {
      _openFolders.addAll(space.folders.map((f) => f.id));
      _foldersInit = true;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _NavTile(
        icon: Icons.workspaces_rounded,
        leading: Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(gradient: AppColors.gradientFor(space.id), borderRadius: BorderRadius.circular(6)),
          child: Text(space.name.isEmpty ? '?' : space.name[0].toUpperCase(),
              style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w800)),
        ),
        label: space.name,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (widget.canManage) _NodeMenu(kind: NodeKind.space, id: space.id, name: space.name, spaceId: space.id),
          AnimatedRotation(
            turns: _open ? 0 : -0.25,
            duration: AppMotion.medium,
            child: Icon(Icons.expand_more_rounded, size: 18, color: context.muted),
          ),
        ]),
        onTap: () => setState(() => _open = !_open),
      ),
      AnimatedSize(
        duration: AppMotion.medium,
        curve: AppMotion.emphasized,
        alignment: Alignment.topCenter,
        child: !_open
            ? const SizedBox(width: double.infinity)
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final folder in space.folders) ...[
                  _NavTile(
                    icon: _openFolders.contains(folder.id) ? Icons.folder_open_rounded : Icons.folder_rounded,
                    label: folder.name,
                    indent: 12,
                    dense: true,
                    trailing: widget.canManage
                        ? _NodeMenu(kind: NodeKind.folder, id: folder.id, name: folder.name, spaceId: space.id)
                        : null,
                    onTap: () => setState(() => _openFolders.contains(folder.id) ? _openFolders.remove(folder.id) : _openFolders.add(folder.id)),
                  ),
                  if (_openFolders.contains(folder.id)) ...[
                    for (final l in folder.lists) _list(l, indent: 26),
                    if (folder.lists.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(56, 2, 8, 8),
                        child: Text('No lists yet', style: context.text.bodySmall),
                      ),
                  ],
                ],
                for (final l in space.lists) _list(l, indent: 12),
                const SizedBox(height: 6),
              ]),
      ),
    ]);
  }
}

class _UserFooter extends StatelessWidget {
  const _UserFooter();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AuthBloc>().state;
    if (state is! Authenticated) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(
        color: context.isDark ? const Color(0xFF1B1C2D) : const Color(0xFFF6F5FD),
        borderRadius: BorderRadius.circular(AppRadii.md + 2),
      ),
      child: Row(children: [
        UserAvatar(state.user, size: 36, online: true),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(state.user.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
            Text(state.user.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
          ]),
        ),
        IconButton(
          tooltip: 'Log out',
          icon: Icon(Icons.logout_rounded, size: 20, color: context.muted),
          onPressed: () async {
            final ok = await confirmAction(context, title: 'Log out?', message: 'You can log back in any time.', confirm: 'Log out', icon: Icons.logout_rounded, danger: false);
            if (ok && context.mounted) context.read<AuthBloc>().add(const LogoutRequested());
          },
        ),
      ]),
    );
  }
}
