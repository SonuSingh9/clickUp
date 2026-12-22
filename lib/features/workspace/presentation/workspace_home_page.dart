import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/common.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/workspace_bloc.dart';
import 'home_shell.dart';

class WorkspaceHomePage extends StatelessWidget {
  const WorkspaceHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final name = switch (context.watch<AuthBloc>().state) {
      Authenticated(:final user) => user.name.split(' ').first,
      _ => '',
    };
    return Scaffold(
      appBar: AppBar(leading: shellLeading(context), title: const Text('Home')),
      body: BlocBuilder<WorkspaceBloc, WorkspaceState>(builder: (context, state) {
        final bloc = context.read<WorkspaceBloc>();
        if (state.tree == null && (state.status == WorkspaceStatus.loading || state.status == WorkspaceStatus.initial)) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.status == WorkspaceStatus.failure && state.tree == null) {
          return EmptyState(
            icon: Icons.cloud_off,
            title: "Couldn't load your workspace",
            message: 'Check that the API server is running and reachable.',
            action: FilledButton(onPressed: () => bloc.add(const WorkspacesRequested()), child: const Text('Retry')),
          );
        }
        if (state.workspaces.isEmpty) {
          return EmptyState(
            icon: Icons.workspaces_outline,
            title: 'Create your first workspace',
            message: 'A workspace holds your spaces, lists and tasks. Invite your team once it exists.',
            action: FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('New workspace'),
              onPressed: () async {
                final n = await promptText(context, title: 'New workspace', initial: name.isEmpty ? '' : "$name's Workspace");
                if (n != null) bloc.add(WorkspaceCreated(n));
              },
            ),
          );
        }
        final tree = state.tree!;
        final lists = [for (final s in tree.spaces) for (final l in s.allLists) (s, l)];
        final theme = Theme.of(context);
        return RefreshIndicator(
          onRefresh: () async => bloc.add(const WorkspaceRefreshed()),
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text(name.isEmpty ? 'Welcome' : 'Hi, $name 👋', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(tree.name, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 24),
            Text('Your lists', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (lists.isEmpty)
              EmptyState(
                icon: Icons.playlist_add,
                title: 'No lists yet',
                message: state.canManage ? 'Create a space or list from the sidebar.' : 'Ask an admin to create a list.',
              ),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (final (space, list) in lists)
                SizedBox(
                  width: 260,
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Icon(Icons.format_list_bulleted, color: theme.colorScheme.primary),
                      title: Text(list.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(space.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.go('/list/${list.id}'),
                    ),
                  ),
                ),
            ]),
          ]),
        );
      }),
    );
  }
}
