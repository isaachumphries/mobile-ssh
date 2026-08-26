/// Domain mirror of the subset of xterm2's `TerminalKey` we need.
///
/// Hand-maintained on purpose: keeping this enum here is what lets
/// [TerminalPort] stay free of xterm2 types. The adapter maps it across.
enum TerminalKeyCode {
  escape,
  tab,
  enter,
  backspace,
  arrowUp,
  arrowDown,
  arrowLeft,
  arrowRight,
  keyC,
  keyD,
  keyL,
  keyZ,
}
