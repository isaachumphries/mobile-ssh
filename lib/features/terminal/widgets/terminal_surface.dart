import 'package:flutter/material.dart';
import 'package:xterm2/xterm.dart';

import '../../../data/terminal/xterm2_terminal_adapter.dart';

/// The only widget that touches `TerminalView`. Swapping the terminal renderer
/// means rewriting this file and the adapter, and nothing else.
class TerminalSurface extends StatelessWidget {
  const TerminalSurface({super.key, required this.adapter, this.focusNode});

  final Xterm2TerminalAdapter adapter;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return TerminalView(
      adapter.terminal,
      focusNode: focusNode,
      autofocus: true,
      // Gboard and many Android IMEs do not emit a hardware delete event, so
      // without this backspace silently does nothing while typing works. The
      // package's own docs call it "preferred on mobile platforms".
      deleteDetection: true,
      // keyboardType is deliberately left at xterm2's TextInputType.emailAddress
      // default: that is a hack to suppress autocorrect and the suggestion bar,
      // not a bug to "fix" to TextInputType.text.
      backgroundOpacity: 1,
      padding: const EdgeInsets.all(4),
    );
  }
}
