// Milestone 14: moving the controls around.
//
// Edit mode wraps every control in one of these. A finger drags it; two
// fingers resize it. The control underneath is held inert while that
// happens — a drag across the D-pad must not walk the character.

import 'package:flutter/material.dart';

import '../layout.dart';
import '../retro.dart';

/// One control, picked up and put down.
class EditableControl extends StatefulWidget {
  const EditableControl({
    super.key,
    required this.id,
    required this.placement,
    required this.area,
    required this.onChanged,
    required this.child,
  });

  final ControlId id;
  final ControlPlacement placement;

  /// The box the control is being placed in, in pixels. Needed because
  /// Alignment is a fraction of the room left over once the child has been
  /// measured, so pixels only become alignment once both are known.
  final Size area;

  final ValueChanged<ControlPlacement> onChanged;
  final Widget child;

  @override
  State<EditableControl> createState() => _EditableControlState();
}

class _EditableControlState extends State<EditableControl> {
  // Scale arrives as a multiple of where the gesture began, so the size it
  // started from has to be remembered for the length of the pinch.
  double _scaleAtStart = 1.0;
  bool _busy = false;

  void _onStart(ScaleStartDetails _) {
    _scaleAtStart = widget.placement.scale;
    setState(() => _busy = true);
  }

  void _onUpdate(ScaleUpdateDetails details) {
    final size = context.size;
    if (size == null) return;
    // Align leaves (area - child) of travel, and spends it over the two
    // units from -1 to 1. Anything narrower than its child cannot move.
    final room = Size(
      widget.area.width - size.width,
      widget.area.height - size.height,
    );
    var moved = widget.placement;
    if (room.width > 0 && room.height > 0) {
      moved = moved.movedBy(
        2 * details.focalPointDelta.dx / room.width,
        2 * details.focalPointDelta.dy / room.height,
      );
    }
    if (details.scale != 1.0) {
      moved = moved.scaledTo(_scaleAtStart * details.scale);
    }
    if (moved != widget.placement) widget.onChanged(moved);
  }

  void _onEnd(ScaleEndDetails _) => setState(() => _busy = false);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: Key('edit-${widget.id.name}'),
      onScaleStart: _onStart,
      onScaleUpdate: _onUpdate,
      onScaleEnd: _onEnd,
      child: Container(
        decoration: BoxDecoration(
          color: Retro.red.withValues(alpha: _busy ? 0.16 : 0.07),
          border: Border.all(
            color: _busy ? Retro.red : Retro.redDark.withValues(alpha: 0.55),
            width: 2,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Inert: the gesture above owns every touch while editing.
            IgnorePointer(child: widget.child),
            Positioned(
              top: -7,
              left: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                color: Retro.red,
                child: Text(
                  widget.id.label,
                  style: Retro.label(7, color: Retro.cream),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The bar across the top of edit mode: what to do, and the way out.
///
/// The top, not the bottom: the D-pad and the right stick live along the
/// bottom edge, and a bar over them would cover the controls most likely to
/// be dragged there. The status pill is hidden while editing, which leaves
/// this strip empty.
class LayoutEditorBar extends StatelessWidget {
  const LayoutEditorBar({
    super.key,
    required this.onReset,
    required this.onDone,
    required this.isDefault,
    required this.profileName,
  });

  final VoidCallback onReset;
  final VoidCallback onDone;

  /// Nothing has been moved yet, so there is nothing to reset.
  final bool isDefault;

  /// Which layout is being arranged. With several saved, the bar is the
  /// only thing on screen that says which one these outlines belong to.
  final String profileName;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: const Alignment(0, -0.97),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: Retro.charcoalDeep.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              profileName.toUpperCase(),
              key: const Key('editing-profile'),
              style: Retro.label(10, color: Retro.red),
            ),
            const SizedBox(width: 12),
            Text(
              'DRAG TO MOVE · PINCH TO RESIZE',
              style: Retro.label(9, color: Retro.cream.withValues(alpha: 0.75)),
            ),
            const SizedBox(width: 16),
            _BarButton(
              buttonKey: const Key('reset-layout'),
              label: 'RESET',
              onTap: isDefault ? null : onReset,
            ),
            const SizedBox(width: 8),
            _BarButton(
              buttonKey: const Key('done-layout'),
              label: 'DONE',
              tone: Retro.red,
              onTap: onDone,
            ),
          ],
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.buttonKey,
    required this.label,
    this.onTap,
    this.tone = Retro.charcoalLight,
  });

  final Key buttonKey;
  final String label;
  final VoidCallback? onTap;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return GestureDetector(
      key: buttonKey,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: enabled ? tone : Retro.charcoalLight.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: Retro.label(
            9,
            color: enabled ? Retro.cream : Retro.cream.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}
