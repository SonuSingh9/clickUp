import 'package:equatable/equatable.dart';

import '../../auth/data/user.dart';

enum WorkspaceRole {
  owner,
  admin,
  member;

  static WorkspaceRole parse(String? v) => values.firstWhere((r) => r.name == v, orElse: () => member);

  /// Admins and owners manage spaces, folders, lists and members.
  bool get canManage => this != member;
  String get label => name[0].toUpperCase() + name.substring(1);
}

class WorkspaceSummary extends Equatable {
  const WorkspaceSummary({required this.id, required this.name, required this.role});

  factory WorkspaceSummary.fromJson(Map<String, dynamic> j) =>
      WorkspaceSummary(id: j['id'] as String, name: j['name'] as String, role: WorkspaceRole.parse(j['role'] as String?));

  final String id;
  final String name;
  final WorkspaceRole role;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'role': role.name};

  @override
  List<Object?> get props => [id, name, role];
}

class TaskListRef extends Equatable {
  const TaskListRef({required this.id, required this.name, required this.spaceId, this.folderId});

  factory TaskListRef.fromJson(Map<String, dynamic> j) => TaskListRef(
        id: j['id'] as String,
        name: j['name'] as String,
        spaceId: j['spaceId'] as String,
        folderId: j['folderId'] as String?,
      );

  final String id;
  final String name;
  final String spaceId;
  final String? folderId;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'spaceId': spaceId, 'folderId': folderId};

  @override
  List<Object?> get props => [id, name, spaceId, folderId];
}

class Folder extends Equatable {
  const Folder({required this.id, required this.name, required this.lists});

  factory Folder.fromJson(Map<String, dynamic> j) => Folder(
        id: j['id'] as String,
        name: j['name'] as String,
        lists: [for (final l in j['lists'] as List? ?? const []) TaskListRef.fromJson(l as Map<String, dynamic>)],
      );

  final String id;
  final String name;
  final List<TaskListRef> lists;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'lists': [for (final l in lists) l.toJson()]};

  @override
  List<Object?> get props => [id, name, lists];
}

class Space extends Equatable {
  const Space({required this.id, required this.name, this.color, required this.folders, required this.lists});

  factory Space.fromJson(Map<String, dynamic> j) => Space(
        id: j['id'] as String,
        name: j['name'] as String,
        color: j['color'] as String?,
        folders: [for (final f in j['folders'] as List? ?? const []) Folder.fromJson(f as Map<String, dynamic>)],
        lists: [for (final l in j['lists'] as List? ?? const []) TaskListRef.fromJson(l as Map<String, dynamic>)],
      );

  final String id;
  final String name;
  final String? color;
  final List<Folder> folders;

  /// Lists directly in the space (not inside a folder).
  final List<TaskListRef> lists;

  Iterable<TaskListRef> get allLists sync* {
    yield* lists;
    for (final f in folders) {
      yield* f.lists;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'folders': [for (final f in folders) f.toJson()],
        'lists': [for (final l in lists) l.toJson()],
      };

  @override
  List<Object?> get props => [id, name, color, folders, lists];
}

/// A workspace with its full Spaces > Folders > Lists hierarchy (the sidebar).
class WorkspaceTree extends Equatable {
  const WorkspaceTree({required this.id, required this.name, required this.role, required this.spaces});

  factory WorkspaceTree.fromJson(Map<String, dynamic> j) => WorkspaceTree(
        id: j['id'] as String,
        name: j['name'] as String,
        role: WorkspaceRole.parse(j['role'] as String?),
        spaces: [for (final s in j['spaces'] as List? ?? const []) Space.fromJson(s as Map<String, dynamic>)],
      );

  final String id;
  final String name;
  final WorkspaceRole role;
  final List<Space> spaces;

  TaskListRef? findList(String listId) {
    for (final s in spaces) {
      for (final l in s.allLists) {
        if (l.id == listId) return l;
      }
    }
    return null;
  }

  Space? findSpace(String spaceId) => spaces.where((s) => s.id == spaceId).firstOrNull;

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'role': role.name, 'spaces': [for (final s in spaces) s.toJson()]};

  @override
  List<Object?> get props => [id, name, role, spaces];
}

class Member extends Equatable {
  const Member({required this.user, required this.role});

  factory Member.fromJson(Map<String, dynamic> j) => Member(user: User.fromJson(j), role: WorkspaceRole.parse(j['role'] as String?));

  final User user;
  final WorkspaceRole role;

  String get id => user.id;

  Map<String, dynamic> toJson() => {...user.toJson(), 'role': role.name};

  @override
  List<Object?> get props => [user, role];
}

enum NodeKind { space, folder, list }
