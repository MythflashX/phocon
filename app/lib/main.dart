import 'package:flutter/material.dart';

import 'connection.dart';
import 'protocol.dart';
import 'widgets/game_button.dart';

void main() {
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

  @override
  void dispose() {
    _connection.dispose();
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  void _toggleConnection() {
    if (_connection.status == ConnectionStatus.disconnected) {
      final port = int.tryParse(_port.text.trim()) ?? defaultPort;
      _connection.connect(_host.text.trim(), port);
    } else {
      _connection.disconnect();
    }
  }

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
                status: _connection.status,
                error: _connection.error,
                onPressed: _toggleConnection,
              ),
              Expanded(
                child: Center(
                  child: GameButton(
                    label: 'A',
                    size: 140,
                    onChanged: (pressed) =>
                        _connection.sendButton('a', pressed),
                  ),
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
    required this.status,
    required this.error,
    required this.onPressed,
  });

  final TextEditingController host;
  final TextEditingController port;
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
    };
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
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
                width: 80,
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
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.circle, size: 12, color: color),
              const SizedBox(width: 6),
              Text(label, key: const Key('status')),
              if (error != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.redAccent),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
