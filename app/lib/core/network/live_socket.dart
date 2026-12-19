import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

typedef LiveMessageHandler = void Function(Map<String, dynamic> message);

enum LiveConnectionState { connecting, connected, offline }

class LiveSocketClient {
  LiveSocketClient({
    required this.baseUrl,
    required this.onMessage,
    this.onStatusChanged,
  });

  final String baseUrl;
  final LiveMessageHandler onMessage;
  final ValueChanged<LiveConnectionState>? onStatusChanged;

  WebSocket? _socket;
  Timer? _reconnectTimer;
  bool _disposed = false;
  int _retryAttempt = 0;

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
    onStatusChanged?.call(LiveConnectionState.connecting);
    try {
      final ws = await WebSocket.connect(_wsUrl).timeout(const Duration(seconds: 4));
      if (_disposed) {
        await ws.close();
        return;
      }
      _socket = ws;
      _retryAttempt = 0;
      onStatusChanged?.call(LiveConnectionState.connected);
      ws.listen(
        (raw) {
          if (raw is! String) return;
          try {
            final decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) {
              onMessage(decoded);
            }
          } catch (e) {
            debugPrint('LiveSocket decode error: $e');
          }
        },
        onDone: _scheduleReconnect,
        onError: (Object e) {
          debugPrint('LiveSocket error: $e');
          _scheduleReconnect();
        },
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('LiveSocket connect failed: $e');
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _socket = null;
    onStatusChanged?.call(LiveConnectionState.offline);
    _reconnectTimer?.cancel();
    // Exponential backoff: 2s, 4s, 8s, capped at 15s
    final delaySec = (2 << _retryAttempt.clamp(0, 3)).clamp(2, 15);
    _retryAttempt = (_retryAttempt + 1).clamp(0, 4);
    _reconnectTimer = Timer(Duration(seconds: delaySec), _connect);
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _socket?.close();
    _socket = null;
  }
}
