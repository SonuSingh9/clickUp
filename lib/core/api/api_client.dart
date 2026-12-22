import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../storage/token_storage.dart';
import 'api_exception.dart';

/// Every backend response is `{ data, meta? }` or `{ error: { code, message } }`.
class ApiResponse {
  const ApiResponse(this.data, this.meta);
  final dynamic data;
  final Map<String, dynamic>? meta;
}

/// Thin wrapper over the `http` package: base URL, JSON, JWT header on every request,
/// and a single-flight access-token refresh when the server answers 401.
class ApiClient {
  ApiClient({required this.baseUrl, required this.tokens, http.Client? client})
      : _http = client ?? http.Client();

  final String baseUrl;
  final TokenStorage tokens;
  final http.Client _http;

  /// Called when the refresh token is also rejected: the user must log in again.
  void Function()? onSessionExpired;

  Completer<bool>? _refreshing;

  Future<ApiResponse> get(String path, {Map<String, String>? query}) => _send('GET', path, query: query);
  Future<ApiResponse> post(String path, [Object? body]) => _send('POST', path, body: body ?? const {});
  Future<ApiResponse> patch(String path, Object body) => _send('PATCH', path, body: body);
  Future<ApiResponse> delete(String path) => _send('DELETE', path);

  /// For endpoints that must not carry (or refresh) the access token, e.g. login.
  Future<ApiResponse> postPublic(String path, Object body) => _send('POST', path, body: body, auth: false);

  Future<ApiResponse> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    bool auth = true,
    bool retry = true,
  }) async {
    final uri = Uri.parse('$baseUrl/api$path')
        .replace(queryParameters: (query == null || query.isEmpty) ? null : query);
    final request = http.Request(method, uri)
      ..headers['content-type'] = 'application/json'
      ..headers['accept'] = 'application/json';
    if (auth) {
      final token = await tokens.accessToken;
      if (token != null) request.headers['authorization'] = 'Bearer $token';
    }
    if (body != null) request.body = jsonEncode(body);

    final http.Response res;
    try {
      // 60s: a free-tier server (e.g. Render) sleeps when idle and takes ~50s to wake up.
      res = await http.Response.fromStream(await _http.send(request).timeout(const Duration(seconds: 60)));
    } on TimeoutException {
      throw const ApiException.network('The server is taking too long (it may be waking up). Please try again.');
    } catch (_) {
      throw const ApiException.network();
    }

    if (res.statusCode == 401 && auth && retry) {
      if (await refreshTokens()) return _send(method, path, body: body, query: query, retry: false);
      onSessionExpired?.call();
    }

    dynamic decoded;
    try {
      decoded = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw ApiException('Unexpected response from server (${res.statusCode})', statusCode: res.statusCode);
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      final map = decoded is Map<String, dynamic> ? decoded : const <String, dynamic>{};
      return ApiResponse(map['data'], map['meta'] as Map<String, dynamic>?);
    }
    final error = decoded is Map ? decoded['error'] : null;
    throw ApiException(
      error is Map ? (error['message'] as String? ?? 'Request failed') : 'Request failed (${res.statusCode})',
      statusCode: res.statusCode,
      code: error is Map ? error['code'] as String? : null,
    );
  }

  /// Exchanges the refresh token for a new pair. Concurrent callers share one request.
  Future<bool> refreshTokens() async {
    if (_refreshing != null) return _refreshing!.future;
    final completer = _refreshing = Completer<bool>();
    try {
      final refresh = await tokens.refreshToken;
      if (refresh == null) {
        completer.complete(false);
      } else {
        final res = await _send('POST', '/auth/refresh', body: {'refreshToken': refresh}, auth: false);
        await tokens.save(
          accessToken: res.data['accessToken'] as String,
          refreshToken: res.data['refreshToken'] as String,
        );
        completer.complete(true);
      }
    } on ApiException catch (e) {
      // Network failure: keep tokens so we can retry later. Rejected token: clear them.
      if (!e.isNetwork) await tokens.clear();
      completer.complete(false);
    } finally {
      _refreshing = null;
    }
    return completer.future;
  }
}
