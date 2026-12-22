import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/common.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/workspace_bloc.dart';
import '../data/workspace_models.dart';

Future<void> showMembersSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const FractionallySizedBox(heightFactor: 0.75, child: _MembersSheet()),
  );
}

class _MembersSheet extends StatelessWidget {
  const _MembersSheet();

  Future<void> _invite(BuildContext context) async {
    final email = TextEditingController();
    var role = WorkspaceRole.member;
    final result = await showDialog<(String, WorkspaceRole)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Invite member'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email', helperText: 'They need to have signed up already'),
            ),
            const SizedBox(height: 16),
            SegmentedButton<WorkspaceRole>(
              segments: const [
                ButtonSegment(value: WorkspaceRole.member, label: Text('Member')),
                ButtonSegment(value: WorkspaceRole.admin, label: Text('Admin')),
              ],
              selected: {role},
              onSelectionChanged: (s) => setState(() => role = s.first),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (email.text.trim().isNotEmpty) Navigator.pop(ctx, (email.text.trim(), role));
              },
              child: const Text('Invite'),
            ),
          ],
        ),
      ),
    );
    if (result != null && context.mounted) context.read<WorkspaceBloc>().add(MemberInvited(result.$1, result.$2));
  }

  @override
  Widget build(BuildContext context) {
    final me = switch (context.watch<AuthBloc>().state) {
      Authenticated(:final user) => user.id,
      _ => null,
    };
    return BlocBuilder<WorkspaceBloc, WorkspaceState>(builder: (context, state) {
      final theme = Theme.of(context);
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
          child: Row(children: [
            Expanded(child: Text('Members · ${state.members.length}', style: theme.textTheme.titleMedium)),
            if (state.canManage)
              FilledButton.tonalIcon(onPressed: () => _invite(context), icon: const Icon(Icons.person_add_alt), label: const Text('Invite')),
          ]),
        ),
        const Divider(),
        Expanded(
          child: ListView(children: [
            for (final m in state.members)
              ListTile(
                leading: UserAvatar(m.user, size: 36, online: state.online.contains(m.id)),
                title: Text(m.id == me ? '${m.user.name} (you)' : m.user.name),
                subtitle: Text(m.user.email),
                trailing: (state.canManage && m.role != WorkspaceRole.owner && m.id != me)
                    ? PopupMenuButton<String>(
                        child: Chip(label: Text(m.role.label)),
                        onSelected: (v) {
                          final bloc = context.read<WorkspaceBloc>();
                          if (v == 'remove') {
                            bloc.add(MemberRemoved(m.id));
                          } else {
                            bloc.add(MemberRoleChanged(m.id, WorkspaceRole.parse(v)));
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'admin', child: Text('Make admin')),
                          const PopupMenuItem(value: 'member', child: Text('Make member')),
                          const PopupMenuDivider(),
                          PopupMenuItem(value: 'remove', child: Text('Remove', style: TextStyle(color: theme.colorScheme.error))),
                        ],
                      )
                    : Chip(label: Text(m.role.label)),
              ),
          ]),
        ),
      ]);
    });
  }
}
