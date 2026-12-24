// PhoconConnection against a fake receiver: a real WebSocket server in the test.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phocon/connection.dart';
import 'package:phocon/protocol.dart';

/// A minimal stand-in for the Python receiver.
class FakeReceiver {
  FakeReceiver({
    this.welcome = true,
    this.protocol = protocolVersion,
    this.requiredCode,
    this.player,
  });

  final bool welcome;
  final int protocol;

  /// The gamepad number the receiver hands out, or null to send a welcome
  /// with no player field, as receivers before milestone 13 do.
  final int? player;

  /// When set, a phone that sends another code is refused, as the real
  /// receiver refuses it.
  final String? requiredCode;

  Map<String, Object?> _welcome() => {
    'type': 'welcome',
    'protocol': protocol,
    if (player != null) 'player': player,
  };

  late final HttpServer _server;
  final sockets = <WebSocket>[];

  /// The phone's first message, kept apart: it is a handshake, not input.
  Map<String, dynamic>? hello;
  final received = <Map<String, dynamic>>[];
  int closedByPhone = 0;

  int get port => _server.port;

  Future<void> start([int port = 0]) async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    _server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      if (welcome && requiredCode == null) {
        socket.add(jsonEncode(_welcome()));
      }
      socket.listen((data) {
        final message = jsonDecode(data as String) as Map<String, dynamic>;
        if (message['type'] == 'hello') {
          hello = message;
          if (requiredCode == null) return;
          if (message['code'] == requiredCode) {
            socket.add(jsonEncode(_welcome()));
          } else {
            socket.add(
              jsonEncode({'type': 'error', 'message': 'wrong pairing code'}),
            );
            socket.close(closeUnauthorized, 'wrong pairing code');
          }
          return;
        }
        received.add(message);
      }, onDone: () => closedByPhone++);
    });
  }

  Future<void> stop() async {
    for (final s in sockets) {
      await s.close();
    }
    await _server.close(force: true);
  }
}

