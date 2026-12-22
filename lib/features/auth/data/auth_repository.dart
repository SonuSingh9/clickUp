import '../../../core/api/api_client.dart';
import '../../../core/storage/token_storage.dart';
import 'user.dart';

class AuthRepository {
  AuthRepository(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

  Future<User> login({required String email, required String password}) async {
    final res = await _api.postPublic('/auth/login', {'email': email, 'password': password});
    return _saveSession(res.data as Map<String, dynamic>);
  }

  Future<User> signup({required String name, required String email, required String password}) async {
    final res = await _api.postPublic('/auth/signup', {'name': name, 'email': email, 'password': password});
    return _saveSession(res.data as Map<String, dynamic>);
  }

  /// Returns the signed-in user, or null when there is no stored session.
  Future<User?> currentUser() async {
    if (await _tokens.refreshToken == null) return null;
    final res = await _api.get('/auth/me');
    return User.fromJson(res.data as Map<String, dynamic>);
  }

  Future<void> logout() async {
    final refresh = await _tokens.refreshToken;
    await _tokens.clear();
    if (refresh != null) {
      try {
        await _api.postPublic('/auth/logout', {'refreshToken': refresh});
      } catch (_) {
        // Best effort: the local session is already gone.
      }
    }
  }

  Future<User> _saveSession(Map<String, dynamic> data) async {
    await _tokens.save(accessToken: data['accessToken'] as String, refreshToken: data['refreshToken'] as String);
    return User.fromJson(data['user'] as Map<String, dynamic>);
  }
}
