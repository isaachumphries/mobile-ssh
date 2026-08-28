/// A one-tap preset command.
///
/// Lives in domain/ because [destructive] is a *policy* fact about the command,
/// not a UI concern: the widget layer decides how to ask for confirmation, but
/// it must not be the thing that decides which commands need it. Putting the
/// flag here means a future non-UI caller (a scheduled health check, say)
/// inherits the same classification instead of re-deriving it.
final class QuickCommand {
  const QuickCommand({
    required this.label,
    required this.command,
    this.destructive = false,
  });

  /// Shown on the chip. Short — the bar scrolls horizontally on a phone.
  final String label;

  /// Sent verbatim via `TerminalSession.sendCommand`, which appends the newline.
  /// Do NOT include a trailing '\n' here or the command runs twice.
  final String command;

  /// Gates a confirmation dialog. See docs/backlog.md item 9.
  final bool destructive;
}
