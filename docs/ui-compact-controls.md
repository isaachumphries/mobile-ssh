# Plan — Compact terminal controls

**Documentation:** [← Foundation Design](foundation-design.md) | [← Android Risks](android-risks.md) | [← Backlog](backlog.md) | [← README](README.md)

## Why

The terminal screen currently stacks two wrapping chip bars — `QuickCommandBar`
(5 presets) and `KeyAccessoryBar` (9 keys). They fit at every width, but 14
same-weight buttons eat two to four rows of vertical space above the keyboard,
and the terminal is what the user actually came to look at.

## Target shape

- Buttons are **small**, not full-size chips. A single horizontal row is fine —
  preferred, even — as long as nothing is clipped or hidden behind an
  undiscoverable scroll.
- **Most controls move behind a menu.** The persistent bar is compact.
- **`^C` stays always visible.** It is the one key a user reaches for under
  pressure (a runaway command), and burying it behind a menu is the wrong
  tradeoff.
- **Add a keyboard button** that shows/hides the soft keyboard. On a phone the
  keyboard is the only way to type and there is currently no deliberate way to
  dismiss it — you must tap outside, which the terminal surface swallows.
- Quick commands compact the same way: a menu, not five permanent chips.

## Constraints that must survive

These are already-shipped mitigations. Any redesign preserves them:

- `TerminalSession.sendCommand` routes to **non-bracketed** input. Never move
  quick commands onto `pasteText` — under bash 5.1+ bracketed paste the trailing
  newline arrives as literal text and the command never runs (risks **B4**).
- Keys go through `TerminalSession.sendKey` → `Terminal.keyInput`, which encodes
  against live terminal modes. Never hand-roll escape bytes (risks **A4**).
- `TerminalSurface` keeps `deleteDetection: true` and its default
  `keyboardType`. Do not touch it (risks **A1**).
- Sticky-Ctrl behaviour: arm `Ctrl`, next key is sent with `ctrl: true`, then it
  disarms.
- Showing/hiding the keyboard changes the terminal geometry, so it drives a
  resize. The debounce in `DefaultTerminalSession` already handles the burst
  (risks **A5**) — do not add a second one.

## Current files

- `lib/features/terminal/widgets/chip_bar.dart` — shared `ChipBar` / `BarChip` /
  `ChipMetrics`, width-aware sizing
- `lib/features/terminal/widgets/key_accessory_bar.dart`
- `lib/features/terminal/widgets/quick_command_bar.dart`
- `lib/features/terminal/widgets/confirm_command_dialog.dart`
- `lib/features/terminal/commands/quick_commands.dart` — the preset catalog
- `lib/domain/models/quick_command.dart` — carries the `destructive` flag
- `lib/features/terminal/view/terminal_screen.dart` — owns `_focus`, composes the
  bars under an `Expanded` terminal
- `test/features/terminal/quick_command_bar_test.dart` — 39 tests currently pass,
  including rect-containment layout assertions at 300/320/360/412 dp

---

## 1. Design the compact control bar

Decide the layout and the Flutter mechanism before writing widgets. Pick between
`MenuAnchor` and `PopupMenuButton` for the overflow menu and justify it against
this screen (it sits above the keyboard, inside a `Column`, over a terminal that
repaints constantly). Specify exact button sizing and tap-target minimums,
what stays persistent versus what moves behind the menu, and how sticky-Ctrl and
the destructive-command confirmation survive the move into a menu. Produce a
written spec, not code.

## 2. Implement the compact accessory bar

Build the persistent row: `^C`, a keyboard show/hide toggle, a `Ctrl` sticky
affordance, and an overflow menu holding Esc, Tab, the four arrows and `^D`. The
keyboard button toggles the existing `FocusNode` in `TerminalScreen` and must
reflect actual keyboard visibility rather than a private guess at it.

## 3. Move quick commands behind a menu

Replace the five permanent preset chips with one compact entry point that opens a
menu of the catalog. Destructive entries stay visually marked in the menu and
still route through `confirmCommand` before running.
