import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../core/api/api_client.dart';

/// A server push, e.g. `task:updated` with its JSON payload.
class RealtimeEvent {
  const RealtimeEvent(this.name, this.data);
  final String name;
  final Map<String, dynamic> data;
}

/// Wraps the Socket.IO connection and exposes server events as a broadcast stream.
/// BLoCs listen to [events] and `add()` their own events to merge changes into state.
class RealtimeRepository {
  RealtimeRepository(this._api);

  final ApiClient _api;
  final _events = StreamController<RealtimeEvent>.broadcast();
  io.Socket? _socket;
  String? _workspaceId;
  bool _refreshingAuth = false;

  Stream<RealtimeEvent> get events => _events.stream;

  static const _forwarded = {
    'task:created',
    'task:updated',
    'task:deleted',
    'comment:created',
    'comment:deleted',
    'workspace:updated',
    'presence',
  };

  void connect() {
    if (_socket != null) return;
    final socket = io.io(
      _api.baseUrl,
      io.OptionBuilder().setTransports(['websocket']).disableAutoConnect().enableReconnection().build(),
    );
    // Async auth callback: every (re)connect sends the current access token.
    socket.auth = (void Function(Map<String, dynamic>) cb) async {
      cb({'token': await _api.tokens.accessToken ?? ''});
    };
    socket.onConnect((_) {
      final ws = _workspaceId;
      if (ws != null) socket.emit('workspace:join', ws);
    });
    socket.onConnectError((err) async {
      // The server rejects expired JWTs in its handshake middleware; refresh once and retry.
      if ('$err'.contains('unauthorized') && !_refreshingAuth) {
        _refreshingAuth = true;
        final ok = await _api.refreshTokens();
        _refreshingAuth = false;
        if (ok && _socket == socket) socket.connect();
      }
    });
    socket.onAny((event, data) {
      if (_forwarded.contains(event) && data is Map) {
        _events.add(RealtimeEvent(event, Map<String, dynamic>.from(data)));
      }
    });
    _socket = socket..connect();
  }

  void joinWorkspace(String workspaceId) {
    if (_workspaceId == workspaceId) return;
    final previous = _workspaceId;
    _workspaceId = workspaceId;
    final socket = _socket;
    if (socket == null || !socket.connected) return; // joined in onConnect
    if (previous != null) socket.emit('workspace:leave', previous);
    socket.emit('workspace:join', workspaceId);
  }

  void disconnect() {
    _workspaceId = null;
    _socket?.dispose();
    _socket = null;
  }

  @visibleForTesting
  void inject(RealtimeEvent event) => _events.add(event);
}
