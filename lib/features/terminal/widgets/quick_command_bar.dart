import 'package:flutter/material.dart';

import '../../../domain/models/quick_command.dart';
import '../commands/quick_commands.dart';
import 'chip_bar.dart';
import 'confirm_command_dialog.dart';

/// One-tap preset commands (plan.md 5.3), with destructive ones gated behind a
/// confirmation (plan.md 5.4).
///
/// Layout comes from [ChipBar], which wraps rather than scrolls — see the note
/// there for why a horizontally scrolling bar was the wrong shape on a phone.
///
/// Execution goes through `TerminalSession.sendCommand`, which routes to
/// NON-bracketed input. Do not "optimise" this to `pasteText`: under bash 5.1+
/// bracketed paste the trailing newline arrives as literal text, so the command
/// lands on the prompt and never runs (docs/android-risks.md B4).
class QuickCommandBar extends StatelessWidget {
  const QuickCommandBar({
    super.key,
    required this.onRun,
    this.commands = kQuickCommands,
  });

  /// Receives the command string, already confirmed if it needed to be.
  final void Function(String command) onRun;

  final List<QuickCommand> commands;

  Future<void> _tap(BuildContext context, QuickCommand cmd) async {
    if (cmd.destructive && !await confirmCommand(context, cmd)) return;
    onRun(cmd.command);
  }

  @override
  Widget build(BuildContext context) {
    return ChipBar(
      builder: (metrics) => [
        for (final cmd in commands)
          BarChip(
            label: cmd.label,
            metrics: metrics,
            danger: cmd.destructive,
            icon: cmd.destructive ? Icons.warning_amber_rounded : null,
            onTap: () => _tap(context, cmd),
          ),
      ],
    );
  }
}
