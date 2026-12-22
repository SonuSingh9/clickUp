import 'package:get_it/get_it.dart';

import '../features/auth/data/auth_repository.dart';
import '../features/realtime/realtime_repository.dart';
import '../features/tasks/data/task_repository.dart';
import '../features/workspace/data/workspace_repository.dart';
import 'api/api_client.dart';
import 'config.dart';
import 'storage/token_storage.dart';

final getIt = GetIt.instance;

void setupDependencies() {
  final tokens = TokenStorage();
  final api = ApiClient(baseUrl: AppConfig.apiUrl, tokens: tokens);
  getIt
    ..registerSingleton<TokenStorage>(tokens)
    ..registerSingleton<ApiClient>(api)
    ..registerLazySingleton(() => AuthRepository(api, tokens))
    ..registerLazySingleton(() => WorkspaceRepository(api))
    ..registerLazySingleton(() => TaskRepository(api))
    ..registerLazySingleton(() => RealtimeRepository(api));
}