/// Waits until [condition] holds, polling every 10 ms, for up to 3 seconds.
Future<void> until(bool Function() condition) async {
  for (var i = 0; i < 300 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(condition(), isTrue, reason: 'condition not reached in time');
}

PhoconConnection fastConnection() => PhoconConnection(
  connectTimeout: const Duration(milliseconds: 500),
  reconnectDelays: const [Duration(milliseconds: 100)],
);

void main() {
  test('connected only after the welcome; then buttons are sent', () async {
    final receiver = FakeReceiver();
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port);
    await until(() => connection.status == ConnectionStatus.connected);
    connection.sendButton('a', true);
    connection.sendButton('a', false);
    await until(() => receiver.received.length == 2);
    expect(receiver.received.first, {
      'type': 'button',
      'name': 'a',
      'pressed': true,
    });
  });

  test('a server without a welcome is not a Phocon receiver', () async {
    final receiver = FakeReceiver(welcome: false);
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port);
    expect(connection.status, ConnectionStatus.connecting);
    await until(() => connection.status == ConnectionStatus.disconnected);
    expect(connection.error, contains('did not identify'));
  });

  test('a different protocol version is refused', () async {
    final receiver = FakeReceiver(protocol: 99);
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port);
    await until(() => connection.status == ConnectionStatus.disconnected);
    expect(connection.error, contains('protocol 99'));
  });

  test('busy receiver (close 4001): explain and do not retry', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      await socket.close(closeBusy, 'all 2 controller slots are in use');
    });
    final connection = fastConnection();
    addTearDown(() => server.close(force: true));
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', server.port);
    await until(() => connection.status == ConnectionStatus.disconnected);
    expect(connection.error, contains('all 2 controller slots are in use'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(connection.status, ConnectionStatus.disconnected);
  });

  test('nothing listening: report it, do not retry', () async {
    final unused = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = unused.port;
    await unused.close();
    final connection = fastConnection();
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', port);
    expect(connection.status, ConnectionStatus.disconnected);
    expect(connection.error, contains('Cannot reach'));
  });

  test('lost connection: reconnect automatically', () async {
    final receiver = FakeReceiver();
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port);
    await until(() => connection.status == ConnectionStatus.connected);
    await receiver.sockets.first.close(); // the PC side drops us
    await until(() => connection.status == ConnectionStatus.reconnecting);
    await until(() => connection.status == ConnectionStatus.connected);
    expect(receiver.sockets.length, 2);
  });

  test('disconnect during reconnection stops retrying', () async {
    final receiver = FakeReceiver();
    await receiver.start();
    final connection = fastConnection();
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port);
    await until(() => connection.status == ConnectionStatus.connected);
    await receiver.stop(); // receiver gone for good
    await until(() => connection.status == ConnectionStatus.reconnecting);
    await connection.disconnect();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(connection.status, ConnectionStatus.disconnected);
    expect(connection.error, isNull);
  });

  test('suspend closes the socket; resume reconnects', () async {
    final receiver = FakeReceiver();
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port);
    await until(() => connection.status == ConnectionStatus.connected);
    connection.suspend();
    await until(() => receiver.closedByPhone == 1);
    expect(connection.status, ConnectionStatus.disconnected);

    connection.resume();
    await until(() => connection.status == ConnectionStatus.connected);
    expect(receiver.sockets.length, 2);
  });

  group('address validation', () {
    test('accepts a normal address', () {
      expect(validateAddress('192.168.1.42', 8765), isNull);
      expect(validateAddress('my-pc.local', 8765), isNull);
    });

    test('rejects empty, URL-like and out-of-range input', () {
      expect(validateAddress('', 8765), isNotNull);
      expect(validateAddress('ws://192.168.1.42', 8765), isNotNull);
      expect(validateAddress('192.168.1.42:8765', 8765), isNotNull);
      expect(validateAddress('192.168.1.42', 0), isNotNull);
      expect(validateAddress('192.168.1.42', 87651), isNotNull);
    });

    test('an invalid port never leaves the connection stuck', () async {
      final connection = fastConnection();
      addTearDown(connection.dispose);
      await connection.connect('127.0.0.1', 87651);
      expect(connection.status, ConnectionStatus.disconnected);
      expect(connection.error, contains('Port must be'));
    });
  });

  test(
    'stick positions reach the receiver, and only while connected',
    () async {
      final receiver = FakeReceiver();
      await receiver.start();
      final connection = fastConnection();
      addTearDown(receiver.stop);
      addTearDown(connection.dispose);

      connection.sendStick('left', 1, 0); // before connecting: dropped
      await connection.connect('127.0.0.1', receiver.port);
      await until(() => connection.status == ConnectionStatus.connected);
      connection.sendStick('left', -0.5, 0.25);
      await until(() => receiver.received.isNotEmpty);

      expect(receiver.received, [
        {'type': 'stick', 'name': 'left', 'x': -0.5, 'y': 0.25},
      ]);
    },
  );

  test('the phone introduces itself before it presses anything', () async {
    final receiver = FakeReceiver();
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port, '864209');
    await until(() => connection.status == ConnectionStatus.connected);

    expect(receiver.hello, {
      'type': 'hello',
      'protocol': protocolVersion,
      'code': '864209',
    });
    expect(receiver.received, isEmpty); // nothing else, until a thumb moves
  });

  test('a wrong pairing code is explained and not retried', () async {
    final receiver = FakeReceiver(requiredCode: '111111');
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port, '222222');
    await until(() => connection.status == ConnectionStatus.disconnected);

    expect(connection.error, contains('wrong pairing code'));
    // Hammering the receiver with the same wrong code would help nobody.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(connection.status, ConnectionStatus.disconnected);
    expect(receiver.sockets, hasLength(1));
  });

  test('the right pairing code gets in', () async {
    final receiver = FakeReceiver(requiredCode: '111111');
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port, '111111');
    await until(() => connection.status == ConnectionStatus.connected);

    expect(connection.error, isNull);
  });

  test('code validation accepts six digits, or nothing at all', () {
    expect(validateCode('123456'), isNull);
    expect(validateCode(''), isNull); // the receiver may run with --no-pairing
    for (final bad in ['12345', '1234567', '12 456', 'abcdef', '12345a']) {
      expect(validateCode(bad), isNotNull, reason: bad);
    }
  });

  test('a malformed code never opens a socket', () async {
    final receiver = FakeReceiver();
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port, '12');

    expect(connection.status, ConnectionStatus.disconnected);
    expect(connection.error, contains('six digits'));
    expect(receiver.sockets, isEmpty);
  });

  // --------------------------------------------------------- milestone 13

  test('the welcome says which gamepad this phone was given', () async {
    final receiver = FakeReceiver(player: 2);
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    expect(connection.player, isNull);
    await connection.connect('127.0.0.1', receiver.port);
    await until(() => connection.status == ConnectionStatus.connected);
    expect(connection.player, 2);

    await connection.disconnect();
    expect(connection.player, isNull); // no stale badge once offline
  });

  test('a receiver that names no player counts as player 1', () async {
    final receiver = FakeReceiver(); // welcome without the field
    await receiver.start();
    final connection = fastConnection();
    addTearDown(receiver.stop);
    addTearDown(connection.dispose);

    await connection.connect('127.0.0.1', receiver.port);
    await until(() => connection.status == ConnectionStatus.connected);
    expect(connection.player, 1);
  });
}
