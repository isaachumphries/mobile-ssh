import '../models/ssh_failure.dart';
import '../models/terminal_geometry.dart';
import 'ssh_shell.dart';

enum SshConnectionStatus {
  idle,
  resolvingCredentials,
  connecting,
  authenticating,
  connected,
  disconnecting,
  disconnected,
  failed,
}

final class SshConnectionState {
  const SshConnectionState({
    required this.status,
    this.failure,
    required this.at,
  });

  final SshConnectionStatus status;
  final SshFailure? failure;
  final DateTime at;
}

final class SshExecResult {
  /// exitCode is NULLABLE: dartssh2's `SSHSession.exitCode` is `int?` and is null
  /// when the remote process was killed by a signal, in which case [exitSignal]
  /// is set instead.
  const SshExecResult({
    this.exitCode,
    this.exitSignal,
    required this.stdout,
    required this.stderr,
  });

  final int? exitCode;
  final String? exitSignal;
  final String stdout;
  final String stderr;
}

abstract interface class SshConnection {
  String get connectionId;
  String get serverId;
  SshConnectionState get state;
  Stream<SshConnectionState> get states; // broadcast

  /// Geometry is DEFAULTED, not required: the session is constructed before the
  /// terminal view's first layout, so no caller can supply a true size yet. This
  /// mirrors dartssh2's own `SSHPtyConfig` 80x24 default, and the session issues
  /// a corrective resize immediately after wiring up.
  Future<SshShell> startShell({
    TerminalGeometry geometry = const TerminalGeometry(columns: 80, rows: 24),
    String terminalType = 'xterm-256color',
    Map<String, String> environment = const {},
  });

  /// Declared for later health polling. Not implemented in the vertical slice.
  Future<SshExecResult> exec(String command, {Duration? timeout});

  bool get isClosed;

  /// Explicit liveness probe. dartssh2's internal keepalive SWALLOWS ping errors,
  /// so a Doze-killed socket looks connected until the user's next keystroke
  /// fails. An awaited ping surfaces what the timer discarded.
  Future<void> ping({Duration timeout = const Duration(seconds: 5)});

  Future<void> disconnect();
  Future<void> dispose();
}
