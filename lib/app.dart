import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

import 'core/api/api_client.dart';
import 'core/di.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/illustrations.dart' show kAppName;
import 'features/auth/bloc/auth_bloc.dart';
import 'features/realtime/realtime_repository.dart';
import 'features/workspace/bloc/workspace_bloc.dart';

class ClickUpApp extends StatefulWidget {
  const ClickUpApp({super.key});

  @override
  State<ClickUpApp> createState() => _ClickUpAppState();
}

class _ClickUpAppState extends State<ClickUpApp> {
  late final AuthBloc _auth;
  late final WorkspaceBloc _workspace;
  late final GoRouter _router;
  final _realtime = getIt<RealtimeRepository>();

  @override
  void initState() {
    super.initState();
    _auth = AuthBloc(getIt())..add(const AuthStarted());
    _workspace = WorkspaceBloc(getIt(), _realtime);
    _router = createRouter(_auth);
    getIt<ApiClient>().onSessionExpired = () => _auth.add(const SessionExpired());
  }

  @override
  void dispose() {
    _router.dispose();
    _auth.close();
    _workspace.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _auth),
        BlocProvider.value(value: _workspace),
      ],
      // Session lifecycle: connect realtime + load workspaces on login, tear down on logout.
      child: BlocListener<AuthBloc, AuthState>(
        listenWhen: (a, b) => a.runtimeType != b.runtimeType,
        listener: (context, state) {
          switch (state) {
            case Authenticated():
              _realtime.connect();
              _workspace.add(const WorkspacesRequested());
            case Unauthenticated():
              _realtime.disconnect();
              // Drop every cached workspace/list so the next user on this device sees nothing of ours.
              HydratedBloc.storage.clear().then((_) => _workspace.add(const WorkspaceReset()));
            default:
              break;
          }
        },
        child: MaterialApp.router(
          title: kAppName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          routerConfig: _router,
        ),
      ),
    );
  }
}
