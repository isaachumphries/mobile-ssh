// Hand-written test fakes for the two domain ports consumed by
// DefaultTerminalSession. Deliberately NOT a mocking-framework mock: every
// behavior a test relies on (streaming, recording, completion) is explicit
// and readable here.
//
// See docs/foundation-design.md section (c) for the authoritative port
// signatures these fakes implement.

import 'dart:async';
import 'dart:typed_data';

import 'package:ssh_mobile_app/domain/models/ssh_signal.dart';
import 'package:ssh_mobile_app/domain/models/terminal_geometry.dart';
import 'package:ssh_mobile_app/domain/models/terminal_key.dart';
import 'package:ssh_mobile_app/domain/ports/ssh_shell.dart';
import 'package:ssh_mobile_app/domain/ports/terminal_port.dart';

/// Fake [SshShell]. Lets a test push raw bytes onto stdout/stderr and
/// complete `done` on demand, while recording everything the session under
/// test sends the "wire" (writes, resizes, signals, close calls).
class FakeSshShell implements SshShell {
  final StreamController<Uint8List> _stdoutController =
      StreamController<Uint8List>.broadcast();
  final StreamController<Uint8List> _stderrController =
      StreamController<Uint8List>.broadcast();
  final Completer<void> _doneCompleter = Completer<void>();

  /// Every call to [write], in call order.
  final List<Uint8List> writes = [];

  /// Every call to [resize], in call order.
  final List<TerminalGeometry> resizes = [];

  /// Every call to [sendSignal], in call order.
  final List<SshSignal> signals = [];

  /// How many times [close] has been invoked.
  int closeCallCount = 0;

  /// If non-null, [close] throws this instead of returning normally. Used to
  /// prove DefaultTerminalSession.dispose() swallows shell-close errors
  /// rather than propagating them (dispose() MUST NOT throw).
  Object? closeError;

  @override
  int? exitCode;

  @override
  Stream<Uint8List> get stdout => _stdoutController.stream;

  @override
  Stream<Uint8List> get stderr => _stderrController.stream;

  /// Test helper: push bytes as if they had just arrived on the remote's
  /// stdout. Call with a single byte, or a handful of bytes, to simulate a
  /// TCP read boundary landing mid-multi-byte-character.
  void pushStdout(List<int> bytes) {
    _stdoutController.add(Uint8List.fromList(bytes));
  }

  /// Test helper: push bytes as if they had just arrived on the remote's
  /// stderr.
  void pushStderr(List<int> bytes) {
    _stderrController.add(Uint8List.fromList(bytes));
  }

  @override
  Future<void> write(Uint8List data) async {
    writes.add(data);
  }

  @override
  Future<void> resize(TerminalGeometry geometry) async {
    resizes.add(geometry);
  }

  @override
  Future<void> sendSignal(SshSignal signal) async {
    signals.add(signal);
  }

  @override
  Future<int?> waitExitCode() async {
    await done;
    return exitCode;
  }

  @override
  Future<void> get done => _doneCompleter.future;

  /// Test helper: complete [done], as the real dartssh2-backed shell would
  /// once the remote process exits. Mirrors the real sync-getter contract:
  /// [exitCode] may be set at any time, and is meaningful once [done]
  /// completes.
  void completeDone({int? exitCode}) {
    if (exitCode != null) {
      this.exitCode = exitCode;
    }
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.complete();
    }
  }

  @override
  Future<void> close() async {
    closeCallCount++;
    final error = closeError;
    if (error != null) {
      throw error;
    }
  }
}

/// Fake [TerminalPort]. `geometry` is a plain settable field so a test can
/// simulate "the view already laid out at NxM before anyone subscribed" --
/// the exact race step 5 of DefaultTerminalSession.start() exists to close.
///
/// [writeInput] and [pasteText] loop the given text back out through
/// [onInput], mirroring real xterm2 behavior: `Terminal.textInput()` /
/// `Terminal.paste()` synthesize input that the terminal reports back
/// through its input callback, which is how DefaultTerminalSession's
/// programmatic sendText/sendCommand/pasteText ultimately reach the shell
/// via the *same* onInput -> shell.write wiring real keystrokes use --
/// there is no second, parallel "write straight to the shell" path.
class FakeTerminalPort implements TerminalPort {
  FakeTerminalPort({
    TerminalGeometry initialGeometry =
        const TerminalGeometry(columns: 80, rows: 24),
  }) : geometry = initialGeometry;

  final StreamController<String> _onInputController =
      StreamController<String>.broadcast();
  final StreamController<TerminalGeometry> _onResizeController =
      StreamController<TerminalGeometry>.broadcast();

  @override
  TerminalGeometry geometry;

  /// Every string handed to [write] -- i.e. decoded SSH stdout/stderr output
  /// that reached the terminal emulator, in call order.
  final List<String> written = [];

  /// Every call to [writeInput], in call order.
  final List<String> writeInputCalls = [];

  /// Every call to [pasteText], in call order. MUST stay empty for
  /// programmatic quick-command execution (see design doc R13).
  final List<String> pasteTextCalls = [];

  /// Every call to [sendKey], in call order.
  final List<
      ({TerminalKeyCode key, bool ctrl, bool alt, bool shift})> sendKeyCalls =
      [];

  /// Return value for [sendKey]; defaults to "handled".
  bool sendKeyReturnValue = true;

  int clearCallCount = 0;
  final List<String> titles = [];
  int disposeCallCount = 0;

  @override
  Stream<String> get onInput => _onInputController.stream;

  @override
  Stream<TerminalGeometry> get onResize => _onResizeController.stream;

  /// Test helper: simulate the user typing / TerminalView reporting input.
  void pushInput(String text) {
    _onInputController.add(text);
  }

  /// Test helper: simulate a TerminalView-driven resize (soft keyboard,
  /// rotation, layout pass).
  void pushResize(TerminalGeometry newGeometry) {
    _onResizeController.add(newGeometry);
  }

  @override
  void write(String data) {
    written.add(data);
  }

  @override
  void writeInput(String text) {
    writeInputCalls.add(text);
    _onInputController.add(text);
  }

  @override
  void pasteText(String text) {
    pasteTextCalls.add(text);
    _onInputController.add(text);
  }

  @override
  bool sendKey(
    TerminalKeyCode key, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
  }) {
    sendKeyCalls.add((key: key, ctrl: ctrl, alt: alt, shift: shift));
    return sendKeyReturnValue;
  }

  @override
  void clear() {
    clearCallCount++;
  }

  @override
  void setTitle(String title) {
    titles.add(title);
  }

  @override
  Future<void> dispose() async {
    disposeCallCount++;
  }
}
