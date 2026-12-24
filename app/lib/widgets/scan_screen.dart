// Milestone 14: point the camera at the receiver's QR code.
//
// The receiver prints a QR code holding everything the phone needs. This
// screen reads it and hands back a PairingLink, so the three fields fill
// themselves instead of being typed on a phone keyboard by someone who is
// reading them off a monitor across the room.

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../pairing_link.dart';
import '../retro.dart';

/// Opens the scanner and returns the link that was read, or null if the user
/// backed out or the camera was refused.
Future<PairingLink?> scanPairingCode(BuildContext context) {
  return Navigator.of(context).push<PairingLink>(
    MaterialPageRoute(builder: (_) => const ScanScreen(), fullscreenDialog: true),
  );
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  // One camera, started with the screen and stopped with it. Only QR codes
  // are decoded: every other symbology is wasted work on every frame.
  final MobileScannerController _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _done = false; // the camera keeps firing after the first good read
  String? _trouble;

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final text = barcode.rawValue;
      if (text == null) continue;
      final link = parsePairingLink(text);
      if (link != null) {
        _done = true;
        Navigator.of(context).pop(link);
        return;
      }
    }
    // Something was read, but it was not ours. Say so rather than appearing
    // to ignore a code the user is holding up to the lens.
    if (mounted && _trouble == null) {
      setState(() => _trouble = 'That is not a Phocon code.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Retro.charcoalDeep,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            key: const Key('camera'),
            controller: _camera,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _Message(
              text: switch (error.errorCode) {
                MobileScannerErrorCode.permissionDenied =>
                  'Phocon needs the camera to read the code.\n'
                      'Allow it in Settings, or type the details instead.',
                _ => 'The camera is unavailable. Type the details instead.',
              },
            ),
          ),
          const _Reticle(),
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Center(
              child: _Message(
                key: const Key('hint'),
                text: _trouble ?? 'Point at the QR code in the PC terminal',
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: IconButton(
                key: const Key('close-scanner'),
                icon: const Icon(Icons.close, color: Retro.cream, size: 28),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A square to aim with: a QR code fills it when it is close enough to read.
class _Reticle extends StatelessWidget {
  const _Reticle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: LayoutBuilder(
        builder: (context, box) {
          final side = box.biggest.shortestSide * 0.62;
          return Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              border: Border.all(color: Retro.red, width: 3),
              borderRadius: BorderRadius.circular(side * 0.06),
            ),
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Retro.charcoalDeep.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Retro.label(13, color: Retro.cream),
        ),
      ),
    );
  }
}
