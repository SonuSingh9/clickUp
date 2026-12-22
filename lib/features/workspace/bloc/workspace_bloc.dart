import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/json.dart';
import '../../realtime/realtime_repository.dart';
import '../data/workspace_models.dart';
import '../data/workspace_repository.dart';

// ---------- Events ----------

sealed class WorkspaceEvent extends Equatable {
  const WorkspaceEvent();
  @override
  List<Object?> get props => [];
}

final class WorkspacesRequested extends WorkspaceEvent {
  const WorkspacesRequested();
}

final class WorkspaceSelected extends WorkspaceEvent {
  const WorkspaceSelected(this.workspaceId);
  final String workspaceId;
  @override
  List<Object?> get props => [workspaceId];
}

final class WorkspaceCreated extends WorkspaceEvent {
  const WorkspaceCreated(this.name);
  final String name;
  @override
  List<Object?> get props => [name];
}

final class SpaceCreated extends WorkspaceEvent {
  const SpaceCreated(this.name);
  final String name;
  @override
  List<Object?> get props => [name];
}

final class FolderCreated extends WorkspaceEvent {
  const FolderCreated(this.spaceId, this.name);
  final String spaceId;
  final String name;
  @override
  List<Object?> get props => [spaceId, name];
}

final class ListCreated extends WorkspaceEvent {
  const ListCreated(this.spaceId, this.name, {this.folderId});
  final String spaceId;
  final String name;
  final String? folderId;
  @override
  List<Object?> get props => [spaceId, name, folderId];
}

final class NodeRenamed extends WorkspaceEvent {
  const NodeRenamed(this.kind, this.id, this.name);
  final NodeKind kind;
  final String id;
  final String name;
  @override
  List<Object?> get props => [kind, id, name];
}

final class NodeDeleted extends WorkspaceEvent {
  const NodeDeleted(this.kind, this.id);
  final NodeKind kind;
  final String id;
  @override
  List<Object?> get props => [kind, id];
}

final class MemberInvited extends WorkspaceEvent {
  const MemberInvited(this.email, this.role);
  final String email;
  final WorkspaceRole role;
  @override
  List<Object?> get props => [email, role];
}

final class MemberRoleChanged extends WorkspaceEvent {
  const MemberRoleChanged(this.userId, this.role);
  final String userId;
  final WorkspaceRole role;
  @override
  List<Object?> get props => [userId, role];
}

final class MemberRemoved extends WorkspaceEvent {
  const MemberRemoved(this.userId);
  final String userId;
  @override
  List<Object?> get props => [userId];
}

/// Something in the hierarchy changed on the server (realtime) — reload the tree.
final class WorkspaceRefreshed extends WorkspaceEvent {
  const WorkspaceRefreshed();
}

final class PresenceChanged extends WorkspaceEvent {
  const PresenceChanged(this.userIds);
  final Set<String> userIds;
  @override
  List<Object?> get props => [userIds];
}

final class WorkspaceReset extends WorkspaceEvent {
  const WorkspaceReset();
}

// ---------- State ----------

enum WorkspaceStatus { initial, loading, ready, failure }

class WorkspaceState extends Equatable {
  const WorkspaceState({
    this.status = WorkspaceStatus.initial,
    this.workspaces = const [],
    this.selectedId,
    this.tree,
    this.members = const [],
    this.online = const {},
    this.error,
    this.lastCreatedListId,
  });

  final WorkspaceStatus status;
  final List<WorkspaceSummary> workspaces;
  final String? selectedId;
  final WorkspaceTree? tree;
  final List<Member> members;
  final Set<String> online;

  /// One-shot message for a snackbar.
  final String? error;

  /// Set right after the user creates a list, so the UI can navigate to it.
  final String? lastCreatedListId;

  bool get canManage => tree?.role.canManage ?? false;

  WorkspaceState copyWith({
    WorkspaceStatus? status,
    List<WorkspaceSummary>? workspaces,
    String? Function()? selectedId,
    WorkspaceTree? Function()? tree,
    List<Member>? members,
    Set<String>? online,
    String? error,
    String? lastCreatedListId,
  }) =>
      WorkspaceState(
        status: status ?? this.status,
        workspaces: workspaces ?? this.workspaces,
        selectedId: selectedId != null ? selectedId() : this.selectedId,
        tree: tree != null ? tree() : this.tree,
        members: members ?? this.members,
        online: online ?? this.online,
        error: error,
        lastCreatedListId: lastCreatedListId,
      );

  @override
  List<Object?> get props => [status, workspaces, selectedId, tree, members, online, error, lastCreatedListId];
}

// ---------- Bloc ----------

