import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/motion.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../bloc/workspace_bloc.dart';
import '../data/workspace_models.dart';

Future<void> showMembersSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (_) => const FractionallySizedBox(heightFactor: 0.78, child: _MembersSheet()),
  );
}

Color _roleColor(WorkspaceRole role) => switch (role) {
      WorkspaceRole.owner => const Color(0xFFF59E0B),
      WorkspaceRole.admin => AppColors.brand,
      WorkspaceRole.member => const Color(0xFF0EA5E9),
    };

class _RolePill extends StatelessWidget {
  const _RolePill(this.role, {this.editable = false});
  final WorkspaceRole role;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final c = _roleColor(role);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (role == WorkspaceRole.owner) ...[Icon(Icons.workspace_premium_rounded, size: 13, color: c), const SizedBox(width: 4)],
        Text(role.label, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12)),
        if (editable) ...[const SizedBox(width: 2), Icon(Icons.expand_more_rounded, size: 15, color: c)],
      ]),
    );
  }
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
          icon: const IconTile(icon: Icons.person_add_alt_1_rounded, size: 48),
          title: const Text('Invite a teammate', textAlign: TextAlign.center),
          content: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('They need to have signed up already.', textAlign: TextAlign.center, style: TextStyle(color: ctx.muted)),
              const SizedBox(height: 18),
              TextField(
                controller: email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email address', prefixIcon: Icon(Icons.alternate_email_rounded)),
              ),
              const SizedBox(height: 16),
              SegmentedButton<WorkspaceRole>(
                segments: const [
                  ButtonSegment(value: WorkspaceRole.member, label: Text('Member'), icon: Icon(Icons.person_outline_rounded)),
                  ButtonSegment(value: WorkspaceRole.admin, label: Text('Admin'), icon: Icon(Icons.shield_outlined)),
                ],
                selected: {role},
                onSelectionChanged: (s) => setState(() => role = s.first),
              ),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: AppMotion.fast,
                child: Text(
                  role == WorkspaceRole.admin ? 'Admins can create spaces and lists and manage members.' : 'Members can create and edit tasks.',
                  key: ValueKey(role),
                  textAlign: TextAlign.center,
                  style: ctx.text.bodySmall,
                ),
              ),
            ]),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (email.text.trim().isNotEmpty) Navigator.pop(ctx, (email.text.trim(), role));
              },
              child: const Text('Send invite'),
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
      final online = state.members.where((m) => state.online.contains(m.id)).length;
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 20, 16),
          child: Row(children: [
            const IconTile(icon: Icons.groups_rounded, gradient: AppColors.sunsetGradient, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Members', style: context.text.titleLarge),
                Text('${state.members.length} total · $online online', style: context.text.bodySmall),
              ]),
            ),
            if (state.canManage)
              GradientButton(expand: false, height: 42, icon: Icons.person_add_alt_1_rounded, label: 'Invite', onPressed: () => _invite(context)),
          ]),
        ),
        const Divider(),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            itemCount: state.members.length,
            itemBuilder: (context, i) {
              final m = state.members[i];
              final editable = state.canManage && m.role != WorkspaceRole.owner && m.id != me;
              return FadeSlideIn(
                index: i,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  leading: UserAvatar(m.user, size: 40, online: state.online.contains(m.id)),
                  title: Row(children: [
                    Flexible(child: Text(m.user.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall)),
                    if (m.id == me) ...[
                      const SizedBox(width: 6),
                      Text('you', style: TextStyle(color: context.muted, fontSize: 12)),
                    ],
                  ]),
                  subtitle: Text(m.user.email, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: editable
                      ? PopupMenuButton<String>(
                          tooltip: 'Change role',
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
                            PopupMenuItem(value: 'remove', child: Text('Remove from workspace', style: TextStyle(color: context.colors.error))),
                          ],
                          child: _RolePill(m.role, editable: true),
                        )
                      : _RolePill(m.role),
                ),
              );
            },
          ),
        ),
      ]);
    });
  }
}
