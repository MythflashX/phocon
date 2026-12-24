import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connection.dart';
import 'layout.dart';
import 'profiles.dart';
import 'protocol.dart';
import 'retro.dart';
import 'widgets/analog_stick.dart';
import 'widgets/connection_panel.dart';
import 'widgets/dpad.dart';
import 'widgets/face_buttons.dart';
import 'widgets/layout_editor.dart';
import 'widgets/menu_buttons.dart';
import 'widgets/profile_menu.dart';
import 'widgets/scan_screen.dart';
import 'widgets/shoulder_buttons.dart';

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
        brightness: Brightness.light,
        colorSchemeSeed: Retro.red,
        scaffoldBackgroundColor: Retro.shell,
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

  /// The connection panel is a guest, not a fixture: it shows itself when
  /// there is nothing to connect to and when something goes wrong, and gets
  /// out of the way as soon as the phone is connected.
  bool _panelOpen = false;
  ConnectionStatus _lastStatus = ConnectionStatus.disconnected;

  @override
  void initState() {
    super.initState();
    // Leaving the app releases the controller; coming back reconnects.
    _lifecycle = AppLifecycleListener(
      onHide: _connection.suspend,
      onShow: _connection.resume,
    );
    _connection.addListener(_followConnection);
    _loadLastAddress();
    _loadLayout();
  }

  /// Opens the panel when the player needs it, closes it when they do not.
  void _followConnection() {
    final status = _connection.status;
    final failed =
        status == ConnectionStatus.disconnected && _connection.error != null;
    final justConnected =
        status == ConnectionStatus.connected &&
        _lastStatus != ConnectionStatus.connected;
    _lastStatus = status;
    if (failed && !_panelOpen) {
      setState(() => _panelOpen = true);
    } else if (justConnected && _panelOpen) {
      setState(() => _panelOpen = false);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _connection.removeListener(_followConnection);
    _connection.dispose();
    _host.dispose();
    _port.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Every saved arrangement, and which one is in use. Loaded once at
  /// startup; saved whenever a gesture ends, so a layout survives the app
  /// being killed mid-fiddle.
  LayoutProfiles _profiles = LayoutProfiles.initial;
  bool _editing = false;

  PadLayout get _layout => _profiles.layout;

  Future<void> _loadLayout() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = LayoutProfiles.decode(
      prefs.getString('profiles'),
      // Milestone 14 kept one layout under its own key. Read it once so
      // an arrangement made then is not lost by updating the app.
      legacy: prefs.getString('layout'),
    );
    if (mounted) setState(() => _profiles = saved);
  }

  Future<void> _saveProfiles(LayoutProfiles profiles) async {
    setState(() => _profiles = profiles);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profiles', profiles.encode());
  }

  Future<void> _saveLayout(PadLayout layout) =>
      _saveProfiles(_profiles.replacing(layout));

  /// Makes a new layout, starting from the one on screen: tweaking the
  /// arrangement you have beats rebuilding it from the defaults.
  Future<void> _newProfile() async {
    final name = await askForLayoutName(
      context,
      title: 'NEW LAYOUT',
      taken: _profiles.names,
    );
    if (name == null) return;
    await _saveProfiles(_profiles.added(name, _layout));
    // Straight into the editor with the panel out of the way: a layout is
    // made in order to rearrange it.
    if (mounted) {
      setState(() {
        _panelOpen = false;
        _editing = true;
      });
    }
  }

  Future<void> _renameProfile() async {
    final name = await askForLayoutName(
      context,
      title: 'RENAME LAYOUT',
      taken: _profiles.names,
      initial: _profiles.active,
      self: _profiles.active,
    );
    if (name == null) return;
    await _saveProfiles(_profiles.renamedActive(name));
  }

  Future<void> _deleteProfile() async {
    if (!_profiles.canDelete) return;
    final sure = await confirmDeleteLayout(context, _profiles.active);
    if (!sure) return;
    await _saveProfiles(_profiles.removedActive());
  }

  Future<void> _loadLastAddress() async {
    final prefs = await SharedPreferences.getInstance();
    _host.text = prefs.getString('host') ?? '';
    _port.text = '${prefs.getInt('port') ?? defaultPort}';
    // The code is remembered too: the receiver keeps the same one across
    // restarts, so it is typed once and not again.
    _code.text = prefs.getString('code') ?? '';
    // Nothing saved yet: this is a first run, so ask for the address.
    if (mounted && _host.text.isEmpty) setState(() => _panelOpen = true);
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

  /// Reads the receiver's QR code into the three fields, then connects.
  ///
  /// Scanning is a way of filling the form, so what it fills stays visible
  /// and editable: if the camera reads a code from an old session, the user
  /// can see that and fix it rather than wonder why nothing answers.
  Future<void> _scan() async {
    final link = await scanPairingCode(context);
    if (link == null || !mounted) return;
    setState(() {
      _host.text = link.host;
      _port.text = '${link.port}';
      _code.text = link.code;
    });
    await _toggleConnection();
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
      body: ListenableBuilder(
        listenable: _connection,
        builder: (context, _) => Stack(
          children: [
            // The shell is moulded, not printed: lighter down the middle,
            // where a real one catches the light. It runs edge to edge, under
            // the camera cut-out as well, so the phone looks like one piece
            // of plastic.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.2),
                    radius: 1.1,
                    colors: [Retro.shellLight, Retro.shell, Retro.shellDark],
                    stops: [0, 0.55, 1.4],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Stack(
                children: [
                  Positioned.fill(child: _controls()),
                  // The pill floats over the shell, above the menu buttons.
                  if (!_editing)
                    Align(
                      alignment: const Alignment(0, -0.97),
                      child: ConnectionPill(
                        key: const Key('connection-pill'),
                        status: _connection.status,
                        host: _host.text,
                        player: _connection.player,
                        onTap: () => setState(() => _panelOpen = true),
                      ),
                    ),
                ],
              ),
            ),
            if (_editing)
              LayoutEditorBar(
                profileName: _profiles.active,
                isDefault: _layout.isDefault,
                onReset: () => _saveLayout(PadLayout.defaults),
                onDone: () => setState(() => _editing = false),
              ),
            // Outside the safe area on purpose: the panel dims the whole
            // screen, cut-out band included.
            if (_panelOpen)
              ConnectionPanel(
                host: _host,
                port: _port,
                code: _code,
                status: _connection.status,
                error: _connection.error,
                onConnect: _toggleConnection,
                onScan: _scan,
                profiles: ProfileMenu(
                  names: _profiles.names,
                  active: _profiles.active,
                  canDelete: _profiles.canDelete,
                  onSwitch: (name) => _saveProfiles(_profiles.switchedTo(name)),
                  onNew: _newProfile,
                  onRename: _renameProfile,
                  onDelete: _deleteProfile,
                ),
                onEditLayout: () => setState(() {
                  _panelOpen = false;
                  _editing = true;
                }),
                onClose: () => setState(() => _panelOpen = false),
              ),
          ],
        ),
      ),
    );
  }

  /// The controller itself: four clusters, staggered the way a real pad puts
  /// them, so the thumbs reach the sticks without covering the D-pad or the
  /// face buttons.
  ///
  /// Left stick high on the left, D-pad low and inboard of it; face buttons
  /// high on the right, right stick low and inboard. Everything is measured
  /// from one unit so the whole pad scales with the screen instead of
  /// drifting apart on a tablet.
  /// Padding between the controls and the edge of the screen. Also the
  /// reference the editor converts drag pixels against, so it lives in one
  /// place rather than being written twice.
  static const EdgeInsets _inset = EdgeInsets.fromLTRB(18, 6, 18, 12);

  Widget _controls() {
    return LayoutBuilder(
      builder: (context, box) {
        final cluster = math.min(box.maxHeight * 0.46, box.maxWidth * 0.21);
        final area = Size(
          box.maxWidth - _inset.horizontal,
          box.maxHeight - _inset.vertical,
        );

        /// Builds one control at the size its placement asks for, and puts
        /// it where the layout says. In edit mode it is wrapped instead of
        /// being connected to anything.
        Widget place(ControlId id, Widget Function(double size) build) {
          final placement = _layout[id];
          final child = build(cluster * id.baseSize * placement.scale);
          return Align(
            alignment: Alignment(placement.x, placement.y),
            child: _editing
                ? EditableControl(
                    id: id,
                    placement: placement,
                    area: area,
                    onChanged: (moved) => _saveLayout(_layout.with_(id, moved)),
                    child: child,
                  )
                : child,
          );
        }

        return Padding(
          padding: _inset,
          child: Stack(
            children: [
              place(
                ControlId.shoulderLeft,
                (size) =>
                    ShoulderButtons(side: 'l', size: size, onChanged: _send),
              ),
              place(
                ControlId.shoulderRight,
                (size) =>
                    ShoulderButtons(side: 'r', size: size, onChanged: _send),
              ),
              place(
                ControlId.stickLeft,
                (size) => AnalogStick(
                  size: size,
                  label: 'L',
                  onChanged: (x, y) => _sendStick('left', x, y),
                ),
              ),
              place(
                ControlId.faceButtons,
                (size) => FaceButtons(size: size, onChanged: _send),
              ),
              place(
                ControlId.dpad,
                (size) => DPad(size: size, onChanged: _send),
              ),
              place(
                ControlId.stickRight,
                (size) => AnalogStick(
                  size: size,
                  label: 'R',
                  onChanged: (x, y) => _sendStick('right', x, y),
                ),
              ),
              place(
                ControlId.menu,
                (size) => MenuButtons(size: size, onChanged: _send),
              ),
              // The name, printed on the shell the way a pad carries its
              // maker's. Not placeable: it is decoration, and one more
              // outlined box in edit mode would only be in the way. It is
              // also dropped once the pad has been rearranged, because a
              // control moved over it looks like a mistake and the player
              // who moved it there did not ask for a logo under their thumb.
              if (!_editing && _layout.isDefault)
                Align(
                  alignment: const Alignment(0, -0.05),
                  child: Text(
                    'PHOCON',
                    style: Retro.label(
                      cluster * 0.1,
                      color: Retro.inkFaint.withValues(alpha: 0.55),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
