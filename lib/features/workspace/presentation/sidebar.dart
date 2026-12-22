import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di.dart';
import '../../../core/widgets/common.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../tasks/data/task_repository.dart';
import '../bloc/workspace_bloc.dart';
import '../data/workspace_models.dart';
import 'members_sheet.dart';
import 'task_search.dart';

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
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: SafeArea(
        child: BlocBuilder<WorkspaceBloc, WorkspaceState>(builder: (context, state) {
          final tree = state.tree;
          return Column(children: [
            _WorkspaceSwitcher(state: state, onNavigate: onNavigate),
            const Divider(),
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(vertical: 6), children: [
                _NavTile(icon: Icons.home_outlined, label: 'Home', selected: currentPath == '/', onTap: () => _go(context, '/')),
                if (tree != null) ...[
                  _NavTile(
                    icon: Icons.search,
                    label: 'Search tasks',
                    onTap: () async {
                      final hit = await showSearch(context: context, delegate: TaskSearchDelegate(getIt<TaskRepository>(), tree.id));
                      if (hit != null && context.mounted) _go(context, '/task/${hit.id}');
                    },
                  ),
                  _NavTile(
                    icon: Icons.group_outlined,
                    label: 'Members',
                    trailing: AvatarStack(
                      users: [for (final m in state.members) if (state.online.contains(m.id)) m.user],
                      size: 22,
                      max: 3,
                    ),
                    onTap: () => showMembersSheet(context),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 4, 2),
                    child: Row(children: [
                      Expanded(child: Text('SPACES', style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1, color: theme.colorScheme.onSurfaceVariant))),
                      if (state.canManage)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          tooltip: 'New space',
                          icon: const Icon(Icons.add),
                          onPressed: () async {
                            final name = await promptText(context, title: 'New space');
                            if (name != null && context.mounted) context.read<WorkspaceBloc>().add(SpaceCreated(name));
                          },
                        ),
                    ]),
                  ),
                  for (final space in tree.spaces) _SpaceTile(space: space, canManage: state.canManage, currentPath: currentPath, go: (p) => _go(context, p)),
                ] else if (state.status == WorkspaceStatus.loading)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              ]),
            ),
            const Divider(),
            const _UserFooter(),
          ]);
        }),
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
    final theme = Theme.of(context);
    final current = state.workspaces.where((w) => w.id == state.selectedId).firstOrNull;
    return PopupMenuButton<String>(
      tooltip: 'Switch workspace',
      position: PopupMenuPosition.under,
      onSelected: (value) async {
        final bloc = context.read<WorkspaceBloc>();
        if (value == '__new') {
          final name = await promptText(context, title: 'New workspace');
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
              Expanded(child: Text(w.name)),
              if (w.id == state.selectedId) Icon(Icons.check, size: 18, color: theme.colorScheme.primary),
            ]),
          ),
        if (state.workspaces.isNotEmpty) const PopupMenuDivider(),
        const PopupMenuItem(value: '__new', child: Row(children: [Icon(Icons.add, size: 18), SizedBox(width: 8), Text('New workspace')])),
      ],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: theme.colorScheme.primary, borderRadius: BorderRadius.circular(8)),
            child: Text(
              (current?.name.isNotEmpty ?? false) ? current!.name[0].toUpperCase() : 'W',
              style: TextStyle(color: theme.colorScheme.onPrimary, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(current?.name ?? 'No workspace', maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
              if (current != null) Text(current.role.label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
          ),
          const Icon(Icons.unfold_more, size: 18),
        ]),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({required this.icon, required this.label, required this.onTap, this.selected = false, this.trailing, this.indent = 0});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;
  final double indent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: EdgeInsets.only(left: 10 + indent, right: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        selected: selected,
        selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
        leading: Icon(icon, size: 19),
        minLeadingWidth: 20,
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: trailing,
        onTap: onTap,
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
    return PopupMenuButton<_NodeAction>(
      icon: const Icon(Icons.more_horiz, size: 18),
      tooltip: 'More',
      padding: EdgeInsets.zero,
      onSelected: (action) async {
        final bloc = context.read<WorkspaceBloc>();
        switch (action) {
          case _NodeAction.newList:
            final n = await promptText(context, title: 'New list');
            if (n != null) bloc.add(ListCreated(spaceId, n, folderId: kind == NodeKind.folder ? id : null));
          case _NodeAction.newFolder:
            final n = await promptText(context, title: 'New folder');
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
        if (kind != NodeKind.list) const PopupMenuItem(value: _NodeAction.newList, child: Text('New list')),
        if (kind == NodeKind.space) const PopupMenuItem(value: _NodeAction.newFolder, child: Text('New folder')),
        const PopupMenuItem(value: _NodeAction.rename, child: Text('Rename')),
        const PopupMenuItem(value: _NodeAction.delete, child: Text('Delete')),
      ],
    );
  }
}

class _SpaceTile extends StatelessWidget {
  const _SpaceTile({required this.space, required this.canManage, required this.currentPath, required this.go});

  final Space space;
  final bool canManage;
  final String currentPath;
  final void Function(String path) go;

  Widget _list(BuildContext context, TaskListRef list, {double indent = 0}) => _NavTile(
        icon: Icons.format_list_bulleted,
        label: list.name,
        indent: indent,
        selected: currentPath == '/list/${list.id}',
        trailing: canManage ? _NodeMenu(kind: NodeKind.list, id: list.id, name: list.name, spaceId: space.id) : null,
        onTap: () => go('/list/${list.id}'),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: true,
        dense: true,
        visualDensity: VisualDensity.compact,
        tilePadding: const EdgeInsets.only(left: 18, right: 8),
        childrenPadding: EdgeInsets.zero,
        leading: Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: theme.colorScheme.tertiary, borderRadius: BorderRadius.circular(5)),
          child: Text(space.name.isEmpty ? '?' : space.name[0].toUpperCase(),
              style: TextStyle(fontSize: 11, color: theme.colorScheme.onTertiary, fontWeight: FontWeight.w700)),
        ),
        title: Text(space.name, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: canManage ? _NodeMenu(kind: NodeKind.space, id: space.id, name: space.name, spaceId: space.id) : null,
        children: [
          for (final folder in space.folders)
            ExpansionTile(
              initiallyExpanded: true,
              dense: true,
              visualDensity: VisualDensity.compact,
              tilePadding: const EdgeInsets.only(left: 30, right: 8),
              leading: const Icon(Icons.folder_outlined, size: 19),
              title: Text(folder.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: canManage
                  ? _NodeMenu(kind: NodeKind.folder, id: folder.id, name: folder.name, spaceId: space.id)
                  : null,
              children: [
                for (final l in folder.lists) _list(context, l, indent: 26),
                if (folder.lists.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(64, 2, 8, 8),
                    child: Text('No lists', style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          for (final l in space.lists) _list(context, l, indent: 12),
        ],
      ),
    );
  }
}

class _UserFooter extends StatelessWidget {
  const _UserFooter();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AuthBloc>().state;
    if (state is! Authenticated) return const SizedBox.shrink();
    return ListTile(
      leading: UserAvatar(state.user, size: 32),
      title: Text(state.user.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(state.user.email, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: 'Log out',
        icon: const Icon(Icons.logout),
        onPressed: () => context.read<AuthBloc>().add(const LogoutRequested()),
      ),
    );
  }
}
