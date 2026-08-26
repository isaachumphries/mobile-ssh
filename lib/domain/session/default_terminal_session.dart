import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../models/ssh_failure.dart';
import '../models/ssh_signal.dart';
import '../models/terminal_geometry.dart';
import '../models/terminal_key.dart';
import '../ports/ssh_shell.dart';
import '../ports/terminal_port.dart';
import 'terminal_session.dart';
import 'terminal_session_state.dart';

/// Pure Dart. Depends only on the [SshShell] and [TerminalPort] interfaces, so
/// it is unit-testable against fakes with zero Flutter and zero network.
final class DefaultTerminalSession implements TerminalSession {
  DefaultTerminalSession({
    required this.sessionId,
    required this.serverId,
    required SshShell shell,
    required TerminalPort terminal,
    this.resizeDebounce = const Duration(milliseconds: 120),
  })  : _shell = shell,
        _terminal = terminal;

  @override
  final String sessionId;
  @override
  final String serverId;

  final SshShell _shell;
  TerminalPort _terminal;
  final Duration resizeDebounce;

  final _states = StreamController<TerminalSessionState>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];

  TerminalSessionState _state = const SessionStarting();
  Timer? _resizeTimer;
  TerminalGeometry? _pendingGeometry;
  TerminalGeometry? _lastSentGeometry;
  bool _disposed = false;

  @override
  TerminalSessionState get state => _state;

  @override
  Stream<TerminalSessionState> get states => _states.stream;

  void _emit(TerminalSessionState next) {
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }

  @override
  Future<void> reattach(TerminalPort terminal) async {
    if (_disposed) return;
    final old = _terminal;
    for (final s in _subs) {
      try {
        await s.cancel();
      } catch (_) {}
    }
    _subs.clear();
    _terminal = terminal;
    // Force the corrective resize to fire for the new port even if its geometry
    // happens to equal the last one we sent.
    _lastSentGeometry = null;
    _wire();
    if (!identical(old, terminal)) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  @override
  Future<void> start() async {
    _wire();
    unawaited(_shell.done.then((_) {
      if (!_disposed) _emit(SessionClosed(exitCode: _shell.exitCode));
    }).catchError((Object e) {
      if (!_disposed) _emit(SessionFailed(UnknownSshFailure('$e')));
    }));
    _emit(const SessionRunning());
  }

  void _wire() {
    // 1 + 2. Two SEPARATE decoder instances. Chunked-conversion state (a dangling
    // multi-byte lead byte) is per-instance, so sharing one across stdout and
    // stderr would corrupt boundaries exactly the way naive per-chunk decoding
    // does. `.transform` uses startChunkedConversion, which is what carries
    // partial state across TCP reads; `utf8.decode(chunk)` per event does not.
    // allowMalformed stops the first invalid byte from `cat /dev/urandom`
    // throwing a FormatException INTO the stream and killing the subscription.
    _subs.add(_shell.stdout
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(_terminal.write));
    _subs.add(_shell.stderr
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(_terminal.write));

    // 3. Terminal input -> SSH stdin.
    _subs.add(_terminal.onInput.listen((text) {
      _shell.write(Uint8List.fromList(utf8.encode(text)));
    }));

    // 4. View-driven resizes, coalesced.
    _subs.add(_terminal.onResize.listen(resize));

    // 5. The corrective resize. `Terminal.onResize` fires from inside
    // performLayout() on the FIRST layout pass — before the async connect has
    // resolved and before anyone is listening. Broadcast streams do not replay,
    // so that event is gone. Without this the remote PTY stays at 80x24 forever
    // while the phone renders ~45 columns.
    _sendResizeNow(_terminal.geometry);

  }

  @override
  void resize(TerminalGeometry geometry) {
    if (_disposed) return;
    _pendingGeometry = geometry;
    _resizeTimer?.cancel();
    _resizeTimer = Timer(resizeDebounce, () {
      final pending = _pendingGeometry;
      if (pending != null) _sendResizeNow(pending);
    });
  }

  void _sendResizeNow(TerminalGeometry geometry) {
    // Drop-if-identical. Depends on TerminalGeometry's value equality; without
    // it every layout pass is a distinct object and this never fires.
    if (geometry == _lastSentGeometry) return;
    _lastSentGeometry = geometry;
    unawaited(_shell.resize(geometry).catchError((_) {}));
  }

  @override
  Future<void> sendText(String text) =>
      _shell.write(Uint8List.fromList(utf8.encode(text)));

  @override
  Future<void> sendCommand(String command) => sendText('$command\n');

  @override
  Future<void> pasteText(String text) async => _terminal.pasteText(text);

  @override
  Future<void> sendSignal(SshSignal signal) => _shell.sendSignal(signal);

  @override
  void sendKey(TerminalKeyCode key,
          {bool ctrl = false, bool alt = false, bool shift = false}) =>
      _terminal.sendKey(key, ctrl: ctrl, alt: alt, shift: shift);

  @override
  Future<void> close() async {
    try {
      await _shell.close();
    } catch (_) {
      // A wedged socket must not propagate out of a graceful close.
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return; // idempotent
    _disposed = true;
    _resizeTimer?.cancel();
    for (final s in _subs) {
      try {
        await s.cancel();
      } catch (_) {}
    }
    _subs.clear();
    try {
      await _shell.close();
    } catch (_) {}
    try {
      await _terminal.dispose();
    } catch (_) {}
    if (!_states.isClosed) await _states.close();
  }
}
