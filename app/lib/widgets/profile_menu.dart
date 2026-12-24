// Milestone 15: picking, naming and deleting layouts.

import 'package:flutter/material.dart';

import '../profiles.dart';
import '../retro.dart';

/// Sentinels for the menu entries that are not a profile name.
const String _newLayout = '\u0000new';
const String _renameLayout = '\u0000rename';
const String _deleteLayout = '\u0000delete';

/// The active layout's name, and everything that can be done to it.
class ProfileMenu extends StatelessWidget {
  const ProfileMenu({
    super.key,
    required this.names,
    required this.active,
    required this.canDelete,
    required this.onSwitch,
    required this.onNew,
    required this.onRename,
    required this.onDelete,
  });

  final List<String> names;
  final String active;
  final bool canDelete;
  final ValueChanged<String> onSwitch;
  final VoidCallback onNew;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  void _chose(String value) {
    switch (value) {
      case _newLayout:
        onNew();
      case _renameLayout:
        onRename();
      case _deleteLayout:
        onDelete();
      default:
        if (value != active) onSwitch(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: const Key('profile-menu'),
      tooltip: 'Choose a layout',
      onSelected: _chose,
      color: Retro.shellLight,
      itemBuilder: (context) => [
        for (final name in names)
          PopupMenuItem(
            value: name,
            height: 38,
            child: Row(
              children: [
                Icon(
                  name == active ? Icons.radio_button_checked : null,
                  size: 15,
                  color: Retro.red,
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(name, style: Retro.label(10))),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: _newLayout,
          height: 38,
          child: Text('NEW LAYOUT…', style: Retro.label(10)),
        ),
        PopupMenuItem(
          value: _renameLayout,
          height: 38,
          child: Text('RENAME…', style: Retro.label(10)),
        ),
        PopupMenuItem(
          value: _deleteLayout,
          height: 38,
          enabled: canDelete,
          child: Text(
            'DELETE',
            style: Retro.label(
              10,
              color: canDelete ? Retro.redDark : Retro.inkFaint,
            ),
          ),
        ),
      ],
      child: Container(
        key: const Key('profile-name'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Retro.cream,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: Retro.shellDark, width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(
                active,
                overflow: TextOverflow.ellipsis,
                style: Retro.label(10),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.expand_more, size: 16, color: Retro.inkFaint),
          ],
        ),
      ),
    );
  }
}

/// Asks for a layout name, refusing the ones that cannot be used.
///
/// Returns the trimmed name, or null if the player backed out. [self] is
/// the name being renamed, which is allowed to stay as it is.
Future<String?> askForLayoutName(
  BuildContext context, {
  required String title,
  required List<String> taken,
  String initial = '',
  String? self,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) =>
        _NameDialog(title: title, taken: taken, initial: initial, self: self),
  );
}

/// The naming dialog owns its controller rather than the function above
/// disposing one when the dialog's future completes: the dialog is still
/// animating out at that point and rebuilds once more, and a disposed
/// TextEditingController throws when it does.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.taken,
    required this.initial,
    required this.self,
  });

  final String title;
  final List<String> taken;
  final String initial;
  final String? self;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _field = TextEditingController(
    text: widget.initial,
  );
  String? _problem;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _submit() {
    final found = validateProfileName(
      _field.text,
      widget.taken,
      self: widget.self,
    );
    if (found != null) {
      setState(() => _problem = found);
      return;
    }
    Navigator.of(context).pop(_field.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    // Not an AlertDialog: the pad is landscape, and with the keyboard up
    // there is around 380 logical pixels of height left. A stacked title,
    // field and button row does not fit in that, and Flutter lays the
    // actions over the field rather than shrinking. Everything that can
    // share a line, shares a line.
    return Dialog(
      backgroundColor: Retro.shell,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: Retro.label(11)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('layout-name'),
                    controller: _field,
                    autofocus: true,
                    maxLength: maxProfileNameLength,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    style: Retro.label(12),
                    decoration: InputDecoration(
                      hintText: 'Street Fighter',
                      // The counter costs a line of height that landscape
                      // does not have, and maxLength still applies.
                      counterText: '',
                      errorText: _problem,
                      isDense: true,
                      filled: true,
                      fillColor: Retro.cream,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TextButton(
                  key: const Key('name-cancel'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('CANCEL', style: Retro.label(10)),
                ),
                TextButton(
                  key: const Key('name-save'),
                  onPressed: _submit,
                  child: Text('SAVE', style: Retro.label(10, color: Retro.red)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Confirms deleting a layout. Deleting is one tap away in a menu and
/// cannot be undone, so it asks first.
Future<bool> confirmDeleteLayout(BuildContext context, String name) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Retro.shell,
      title: Text('DELETE "$name"?', style: Retro.label(12)),
      content: Text(
        'That arrangement is gone for good.',
        style: Retro.label(10, color: Retro.inkFaint),
      ),
      actions: [
        TextButton(
          key: const Key('delete-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('KEEP', style: Retro.label(10)),
        ),
        TextButton(
          key: const Key('delete-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('DELETE', style: Retro.label(10, color: Retro.redDark)),
        ),
      ],
    ),
  );
  return yes ?? false;
}
