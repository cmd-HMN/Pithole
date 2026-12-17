import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

typedef LiveMessageHandler = void Function(Map<String, dynamic> message);

class LiveSocketClient {
  LiveSocketClient({required this.baseUrl, required this.onMessage});

  final String baseUrl;
  final LiveMessageHandler onMessage;

  WebSocket? _socket;
  Timer? _reconnectTimer;
  bool _disposed = false;

  String get _wsUrl {
    if (baseUrl.startsWith('https://')) {
      return '${baseUrl.replaceFirst('https://', 'wss://')}/ws/live';
    }
    if (baseUrl.startsWith('http://')) {
      return '${baseUrl.replaceFirst('http://', 'ws://')}/ws/live';
    }
    return 'ws://127.0.0.1:8000/ws/live';
  }

  void start() {
    if (kIsWeb || _disposed) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _connect();
  }

  Future<void> _connect() async {
    if (_disposed) return;
    try {
      final ws = await WebSocket.connect(_wsUrl).timeout(const Duration(seconds: 4));
      if (_disposed) {
        await ws.close();
        return;
      }
      _socket = ws;
      ws.listen(
        (raw) {
          if (raw is! String) return;
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) {
              onMessage(decoded);
            }
          } catch (_) {}
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _socket = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), _connect);
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _socket?.close();
    _socket = null;
  }
}
