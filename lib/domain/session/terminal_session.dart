import '../models/ssh_signal.dart';
import '../models/terminal_geometry.dart';
import '../models/terminal_key.dart';
import '../ports/terminal_port.dart';
import 'terminal_session_state.dart';

/// The one well-named place where "SSH stdout -> terminal" and "terminal input
/// -> SSH stdin" is wired. Deliberately NOT a widget's initState.
abstract interface class TerminalSession {
  String get sessionId;
  String get serverId;
  TerminalSessionState get state;
  Stream<TerminalSessionState> get states; // broadcast

  Future<void> start();

  /// Rebinds this session's I/O to a NEW terminal port, disposing the old one.
  ///
  /// Needed because a session outlives its route: when the user backs out and
  /// reopens the screen, a fresh [TerminalPort] is created and the session must
  /// be re-wired to it, or output keeps flowing into the orphaned old emulator
  /// while the visible one stays blank.
  Future<void> reattach(TerminalPort terminal);

  /// Raw text, no newline appended. Routes to non-bracketed input.
  Future<void> sendText(String text);

  /// Appends '\n'. Routes to non-bracketed input, so the newline is delivered as
  /// an actual Enter rather than literal text.
  Future<void> sendCommand(String command);

  /// A genuine clipboard paste — the only path that may use bracketed paste.
  Future<void> pasteText(String text);

  Future<void> sendSignal(SshSignal signal);

  void sendKey(TerminalKeyCode key,
      {bool ctrl = false, bool alt = false, bool shift = false});

  /// Fire-and-forget: the session COALESCES a burst of resizes into at most one
  /// wire request per debounce window, so returning a Future would lie about
  /// which call the completion belonged to.
  void resize(TerminalGeometry geometry);

  Future<void> close();

  /// Idempotent. MUST NOT throw. Riverpod's `ref.onDispose` does not await this,
  /// so a throw here becomes an unhandled async error with no useful stack.
  Future<void> dispose();
}
