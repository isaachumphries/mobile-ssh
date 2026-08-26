import '../models/server_profile.dart';
import '../ports/ssh_connection.dart';
import '../ports/ssh_connector.dart';
import '../ports/terminal_port.dart';
import 'default_terminal_session.dart';
import 'terminal_session.dart';

/// Owns session lifetime above the route.
///
/// Disposal is explicit ([release]) rather than a navigation side effect, which
/// is what the multi-server dashboard and health polling both require.
final class SessionRegistry {
  SessionRegistry({required SshConnector connector}) : _connector = connector;

  final SshConnector _connector;
  final _sessions = <String, TerminalSession>{};
  final _connections = <String, SshConnection>{};

  TerminalSession? sessionFor(String serverId) => _sessions[serverId];

  /// Idempotent: returns the live session for [profile] if one exists, rebinding
  /// it to [terminal] first.
  ///
  /// The rebind matters because a session outlives its route (R1). Backing out of
  /// the terminal screen and reopening it builds a NEW terminal port; without the
  /// reattach the session would keep writing into the orphaned old emulator while
  /// the visible one stayed blank and its keystrokes went nowhere.
  Future<TerminalSession> acquire(
    ServerProfile profile, {
    required TerminalPort terminal,
    required Future<bool> Function(String hostPort, String fingerprint)
        onFirstSeenHostKey,
  }) async {
    final existing = _sessions[profile.id];
    if (existing != null) {
      await existing.reattach(terminal);
      return existing;
    }

    final connection = await _connector.connect(
      profile,
      onFirstSeenHostKey: onFirstSeenHostKey,
    );
    final shell = await connection.startShell(
      geometry: terminal.geometry,
      terminalType: profile.terminalType,
      environment: profile.environment,
    );
    final session = DefaultTerminalSession(
      sessionId: connection.connectionId,
      serverId: profile.id,
      shell: shell,
      terminal: terminal,
    );
    await session.start();
    _sessions[profile.id] = session;
    _connections[profile.id] = connection;
    return session;
  }

  Future<void> release(String serverId) async {
    await _sessions.remove(serverId)?.dispose();
    await _connections.remove(serverId)?.dispose();
  }

  Future<void> disposeAll() async {
    for (final id in _sessions.keys.toList()) {
      await release(id);
    }
  }
}
