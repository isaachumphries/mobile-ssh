import '../../../domain/models/quick_command.dart';

/// The catalog. Adding a preset is one const entry here — the bar maps over this
/// list and execution goes through the already-shipped
/// `TerminalSession.sendCommand`, so nothing else needs to change.
///
/// Seeded with the four checks named in plan.md, plus reboot as the destructive
/// case.
const kQuickCommands = <QuickCommand>[
  QuickCommand(label: 'df -h', command: 'df -h'),
  QuickCommand(label: 'uptime', command: 'uptime'),
  QuickCommand(label: 'docker ps', command: 'docker ps'),
  QuickCommand(label: 'free -h', command: 'free -h'),
  QuickCommand(
    label: 'reboot',
    command: 'sudo reboot',
    destructive: true,
  ),
];
