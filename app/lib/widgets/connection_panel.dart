// The connection controls, kept out of the way.
//
// A gamepad is mostly used connected, so the address, port and code do not
// deserve a permanent strip across the top: they took a third of the height
// and pushed the thumbs together. Instead a small lamp-and-label pill sits
// above the buttons, and tapping it opens the panel. The panel opens itself
// when something goes wrong, and closes itself once the phone is connected.

import 'package:flutter/material.dart';

import '../connection.dart';
import '../retro.dart';

/// Colour and wording of the lamp for each state.
({Color colour, String text}) statusLamp(ConnectionStatus status) =>
    switch (status) {
      ConnectionStatus.connected => (colour: Retro.ledOn, text: 'CONNECTED'),
      ConnectionStatus.connecting => (colour: Retro.ledWait, text: 'LINKING'),
      ConnectionStatus.reconnecting => (
        colour: Retro.ledWait,
        text: 'RELINKING',
      ),
      ConnectionStatus.disconnected => (colour: Retro.ledOff, text: 'OFFLINE'),
    };

/// The always-visible pill: a lamp, a word, and the way into the panel.
class ConnectionPill extends StatelessWidget {
  const ConnectionPill({
    super.key,
    required this.status,
    required this.host,
    required this.onTap,
    this.height = 34,
  });

  final ConnectionStatus status;
  final String host;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final lamp = statusLamp(status);
    final text = status == ConnectionStatus.connected && host.isNotEmpty
        ? host
        : lamp.text;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(horizontal: height * 0.42),
        decoration: BoxDecoration(
          color: Retro.shellLight,
          borderRadius: BorderRadius.circular(height / 2),
          border: Border.all(color: Retro.shellDark, width: 1.5),
          boxShadow: Retro.raised(height * 0.14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Lamp(colour: lamp.colour, size: height * 0.3),
            SizedBox(width: height * 0.3),
            Text(
              text,
              key: const Key('status'),
              style: Retro.label(height * 0.32),
            ),
            SizedBox(width: height * 0.24),
            Icon(
              Icons.chevron_right,
              size: height * 0.52,
              color: Retro.inkFaint,
            ),
          ],
        ),
      ),
    );
  }
}

class _Lamp extends StatelessWidget {
  const _Lamp({required this.colour, required this.size});

  final Color colour;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colour,
        boxShadow: [
          BoxShadow(color: colour.withValues(alpha: 0.6), blurRadius: size),
        ],
      ),
    );
  }
}

/// The panel behind the pill: where the PC is, and the code to get in.
class ConnectionPanel extends StatelessWidget {
  const ConnectionPanel({
    super.key,
    required this.host,
    required this.port,
    required this.code,
    required this.status,
    required this.error,
    required this.onConnect,
    required this.onClose,
  });

  final TextEditingController host;
  final TextEditingController port;
  final TextEditingController code;
  final ConnectionStatus status;
  final String? error;
  final VoidCallback onConnect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final editable = status == ConnectionStatus.disconnected;
    return Stack(
      children: [
        // Tapping the darkened controller closes the panel.
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: Colors.black.withValues(alpha: 0.45)),
          ),
        ),
        Center(
          child: SingleChildScrollView(
            child: Container(
              width: 520,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
              decoration: BoxDecoration(
                color: Retro.shell,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Retro.shellDark, width: 2),
                boxShadow: const [
                  BoxShadow(color: Colors.black54, blurRadius: 24),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('PHOCON', style: Retro.label(13)),
                      const Spacer(),
                      GestureDetector(
                        key: const Key('close'),
                        onTap: onClose,
                        child: const Icon(
                          Icons.close,
                          size: 20,
                          color: Retro.inkFaint,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: _Field(
                          fieldKey: const Key('host'),
                          controller: host,
                          enabled: editable,
                          label: 'PC ADDRESS',
                          hint: '192.168.1.42',
                          keyboard: TextInputType.url,
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 72,
                        child: _Field(
                          fieldKey: const Key('port'),
                          controller: port,
                          enabled: editable,
                          label: 'PORT',
                          keyboard: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 96,
                        child: _Field(
                          fieldKey: const Key('code'),
                          controller: code,
                          enabled: editable,
                          label: 'CODE',
                          hint: '123456',
                          keyboard: TextInputType.number,
                          maxLength: 6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          error ?? '',
                          key: const Key('error'),
                          style: Retro.label(
                            9,
                          ).copyWith(color: Retro.redDark, letterSpacing: 0.2),
                          maxLines: 2,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _PanelButton(
                        buttonKey: const Key('connect'),
                        label: editable ? 'CONNECT' : 'DISCONNECT',
                        onTap: status == ConnectionStatus.connecting
                            ? null
                            : onConnect,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.controller,
    required this.enabled,
    required this.label,
    required this.keyboard,
    this.hint,
    this.maxLength,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final bool enabled;
  final String label;
  final String? hint;
  final TextInputType keyboard;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Retro.label(8.5, color: Retro.inkFaint)),
        const SizedBox(height: 3),
        Container(
          decoration: BoxDecoration(
            color: enabled ? Retro.shellLight : Retro.shellDark,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Retro.shellDeep, width: 1.2),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: TextField(
            key: fieldKey,
            controller: controller,
            enabled: enabled,
            keyboardType: keyboard,
            maxLength: maxLength,
            style: const TextStyle(
              color: Retro.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            cursorColor: Retro.red,
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              counterText: '',
              hintText: hint,
              hintStyle: const TextStyle(color: Retro.inkFaint, fontSize: 14),
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
      ],
    );
  }
}

class _PanelButton extends StatelessWidget {
  const _PanelButton({required this.buttonKey, required this.label, this.onTap});

  final Key buttonKey;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      key: buttonKey,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: enabled ? Retro.red : Retro.shellDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Retro.redDark, width: 1.5),
          boxShadow: enabled ? Retro.raised(4) : null,
        ),
        child: Text(label, style: Retro.label(11, color: Retro.cream)),
      ),
    );
  }
}
