// Owns the WebSocket to the receiver and publishes its state to the UI.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'protocol.dart';

enum ConnectionStatus { disconnected, connecting, connected }

class PhoconConnection extends ChangeNotifier {
  static const connectTimeout = Duration(seconds: 5);

  ConnectionStatus _status = ConnectionStatus.disconnected;
  String? _error;
  WebSocket? _socket;

  ConnectionStatus get status => _status;

  /// Human-readable reason for the last failure, or null.
  String? get error => _error;

  Future<void> connect(String host, int port) async {
    if (_status != ConnectionStatus.disconnected) return;
    _setStatus(ConnectionStatus.connecting, error: null);
    try {
      final socket = await WebSocket.connect('ws://$host:$port')
          .timeout(connectTimeout);
      _socket = socket;
      _setStatus(ConnectionStatus.connected);
      socket.listen(
        _onServerMessage,
        onDone: () => _onClosed(socket, null),
        onError: (Object e) => _onClosed(socket, 'Connection lost: $e'),
        cancelOnError: true,
      );
    } on TimeoutException {
      _setStatus(
        ConnectionStatus.disconnected,
        error: 'No answer from $host:$port. Is the receiver running?',
      );
    } on SocketException catch (e) {
      _setStatus(
        ConnectionStatus.disconnected,
        error: 'Cannot reach $host:$port (${e.osError?.message ?? e.message}).',
      );
    } on WebSocketException catch (e) {
      _setStatus(
        ConnectionStatus.disconnected,
        error: 'Not a Phocon receiver: ${e.message}',
      );
    }
  }

  /// Sends a press or release. Silently ignored while not connected.
  void sendButton(String name, bool pressed) {
    final socket = _socket;
    if (_status != ConnectionStatus.connected || socket == null) return;
    socket.add(buttonMessage(name, pressed));
  }

  Future<void> disconnect() async {
    final socket = _socket;
    _socket = null;
    _setStatus(ConnectionStatus.disconnected, error: null);
    // Closing tells the receiver to release every button.
    await socket?.close(WebSocketStatus.normalClosure);
  }

  void _onServerMessage(dynamic data) {
    // The receiver only ever sends error reports; show them.
    if (data is! String) return;
    final Object? message;
    try {
      message = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (message is Map && message['type'] == 'error') {
      _error = 'Receiver rejected a message: ${message['message']}';
      notifyListeners();
    }
  }

  void _onClosed(WebSocket socket, String? reason) {
    if (!identical(socket, _socket)) return; // an old socket we already dropped
    _socket = null;
    final code = socket.closeCode;
    _setStatus(
      ConnectionStatus.disconnected,
      error:
          reason ??
          (code == null || code == WebSocketStatus.normalClosure
              ? 'Receiver closed the connection.'
              : 'Receiver closed the connection (code $code).'),
    );
  }

  void _setStatus(ConnectionStatus status, {String? error}) {
    _status = status;
    _error = error;
    notifyListeners();
  }

  @override
  void dispose() {
    _socket?.close(WebSocketStatus.goingAway);
    super.dispose();
  }
}
