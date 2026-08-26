import 'dart:async';

import 'package:xterm2/xterm.dart';

import '../../domain/models/terminal_geometry.dart';
import '../../domain/models/terminal_key.dart';
import '../../domain/ports/terminal_port.dart';

/// The ONLY implementation file that imports xterm2 (alongside the widget that
/// renders `TerminalView`).
///
/// This adapter owns the emulator's single `onOutput` / `onResize` callback
/// slots. Nothing else may assign them: they are single slots, so a second
/// assignment silently wins and the first consumer goes deaf.
final class Xterm2TerminalAdapter implements TerminalPort {
  Xterm2TerminalAdapter({int maxLines = 5000})
      : terminal = Terminal(maxLines: maxLines) {
    terminal.onOutput = (data) {
      if (!_input.isClosed) _input.add(data);
    };
    // onResize fires BEFORE the buffers resize, so use the callback ARGUMENTS —
    // do not read terminal.viewWidth/viewHeight synchronously in here.
    terminal.onResize = (w, h, pw, ph) {
      _geometry = TerminalGeometry(
          columns: w, rows: h, pixelWidth: pw, pixelHeight: ph);
      if (!_resize.isClosed) _resize.add(_geometry);
    };
  }

  /// Exposed so `TerminalSurface` can hand it to `TerminalView`. This is the one
  /// deliberate leak, and it is confined to the data/UI boundary.
  final Terminal terminal;

  final _input = StreamController<String>.broadcast();
  final _resize = StreamController<TerminalGeometry>.broadcast();

  TerminalGeometry _geometry =
      const TerminalGeometry(columns: 80, rows: 24);

  @override
  TerminalGeometry get geometry => _geometry;

  @override
  Stream<String> get onInput => _input.stream;

  @override
  Stream<TerminalGeometry> get onResize => _resize.stream;

  @override
  void write(String data) => terminal.write(data);

  @override
  void writeInput(String text) => terminal.textInput(text);

  @override
  void pasteText(String text) => terminal.paste(text);

  @override
  bool sendKey(TerminalKeyCode key,
          {bool ctrl = false, bool alt = false, bool shift = false}) =>
      terminal.keyInput(_map(key), ctrl: ctrl, alt: alt, shift: shift);

  static TerminalKey _map(TerminalKeyCode key) => switch (key) {
        TerminalKeyCode.escape => TerminalKey.escape,
        TerminalKeyCode.tab => TerminalKey.tab,
        TerminalKeyCode.enter => TerminalKey.enter,
        TerminalKeyCode.backspace => TerminalKey.backspace,
        TerminalKeyCode.arrowUp => TerminalKey.arrowUp,
        TerminalKeyCode.arrowDown => TerminalKey.arrowDown,
        TerminalKeyCode.arrowLeft => TerminalKey.arrowLeft,
        TerminalKeyCode.arrowRight => TerminalKey.arrowRight,
        TerminalKeyCode.keyC => TerminalKey.keyC,
        TerminalKeyCode.keyD => TerminalKey.keyD,
        TerminalKeyCode.keyL => TerminalKey.keyL,
        TerminalKeyCode.keyZ => TerminalKey.keyZ,
      };

  @override
  void clear() => terminal.buffer.clear();

  @override
  void setTitle(String title) {}

  @override
  Future<void> dispose() async {
    // Order matters: null the callbacks FIRST, then close the controllers. The
    // reverse lets a late callback fire into a closed controller.
    terminal.onOutput = null;
    terminal.onResize = null;
    if (!_input.isClosed) await _input.close();
    if (!_resize.isClosed) await _resize.close();
  }
}