/// Hydrated: the workspace list and sidebar tree survive restarts, so the app opens instantly
/// (and works read-only offline), then refreshes from the API.
class WorkspaceBloc extends HydratedBloc<WorkspaceEvent, WorkspaceState> {
  WorkspaceBloc(this._repo, this._realtime) : super(const WorkspaceState()) {
    on<WorkspacesRequested>(_onRequested);
    on<WorkspaceSelected>(_onSelected);
    on<WorkspaceRefreshed>((e, emit) => _loadTree(emit, state.selectedId));
    on<WorkspaceCreated>(_onCreated);
    on<SpaceCreated>((e, emit) => _mutate(emit, () => _repo.createSpace(state.selectedId!, e.name)));
    on<FolderCreated>((e, emit) => _mutate(emit, () => _repo.createFolder(e.spaceId, e.name)));
    on<ListCreated>(_onListCreated);
    on<NodeRenamed>((e, emit) => _mutate(emit, () => _repo.rename(e.kind, e.id, e.name)));
    on<NodeDeleted>((e, emit) => _mutate(emit, () => _repo.delete(e.kind, e.id)));
    on<MemberInvited>((e, emit) => _mutate(emit, () => _repo.inviteMember(state.selectedId!, e.email, e.role)));
    on<MemberRoleChanged>((e, emit) => _mutate(emit, () => _repo.changeRole(state.selectedId!, e.userId, e.role)));
    on<MemberRemoved>((e, emit) => _mutate(emit, () => _repo.removeMember(state.selectedId!, e.userId)));
    on<PresenceChanged>((e, emit) => emit(state.copyWith(online: e.userIds)));
    on<WorkspaceReset>((e, emit) => emit(const WorkspaceState()));

    _sub = _realtime.events.listen((event) {
      final ws = event.data['workspaceId'];
      if (ws != state.selectedId) return;
      if (event.name == 'workspace:updated') add(const WorkspaceRefreshed());
      if (event.name == 'presence') {
        add(PresenceChanged({for (final id in event.data['userIds'] as List? ?? const []) id as String}));
      }
    });
  }

  final WorkspaceRepository _repo;
  final RealtimeRepository _realtime;
  late final StreamSubscription<RealtimeEvent> _sub;

  Future<void> _onRequested(WorkspacesRequested event, Emitter<WorkspaceState> emit) async {
    emit(state.copyWith(status: state.tree == null ? WorkspaceStatus.loading : null));
    try {
      final list = await _repo.fetchWorkspaces();
      final keep = list.any((w) => w.id == state.selectedId) ? state.selectedId : list.firstOrNull?.id;
      emit(state.copyWith(
        workspaces: list,
        selectedId: () => keep,
        tree: keep == state.selectedId ? null : () => null,
        status: keep == null ? WorkspaceStatus.ready : null,
      ));
      if (keep != null) await _loadTree(emit, keep);
    } catch (e) {
      emit(state.copyWith(status: state.tree == null ? WorkspaceStatus.failure : WorkspaceStatus.ready, error: describeError(e)));
    }
  }

  Future<void> _onSelected(WorkspaceSelected event, Emitter<WorkspaceState> emit) async {
    if (event.workspaceId == state.selectedId && state.tree != null) return;
    emit(state.copyWith(
      selectedId: () => event.workspaceId,
      tree: () => null,
      members: const [],
      online: const {},
      status: WorkspaceStatus.loading,
    ));
    await _loadTree(emit, event.workspaceId);
  }

  Future<void> _loadTree(Emitter<WorkspaceState> emit, String? workspaceId) async {
    if (workspaceId == null) return;
    try {
      final results = await Future.wait<Object>([_repo.fetchTree(workspaceId), _repo.fetchMembers(workspaceId)]);
      if (state.selectedId != workspaceId) return; // user switched meanwhile
      _realtime.joinWorkspace(workspaceId);
      emit(state.copyWith(
        tree: () => results[0] as WorkspaceTree,
        members: results[1] as List<Member>,
        status: WorkspaceStatus.ready,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: state.tree == null ? WorkspaceStatus.failure : WorkspaceStatus.ready,
        error: describeError(e),
      ));
    }
  }

  Future<void> _onCreated(WorkspaceCreated event, Emitter<WorkspaceState> emit) async {
    try {
      final ws = await _repo.createWorkspace(event.name);
      emit(state.copyWith(workspaces: [...state.workspaces, ws]));
      add(WorkspaceSelected(ws.id));
    } catch (e) {
      emit(state.copyWith(error: describeError(e)));
    }
  }

  Future<void> _onListCreated(ListCreated event, Emitter<WorkspaceState> emit) async {
    try {
      final list = await _repo.createList(event.spaceId, event.name, folderId: event.folderId);
      await _loadTree(emit, state.selectedId);
      emit(state.copyWith(lastCreatedListId: list.id));
    } catch (e) {
      emit(state.copyWith(error: describeError(e)));
    }
  }

  /// Runs a server mutation then reloads the tree (realtime also triggers a reload for others).
  Future<void> _mutate(Emitter<WorkspaceState> emit, Future<void> Function() action) async {
    try {
      await action();
      await _loadTree(emit, state.selectedId);
    } catch (e) {
      emit(state.copyWith(error: describeError(e)));
    }
  }

  @override
  WorkspaceState? fromJson(Map<String, dynamic> json) {
    try {
      return WorkspaceState(
        status: json['tree'] == null ? WorkspaceStatus.initial : WorkspaceStatus.ready,
        selectedId: json['selectedId'] as String?,
        workspaces: [for (final w in json['workspaces'] as List) WorkspaceSummary.fromJson(Map<String, dynamic>.from(w as Map))],
        tree: json['tree'] == null ? null : WorkspaceTree.fromJson(deepCastJson(json['tree'])),
        members: [for (final m in json['members'] as List? ?? const []) Member.fromJson(Map<String, dynamic>.from(m as Map))],
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(WorkspaceState state) => {
        'selectedId': state.selectedId,
        'workspaces': [for (final w in state.workspaces) w.toJson()],
        'tree': state.tree?.toJson(),
        'members': [for (final m in state.members) m.toJson()],
      };

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
