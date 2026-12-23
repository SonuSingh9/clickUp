import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../bloc/workspace_bloc.dart';
import 'sidebar.dart';

/// Lets pages inside the shell know the layout and open the mobile drawer.
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.wide, required this.openDrawer, required super.child});

  final bool wide;
  final VoidCallback openDrawer;

  static ShellScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope old) => wide != old.wide;
}

/// AppBar leading for pages in the shell: a menu button on mobile, nothing on desktop.
Widget? shellLeading(BuildContext context) {
  final scope = ShellScope.maybeOf(context);
  if (scope == null || scope.wide) return null;
  return IconButton(icon: const Icon(Icons.menu_rounded), tooltip: 'Menu', onPressed: scope.openDrawer);
}

/// Responsive frame: permanent sidebar on desktop/web, drawer on phones. Same widgets, different density.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.currentPath, required this.child});

  final String currentPath;
  final Widget child;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    return BlocListener<WorkspaceBloc, WorkspaceState>(
      listener: (context, state) {
        if (state.error != null) showSnack(context, state.error!, icon: Icons.error_outline_rounded);
        if (state.lastCreatedListId != null) context.go('/list/${state.lastCreatedListId}');
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => openTaskSearch(context),
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => openTaskSearch(context),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= kWideLayoutBreakpoint;
            final content = ShellScope(
              wide: wide,
              openDrawer: () => _scaffoldKey.currentState?.openDrawer(),
              child: widget.child,
            );
            if (wide) {
              return Scaffold(
                body: Row(children: [
                  Container(
                    width: 272,
                    decoration: BoxDecoration(border: Border(right: BorderSide(color: context.hairline))),
                    child: Sidebar(currentPath: widget.currentPath),
                  ),
                  Expanded(child: content),
                ]),
              );
            }
            return Scaffold(
              key: _scaffoldKey,
              drawer: Drawer(
                width: 300,
                clipBehavior: Clip.antiAlias,
                child: Sidebar(currentPath: widget.currentPath, onNavigate: () => _scaffoldKey.currentState?.closeDrawer()),
              ),
              body: content,
            );
          }),
        ),
      ),
    );
  }
}
