import 'package:flutter/material.dart';

import '../../../domain/models/terminal_key.dart';
import 'chip_bar.dart';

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
    return ChipBar(
      builder: (metrics) => [
        BarChip(
          label: 'Ctrl',
          metrics: metrics,
          selected: _ctrlSticky,
          onTap: () => setState(() => _ctrlSticky = !_ctrlSticky),
        ),
        BarChip(
            label: 'Esc',
            metrics: metrics,
            onTap: () => _send(TerminalKeyCode.escape)),
        BarChip(
            label: 'Tab',
            metrics: metrics,
            onTap: () => _send(TerminalKeyCode.tab)),
        BarChip(
            label: '←',
            metrics: metrics,
            onTap: () => _send(TerminalKeyCode.arrowLeft)),
        BarChip(
            label: '↓',
            metrics: metrics,
            onTap: () => _send(TerminalKeyCode.arrowDown)),
        BarChip(
            label: '↑',
            metrics: metrics,
            onTap: () => _send(TerminalKeyCode.arrowUp)),
        BarChip(
            label: '→',
            metrics: metrics,
            onTap: () => _send(TerminalKeyCode.arrowRight)),
        BarChip(
            label: '^C',
            metrics: metrics,
            onTap: () => widget.onKey(TerminalKeyCode.keyC, ctrl: true)),
        BarChip(
            label: '^D',
            metrics: metrics,
            onTap: () => widget.onKey(TerminalKeyCode.keyD, ctrl: true)),
      ],
    );
  }
}
