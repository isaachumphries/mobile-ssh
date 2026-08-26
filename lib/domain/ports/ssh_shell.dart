import 'dart:typed_data';
import '../models/ssh_signal.dart';
import '../models/terminal_geometry.dart';

/// A live PTY shell channel. Deals in raw bytes; decoding is the session's job.
abstract interface class SshShell {
  Stream<Uint8List> get stdout;

  /// NOTE: dartssh2 documents stderr as "may be empty if remote is in PTY", so
  /// on the interactive shell path this legitimately never emits. It is real for
  /// `exec()`. Do not spend an hour debugging an empty stream.
  Stream<Uint8List> get stderr;

  Future<void> write(Uint8List data);
  Future<void> resize(TerminalGeometry geometry);
  Future<void> sendSignal(SshSignal signal);

  /// Sync and nullable, mirroring dartssh2's own `SSHSession.exitCode`.
  /// Meaningful once [done] completes. Null if killed by a signal.
  int? get exitCode;

  Future<int?> waitExitCode();
  Future<void> get done;

  /// Implementations must await the underlying close UNDER A TIMEOUT: a wedged
  /// socket must not freeze the back button.
  Future<void> close();
}
