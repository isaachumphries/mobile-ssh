import '../models/terminal_geometry.dart';
import '../models/terminal_key.dart';

/// The terminal emulator surface. xterm2 hides entirely behind this.
///
/// This port must NOT grow toward a general terminal abstraction. It carries no
/// escape-sequence, scrollback, cell-attribute or key-encoding semantics —
/// [sendKey] delegates encoding to the emulator. If it starts acquiring those
/// concepts, delete it and inline xterm2 instead.
abstract interface class TerminalPort {
  /// Always current. Read this synchronously rather than waiting for an
  /// [onResize] event that may already have fired before anyone subscribed.
  TerminalGeometry get geometry;

  Stream<String> get onInput;
  Stream<TerminalGeometry> get onResize;

  /// Emulator input, i.e. output arriving from SSH.
  void write(String data);

  /// Ordinary typed input. NOT wrapped in bracketed-paste escapes.
  void writeInput(String text);

  /// A genuine clipboard paste. Wrapped in bracketed-paste when the remote has
  /// enabled that mode. Never route commands through here: bash 5.1+/readline
  /// enable bracketed paste by default, so a trailing '\n' would arrive as
  /// literal text and the command would never run.
  void pasteText(String text);

  /// Injects a key with modifiers, encoded against the emulator's live modes.
  /// Do not hand-roll escape bytes instead: under DECCKM application-cursor mode
  /// (which vim and less enable) up-arrow is `ESC O A`, not `ESC [ A`.
  bool sendKey(TerminalKeyCode key,
      {bool ctrl = false, bool alt = false, bool shift = false});

  void clear();
  void setTitle(String title);

  /// Implementations must null out emulator callbacks BEFORE closing their
  /// stream controllers, or a late callback fires into a closed controller.
  Future<void> dispose();
}
