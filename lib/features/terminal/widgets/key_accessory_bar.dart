import 'package:flutter/material.dart';

import '../../../domain/models/terminal_key.dart';

/// A phone has no Ctrl, Esc, Tab or arrow keys, so without this bar you cannot
/// send Ctrl-C, exit htop or vim, tab-complete, or reach shell history.
///
/// Routes through `TerminalSession.sendKey` -> `Terminal.keyInput`, which encodes
/// against the emulator's live modes. Hand-rolled escape bytes would be wrong:
/// under DECCKM application-cursor mode (which vim and less enable) up-arrow is
/// `ESC O A`, not `ESC [ A`.
class KeyAccessoryBar extends StatefulWidget {
  const KeyAccessoryBar({super.key, required this.onKey});

  final void Function(TerminalKeyCode key, {bool ctrl}) onKey;

  @override
  State<KeyAccessoryBar> createState() => _KeyAccessoryBarState();
}

class _KeyAccessoryBarState extends State<KeyAccessoryBar> {
  bool _ctrlSticky = false;

  void _send(TerminalKeyCode key) {
    widget.onKey(key, ctrl: _ctrlSticky);
    if (_ctrlSticky) setState(() => _ctrlSticky = false);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          children: [
            _Chip(
              label: 'Ctrl',
              selected: _ctrlSticky,
              onTap: () => setState(() => _ctrlSticky = !_ctrlSticky),
            ),
            _Chip(label: 'Esc', onTap: () => _send(TerminalKeyCode.escape)),
            _Chip(label: 'Tab', onTap: () => _send(TerminalKeyCode.tab)),
            _Chip(label: '←', onTap: () => _send(TerminalKeyCode.arrowLeft)),
            _Chip(label: '↓', onTap: () => _send(TerminalKeyCode.arrowDown)),
            _Chip(label: '↑', onTap: () => _send(TerminalKeyCode.arrowUp)),
            _Chip(label: '→', onTap: () => _send(TerminalKeyCode.arrowRight)),
            _Chip(label: '^C', onTap: () {
              widget.onKey(TerminalKeyCode.keyC, ctrl: true);
            }),
            _Chip(label: '^D', onTap: () {
              widget.onKey(TerminalKeyCode.keyD, ctrl: true);
            }),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap, this.selected = false});

  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? scheme.primary : scheme.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: scheme.outlineVariant),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              color: selected ? scheme.onPrimary : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
