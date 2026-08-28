import 'package:flutter/material.dart';

import '../../../domain/models/quick_command.dart';

/// Fail-closed confirmation for a destructive preset.
///
/// Deliberately the same shape as `TerminalScreen._confirmHostKey`:
/// `barrierDismissible: false` plus a `?? false` default, so a dismissed or
/// backgrounded dialog resolves to "no" rather than to null-flavoured "maybe".
/// One pattern for both, not two.
///
/// Shows the exact command text — the label is an abbreviation, and the user is
/// authorising the string that actually reaches the shell.
Future<bool> confirmCommand(BuildContext context, QuickCommand cmd) async {
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text('Run "${cmd.label}"?'),
          content: SelectableText(
            'This will run:\n\n${cmd.command}\n\n'
            'It is destructive and may end this session.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Run')),
          ],
        ),
      ) ??
      false;
}
