// Owns the WebSocket to the receiver and publishes its state to the UI.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'protocol.dart';

enum ConnectionStatus { disconnected, connecting, connected, reconnecting }

/// Returns a message explaining what is wrong with [code], or null.
///
/// An empty code is allowed: the receiver can be started with --no-pairing,
/// and then there is no code to type.
String? validateCode(String code) {
  if (code.isEmpty) return null;
  if (!RegExp(r'^\d{6}$').hasMatch(code)) {
    return 'The pairing code is the six digits the receiver printed.';
  }
  return null;
}

/// Returns a message explaining what is wrong with [host]/[port], or null.
String? validateAddress(String host, int port) {
  if (host.isEmpty) return 'Enter the PC address shown by the receiver.';
  if (host.contains(RegExp(r'[\s/:]'))) {
    return 'Enter only the address, e.g. 192.168.1.42 (no ws://, port or spaces).';
  }
  if (port < 1 || port > 65535) return 'Port must be between 1 and 65535.';
  return null;
}

class PhoconConnection extends ChangeNotifier {
  PhoconConnection({
    this.connectTimeout = const Duration(seconds: 5),
    this.pingInterval = const Duration(seconds: 2),
    this.reconnectDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
    ],
  });

  /// Limit for opening the socket, and again for receiving the welcome.
  final Duration connectTimeout;

  /// The phone pings the PC too, so it notices a vanished PC (no pong in time
  /// closes the socket) and starts reconnecting.
  final Duration pingInterval;

  /// Waits between reconnection attempts; the last one repeats.
  final List<Duration> reconnectDelays;

  ConnectionStatus _status = ConnectionStatus.disconnected;
  String? _error;
  WebSocket? _socket;
  int? _player;

  String _host = '';
  int _port = defaultPort;
  String _code = '';

  /// The last explanation the receiver itself gave, used when it then closes
  /// the connection: "wrong pairing code" is more useful than a close code.
  String? _refusal;
  bool _wanted = false; // the user asked to be connected
  bool _suspended = false; // closed because the app went to the background
  int _attempt = 0;
  Timer? _retryTimer;
  Timer? _welcomeTimer;

  ConnectionStatus get status => _status;

  /// Which gamepad this phone was given, counting from 1, or null when not
  /// connected. The receiver can run several players at once, and a player
  /// needs to know which pad on the PC is theirs.
  int? get player => _player;

  /// Human-readable reason for the last failure, or null.
  String? get error => _error;

  /// Connects at the user's request. Failures are reported, not retried:
  /// a wrong address should be fixed, not hammered.
  Future<void> connect(String host, int port, [String code = '']) async {
    if (_status != ConnectionStatus.disconnected) return;
    final problem = validateAddress(host, port) ?? validateCode(code);
    if (problem != null) {
      _setStatus(ConnectionStatus.disconnected, error: problem);
      return;
    }
    _host = host;
    _port = port;
    _code = code;
    _wanted = true;
    _attempt = 0;
    await _open(retryOnFailure: false);
  }

  /// Sends a press or release. Silently ignored while not connected.
  void sendButton(String name, bool pressed) {
    final socket = _socket;
    if (_status != ConnectionStatus.connected || socket == null) return;
    socket.add(buttonMessage(name, pressed));
  }

  /// Sends a stick position. Silently ignored while not connected.
  void sendStick(String name, double x, double y) {
    final socket = _socket;
    if (_status != ConnectionStatus.connected || socket == null) return;
    socket.add(stickMessage(name, x, y));
  }

  /// Disconnects at the user's request and stops any reconnection.
  Future<void> disconnect() async {
    _wanted = false;
    _suspended = false;
    _setStatus(ConnectionStatus.disconnected, error: null);
    await _dropSocket(WebSocketStatus.normalClosure);
  }

  /// The app went to the background: release the controller so nothing can
  /// stay pressed, but remember to come back.
  void suspend() {
    if (!_wanted || _suspended) return;
    _suspended = true;
    _setStatus(ConnectionStatus.disconnected, error: 'Paused in background.');
    _dropSocket(WebSocketStatus.goingAway);
  }

  /// The app is visible again: reconnect if we were connected before.
  void resume() {
    if (!_suspended) return;
    _suspended = false;
    _attempt = 0;
    _open(retryOnFailure: true);
  }

  Future<void> _open({required bool retryOnFailure}) async {
    _retryTimer?.cancel();
    _setStatus(
      retryOnFailure
          ? ConnectionStatus.reconnecting
          : ConnectionStatus.connecting,
      error: _error,
    );
    final pending = WebSocket.connect('ws://$_host:$_port');
    final WebSocket socket;
    try {
      socket = await pending.timeout(connectTimeout);
    } on TimeoutException {
      // The attempt may still succeed later. Close it if it does, or that
      // stray connection would occupy the receiver's only controller slot.
      pending.then((late) => late.close(WebSocketStatus.goingAway)).ignore();
      return _failed(
        'No answer from $_host:$_port. Is the receiver running?',
        retryOnFailure,
      );
    } on SocketException catch (e) {
      final reason = e.osError?.message ?? e.message;
      return _failed('Cannot reach $_host:$_port ($reason).', retryOnFailure);
    } on WebSocketException catch (e) {
      return _failed('Not a Phocon receiver: ${e.message}', retryOnFailure);
    } catch (e) {
      // Anything else (e.g. a malformed address) must not leave the UI stuck
      // in "connecting".
      return _failed('Cannot connect: $e', retryOnFailure);
    }

    if (!_wanted || _suspended) {
      // The user disconnected (or the app was hidden) while we were connecting.
      socket.close(WebSocketStatus.normalClosure);
      return;
    }
    socket.pingInterval = pingInterval;
    _socket = socket;
    _refusal = null;
    // The receiver says nothing until the phone has introduced itself.
    socket.add(helloMessage(_code));
    socket.listen(
      (data) => _onServerMessage(socket, data),
      onDone: () => _onClosed(socket),
      onError: (Object _) => _onClosed(socket),
      cancelOnError: true,
    );
    // Only a welcome proves we reached a Phocon receiver that accepted us.
    _welcomeTimer = Timer(connectTimeout, () {
      if (identical(socket, _socket) && _status != ConnectionStatus.connected) {
        _dropSocket(WebSocketStatus.protocolError);
        _failed('$_host:$_port did not identify as a Phocon receiver.', false);
      }
    });
  }

  void _onServerMessage(WebSocket socket, dynamic data) {
    if (!identical(socket, _socket) || data is! String) return;
    final Object? message;
    try {
      message = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (message is! Map) return;
    switch (message['type']) {
      case 'welcome' when message['protocol'] == protocolVersion:
        _welcomeTimer?.cancel();
        _attempt = 0;
        // Receivers before milestone 13 send no player number; one player is
        // the right answer for them.
        final seat = message['player'];
        _player = seat is int && seat >= 1 ? seat : 1;
        _setStatus(ConnectionStatus.connected, error: null);
      case 'welcome':
        _dropSocket(WebSocketStatus.normalClosure);
        _failed(
          'Receiver speaks protocol ${message['protocol']}, '
          'this app speaks $protocolVersion. Update one of them.',
          false,
        );
      case 'error':
        _refusal = '${message['message']}';
        _error = 'Receiver rejected a message: $_refusal';
        notifyListeners();
    }
  }

  void _onClosed(WebSocket socket) {
    if (!identical(socket, _socket)) return; // a socket we already dropped
    _socket = null;
    _welcomeTimer?.cancel();
    if (socket.closeCode == closeBusy) {
      // The receiver says how many slots it has; its words beat a guess.
      final reason = socket.closeReason ?? '';
      _failed(
        reason.isEmpty
            ? 'Every controller slot on this PC is in use.'
            : 'The PC is full: $reason.',
        false,
      );
    } else if (socket.closeCode == closeUnauthorized) {
      // Retrying cannot help: the code, or the app, has to change.
      _failed(
        _refusal == null
            ? 'The PC refused this phone. Check the pairing code.'
            : 'The PC refused this phone: $_refusal',
        false,
      );
    } else {
      _failed('Connection lost.', true);
    }
  }

  /// Reports a failure; then either retries later or gives up.
  void _failed(String message, bool retry) {
    // The user disconnected, or the app was hidden, while this attempt ran:
    // its outcome no longer matters.
    if (!_wanted || _suspended) return;
    if (!retry) {
      _wanted = false;
      _setStatus(ConnectionStatus.disconnected, error: message);
      return;
    }
    final delay =
        reconnectDelays[math.min(_attempt, reconnectDelays.length - 1)];
    _attempt++;
    _setStatus(
      ConnectionStatus.reconnecting,
      error: '$message Retrying in ${delay.inSeconds} s…',
    );
    _retryTimer = Timer(delay, () => _open(retryOnFailure: true));
  }

  Future<void> _dropSocket(int code) async {
    _retryTimer?.cancel();
    _welcomeTimer?.cancel();
    final socket = _socket;
    _socket = null;
    // Closing tells the receiver to release every button.
    await socket?.close(code);
  }

  void _setStatus(ConnectionStatus status, {String? error}) {
    if (status != ConnectionStatus.connected) _player = null;
    _status = status;
    _error = error;
    notifyListeners();
  }

  @override
  void dispose() {
    _wanted = false;
    _dropSocket(WebSocketStatus.goingAway);
    super.dispose();
  }
}
