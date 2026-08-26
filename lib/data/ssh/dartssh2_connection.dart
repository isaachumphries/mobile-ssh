import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import '../../domain/models/ssh_failure.dart';
import '../../domain/models/terminal_geometry.dart';
import '../../domain/ports/ssh_connection.dart';
import '../../domain/ports/ssh_shell.dart';
import 'dartssh2_shell.dart';

final class Dartssh2Connection implements SshConnection {
  Dartssh2Connection({
    required this.connectionId,
    required this.serverId,
    required SSHClient client,
  }) : _client = client {
    _state = SshConnectionState(
        status: SshConnectionStatus.connected, at: DateTime.now());
    // Liveness is driven by the transport closing — NEVER by keepalive success,
    // because dartssh2 swallows keepalive ping errors.
    unawaited(_client.done.then((_) => _emit(SshConnectionStatus.disconnected))
        .catchError((Object _) =>
            _emit(SshConnectionStatus.failed, const ConnectionLost())));
  }

  @override
  final String connectionId;
  @override
  final String serverId;

  final SSHClient _client;
  final _states = StreamController<SshConnectionState>.broadcast();
  late SshConnectionState _state;

  void _emit(SshConnectionStatus status, [SshFailure? failure]) {
    _state = SshConnectionState(
        status: status, failure: failure, at: DateTime.now());
    if (!_states.isClosed) _states.add(_state);
  }

  @override
  SshConnectionState get state => _state;

  @override
  Stream<SshConnectionState> get states => _states.stream;

  @override
  bool get isClosed => _client.isClosed;

  @override
  Future<SshShell> startShell({
    TerminalGeometry geometry = const TerminalGeometry(columns: 80, rows: 24),
    String terminalType = 'xterm-256color',
    Map<String, String> environment = const {},
  }) async {
    try {
      final session = await _client.shell(
        pty: SSHPtyConfig(
          type: terminalType,
          width: geometry.columns,
          height: geometry.rows,
          pixelWidth: geometry.pixelWidth,
          pixelHeight: geometry.pixelHeight,
        ),
        environment: environment.isEmpty ? null : environment,
      );
      return Dartssh2Shell(session);
    } on SSHChannelOpenError catch (e) {
      throw ShellOpenFailed('$e');
    } on SSHChannelRequestError catch (e) {
      throw ShellOpenFailed('$e');
    }
  }

  @override
  Future<SshExecResult> exec(String command, {Duration? timeout}) async {
    final session = await _client.execute(command);
    final out = StringBuffer();
    final err = StringBuffer();
    // The timeout must actually be applied: a health check against a hung server
    // would otherwise wait on these streams forever and wedge the poller.
    Future<void> drain() async {
      await Future.wait([
        session.stdout
            .cast<List<int>>()
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(out.write),
        session.stderr
            .cast<List<int>>()
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(err.write),
      ]);
      await session.done;
    }

    try {
      await (timeout == null ? drain() : drain().timeout(timeout));
    } on TimeoutException {
      session.close();
      rethrow;
    }
    return SshExecResult(
      exitCode: session.exitCode,
      exitSignal: session.exitSignal?.signalName,
      stdout: out.toString(),
      stderr: err.toString(),
    );
  }

  @override
  Future<void> ping({Duration timeout = const Duration(seconds: 5)}) =>
      _client.ping().timeout(timeout);

  @override
  Future<void> disconnect() async {
    _emit(SshConnectionStatus.disconnecting);
    await _client.close();
  }

  @override
  Future<void> dispose() async {
    try {
      await _client.close();
    } catch (_) {}
    if (!_states.isClosed) await _states.close();
  }
}
