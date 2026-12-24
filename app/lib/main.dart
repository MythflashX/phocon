import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connection.dart';
import 'protocol.dart';
import 'widgets/analog_stick.dart';
import 'widgets/dpad.dart';
import 'widgets/face_buttons.dart';
import 'widgets/menu_buttons.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A controller is held sideways; hide the status and navigation bars too.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const PhoconApp());
}

class PhoconApp extends StatelessWidget {
  const PhoconApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Phocon',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF2E7D6F),
        scaffoldBackgroundColor: const Color(0xFF15191E),
      ),
      home: const ControllerScreen(),
    );
  }
}

class ControllerScreen extends StatefulWidget {
  const ControllerScreen({super.key});

  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen> {
  final _connection = PhoconConnection();
  final _host = TextEditingController();
  final _port = TextEditingController(text: '$defaultPort');
  final _code = TextEditingController();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Leaving the app releases the controller; coming back reconnects.
    _lifecycle = AppLifecycleListener(
      onHide: _connection.suspend,
      onShow: _connection.resume,
    );
    _loadLastAddress();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _connection.dispose();
    _host.dispose();
    _port.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadLastAddress() async {
    final prefs = await SharedPreferences.getInstance();
    _host.text = prefs.getString('host') ?? '';
    _port.text = '${prefs.getInt('port') ?? defaultPort}';
    // The code is remembered too: the receiver keeps the same one across
    // restarts, so it is typed once and not again.
    _code.text = prefs.getString('code') ?? '';
  }

  Future<void> _toggleConnection() async {
    if (_connection.status != ConnectionStatus.disconnected) {
      await _connection.disconnect();
      return;
    }
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? defaultPort;
    final code = _code.text.trim();
    if (validateAddress(host, port) == null && validateCode(code) == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('host', host);
      await prefs.setInt('port', port);
      await prefs.setString('code', code);
    }
    await _connection.connect(host, port, code);
  }

  void _send(String name, bool pressed) {
    if (pressed) HapticFeedback.lightImpact();
    _connection.sendButton(name, pressed);
  }

  // No haptics here: a stick reports many times a second while the thumb
  // moves, and buzzing on each one would be unbearable.
  void _sendStick(String name, double x, double y) =>
      _connection.sendStick(name, x, y);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _connection,
          builder: (context, _) => Column(
            children: [
              _ConnectionBar(
                host: _host,
                port: _port,
                code: _code,
                status: _connection.status,
                error: _connection.error,
                onPressed: _toggleConnection,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    // Four clusters now share the glass: D-pad and face
                    // buttons on the upper corners, where the thumbs rest,
                    // and the two sticks below them, closer to the middle so
                    // the hands do not have to spread. Everything is
                    // measured from the smaller of the two fits, so nothing
                    // overflows on a short or narrow phone.
                    final size = math.min(
                      box.maxHeight * 0.46,
                      box.maxWidth * 0.26,
                    );
                    return Padding(
                      // A little room under the sticks: flush with the
                      // bottom edge they are harder to reach and look cut off.
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                      child: Stack(
                        children: [
                          Align(
                            alignment: Alignment.topLeft,
                            child: DPad(size: size, onChanged: _send),
                          ),
                          Align(
                            alignment: Alignment.topRight,
                            child: FaceButtons(size: size, onChanged: _send),
                          ),
                          Align(
                            alignment: const Alignment(0, -0.9),
                            child: MenuButtons(
                              size: size * 0.75,
                              onChanged: _send,
                            ),
                          ),
                          Align(
                            alignment: const Alignment(-0.45, 1),
                            child: AnalogStick(
                              size: size,
                              label: 'L',
                              onChanged: (x, y) => _sendStick('left', x, y),
                            ),
                          ),
                          Align(
                            alignment: const Alignment(0.45, 1),
                            child: AnalogStick(
                              size: size,
                              label: 'R',
                              onChanged: (x, y) => _sendStick('right', x, y),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectionBar extends StatelessWidget {
  const _ConnectionBar({
    required this.host,
    required this.port,
    required this.code,
    required this.status,
    required this.error,
    required this.onPressed,
  });

  final TextEditingController host;
  final TextEditingController port;
  final TextEditingController code;
  final ConnectionStatus status;
  final String? error;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final editable = status == ConnectionStatus.disconnected;
    final (label, color) = switch (status) {
      ConnectionStatus.disconnected => ('Disconnected', Colors.redAccent),
      ConnectionStatus.connecting => ('Connecting…', Colors.amber),
      ConnectionStatus.connected => ('Connected', Colors.greenAccent),
      ConnectionStatus.reconnecting => ('Reconnecting…', Colors.amber),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 12, color: color),
              const SizedBox(width: 6),
              SizedBox(
                width: 100,
                child: Text(
                  label,
                  key: const Key('status'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // The address field takes whatever is left, so the bar fits a
              // small phone as well as a tablet.
              Expanded(
                child: TextField(
                  key: const Key('host'),
                  controller: host,
                  enabled: editable,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'PC address',
                    hintText: '192.168.1.42',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 64,
                child: TextField(
                  key: const Key('port'),
                  controller: port,
                  enabled: editable,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Port',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 84,
                child: TextField(
                  key: const Key('code'),
                  controller: code,
                  enabled: editable,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Code',
                    hintText: '123456',
                    isDense: true,
                    counterText: '', // no "0/6" under a controller button
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                key: const Key('connect'),
                onPressed: status == ConnectionStatus.connecting
                    ? null
                    : onPressed,
                child: Text(editable ? 'Connect' : 'Disconnect'),
              ),
            ],
          ),
          // Always the same height, so messages never shift the controls
          // under the player's thumbs.
          Container(
            height: 24,
            alignment: Alignment.bottomLeft,
            child: Text(
              error ?? '',
              key: const Key('error'),
              style: const TextStyle(color: Colors.redAccent),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
