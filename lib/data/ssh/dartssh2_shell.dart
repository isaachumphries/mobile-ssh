import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../../domain/models/ssh_signal.dart';
import '../../domain/models/terminal_geometry.dart';
import '../../domain/ports/ssh_shell.dart';

final class Dartssh2Shell implements SshShell {
  Dartssh2Shell(this._session);

  final SSHSession _session;

  @override
  Stream<Uint8List> get stdout => _session.stdout;

  @override
  Stream<Uint8List> get stderr => _session.stderr;

  @override
  Future<void> write(Uint8List data) async => _session.stdin.add(data);

  @override
  Future<void> resize(TerminalGeometry g) async => _session.resizeTerminal(
        g.columns,
        g.rows,
        g.pixelWidth,
        g.pixelHeight,
      );

  @override
  Future<void> sendSignal(SshSignal signal) async {
    _session.kill(switch (signal) {
      SshSignal.intr => SSHSignal.INT,
      SshSignal.quit => SSHSignal.QUIT,
      SshSignal.term => SSHSignal.TERM,
      SshSignal.hup => SSHSignal.HUP,
      SshSignal.kill => SSHSignal.KILL,
    });
  }

  @override
  int? get exitCode => _session.exitCode;

  @override
  Future<int?> waitExitCode() async {
    await _session.done;
    return _session.exitCode;
  }

  @override
  Future<void> get done => _session.done;

  @override
  Future<void> close() async {
    // SSHSession.close() is void; completion is observable only via `done`. On a
    // wedged socket `done` may never complete, so bound the wait — otherwise
    // dispose() hangs and the app freezes when the user hits back.
    _session.close();
    await _session.done.timeout(
      const Duration(seconds: 2),
      onTimeout: () {},
    );
  }
}
