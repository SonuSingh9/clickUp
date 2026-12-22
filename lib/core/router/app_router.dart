import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/signup_page.dart';
import '../../features/task_detail/presentation/task_detail_panel.dart';
import '../../features/tasks/presentation/list_page.dart';
import '../../features/workspace/presentation/home_shell.dart';
import '../../features/workspace/presentation/workspace_home_page.dart';

/// Routes:
///   /login, /signup
///   /                      workspace home (pick or create a list)
///   /list/:listId          List / Board views
///   /task/:taskId          task detail (deep-linkable)
GoRouter createRouter(AuthBloc auth) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: _StreamListenable(auth.stream),
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final onAuthPage = loc == '/login' || loc == '/signup';
      return switch (auth.state) {
        AuthInitial() => loc == '/splash' ? null : '/splash',
        Authenticated() => (onAuthPage || loc == '/splash') ? '/' : null,
        AuthLoading() || Unauthenticated() => onAuthPage ? null : '/login',
      };
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator()))),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(path: '/signup', builder: (_, _) => const SignupPage()),
      ShellRoute(
        builder: (context, state, child) => HomeShell(currentPath: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const WorkspaceHomePage()),
          GoRoute(
            path: '/list/:listId',
            builder: (_, state) => ListPage(key: ValueKey(state.pathParameters['listId']), listId: state.pathParameters['listId']!),
          ),
          GoRoute(
            path: '/task/:taskId',
            builder: (_, state) => TaskDetailPage(taskId: state.pathParameters['taskId']!),
          ),
        ],
      ),
    ],
  );
}

class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }
  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
