import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/models/quick_command.dart';
import '../../../domain/models/terminal_key.dart';
import '../commands/quick_commands.dart';
import 'confirm_command_dialog.dart';

/// The single compact control row under the terminal.
///
/// Replaces the two wrapping chip bars. Those were correct but expensive: 14
/// same-weight buttons took two to four rows of the one thing the user opened
/// the app to read. Here five small controls stay persistent and everything else
/// moves behind two menus.
///
/// **What stays out of the menus, and why:**
/// - `^C` — the key you reach for when a command is running away. Putting a
///   panic control two taps deep is the wrong trade at any density.
/// - the keyboard toggle — the terminal surface swallows taps, so without this
///   there is no deliberate way to dismiss the keyboard.
/// - `Ctrl` — sticky state must be *visible* to be usable; a modifier you cannot
///   see the state of is worse than no modifier.
///
/// **MenuAnchor, not PopupMenuButton.** `PopupMenuButton` opens via
/// `showMenu`, which pushes a `_PopupMenuRoute` onto the Navigator. This screen
/// deliberately decouples session lifetime from the route stack
/// (`sessionRegistryProvider` is app-scoped, and `TerminalScreen.dispose` must
/// not close the connection), so adding routes that come and go under it is
/// avoidable risk for no gain. `MenuAnchor` renders in an `OverlayPortal` and
/// touches no route.
class TerminalControlBar extends StatefulWidget {
  const TerminalControlBar({
    super.key,
    required this.onKey,
    required this.onRun,
    required this.focusNode,
    this.commands = kQuickCommands,
  });

  final void Function(TerminalKeyCode key, {bool ctrl}) onKey;
  final void Function(String command) onRun;

  /// The terminal's focus node, owned by `TerminalScreen`. The bar drives it
  /// rather than holding its own, so "keyboard visible" has exactly one source.
  final FocusNode focusNode;

  final List<QuickCommand> commands;

  @override
  State<TerminalControlBar> createState() => _TerminalControlBarState();
}

class _TerminalControlBarState extends State<TerminalControlBar> {
  bool _ctrlSticky = false;

  void _send(TerminalKeyCode key) {
    widget.onKey(key, ctrl: _ctrlSticky);
    if (_ctrlSticky) setState(() => _ctrlSticky = false);
  }

  /// Read from the live view insets, not from a bool this widget maintains.
  /// The keyboard can be dismissed by the system back gesture without telling
  /// us, and a cached flag would then render the wrong icon and toggle the
  /// wrong way.
  ///
  /// The value comes from [View], not from [MediaQuery]: this bar lives in a
  /// Scaffold body, and Scaffold *removes* the bottom view inset from the
  /// body's MediaQuery when `resizeToAvoidBottomInset` is on (it converts the
  /// inset into layout instead). Reading MediaQuery here therefore reports zero
  /// forever, and the icon never flips. The MediaQuery call is still made, to
  /// register the dependency that rebuilds this widget when the inset changes.
  bool _keyboardVisible(BuildContext context) {
    MediaQuery.viewInsetsOf(context);
    return View.of(context).viewInsets.bottom > 0;
  }

  void _toggleKeyboard() {
    if (_keyboardVisible(context)) {
      widget.focusNode.unfocus();
      return;
    }
    widget.focusNode.requestFocus();
    // requestFocus alone is not enough when the node is already focused and the
    // user dismissed the keyboard with the back gesture: focus never changed,
    // so nothing re-opens the IME.
    SystemChannels.textInput.invokeMethod<void>('TextInput.show');
  }

  /// Opening a menu takes focus off the terminal, which drops the keyboard.
  /// Restore it on close so the bar does not silently change the typing state
  /// as a side effect of looking at a menu.
  void _restoreFocus(bool hadFocus) {
    if (hadFocus && mounted) widget.focusNode.requestFocus();
  }

  Future<void> _runCommand(QuickCommand cmd) async {
    if (cmd.destructive && !await confirmCommand(context, cmd)) return;
    widget.onRun(cmd.command);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final keyboardUp = _keyboardVisible(context);

    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              const SizedBox(width: 4),
              _BarButton(
                icon: keyboardUp ? Icons.keyboard_hide : Icons.keyboard,
                tooltip: keyboardUp ? 'Hide keyboard' : 'Show keyboard',
                onTap: _toggleKeyboard,
              ),
              _BarButton(
                label: '^C',
                tooltip: 'Interrupt',
                // Always Ctrl-C, independent of the sticky modifier: this is the
                // one control whose meaning must never depend on hidden state.
                onTap: () => widget.onKey(TerminalKeyCode.keyC, ctrl: true),
              ),
              _BarButton(
                label: 'Ctrl',
                tooltip: 'Sticky Ctrl for the next key',
                selected: _ctrlSticky,
                onTap: () => setState(() => _ctrlSticky = !_ctrlSticky),
              ),
              const Spacer(),
              _KeysMenu(onSelect: _send, onOpenClose: _restoreFocus),
              _CommandsMenu(
                commands: widget.commands,
                onSelect: _runCommand,
                onOpenClose: _restoreFocus,
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// The keys that are not `^C`. Ordered as you reach for them: escape hatches
/// first, then completion, then history and movement.
class _KeysMenu extends StatelessWidget {
  const _KeysMenu({required this.onSelect, required this.onOpenClose});

  final void Function(TerminalKeyCode key) onSelect;
  final void Function(bool hadFocus) onOpenClose;

  static const _entries = <(String, TerminalKeyCode)>[
    ('Esc', TerminalKeyCode.escape),
    ('Tab', TerminalKeyCode.tab),
    ('Up', TerminalKeyCode.arrowUp),
    ('Down', TerminalKeyCode.arrowDown),
    ('Left', TerminalKeyCode.arrowLeft),
    ('Right', TerminalKeyCode.arrowRight),
  ];

  @override
  Widget build(BuildContext context) {
    return _Menu(
      icon: Icons.keyboard_option_key,
      tooltip: 'Keys',
      onOpenClose: onOpenClose,
      items: [
        for (final (label, key) in _entries)
          MenuItemButton(
            onPressed: () => onSelect(key),
            child: Text(label),
          ),
        MenuItemButton(
          onPressed: () => onSelect(TerminalKeyCode.keyD),
          child: const Text('^D'),
        ),
      ],
    );
  }
}

class _CommandsMenu extends StatelessWidget {
  const _CommandsMenu({
    required this.commands,
    required this.onSelect,
    required this.onOpenClose,
  });

  final List<QuickCommand> commands;
  final void Function(QuickCommand cmd) onSelect;
  final void Function(bool hadFocus) onOpenClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Menu(
      icon: Icons.bolt,
      tooltip: 'Quick commands',
      onOpenClose: onOpenClose,
      items: [
        for (final cmd in commands)
          MenuItemButton(
            onPressed: () => onSelect(cmd),
            leadingIcon: cmd.destructive
                ? Icon(Icons.warning_amber_rounded,
                    size: 18, color: scheme.error)
                : const SizedBox(width: 18),
            child: Text(
              cmd.label,
              style: TextStyle(
                fontFamily: 'monospace',
                color: cmd.destructive ? scheme.error : null,
              ),
            ),
          ),
      ],
    );
  }
}

/// Shared MenuAnchor wiring so both menus open, close and restore focus the
/// same way.
class _Menu extends StatelessWidget {
  const _Menu({
    required this.icon,
    required this.tooltip,
    required this.items,
    required this.onOpenClose,
  });

  final IconData icon;
  final String tooltip;
  final List<Widget> items;
  final void Function(bool hadFocus) onOpenClose;

  @override
  Widget build(BuildContext context) {
    var hadFocus = false;
    return MenuAnchor(
      // The bar sits at the bottom of the screen, so the menu has to grow
      // upward. Flutter clamps it into the viewport; the offset just keeps it
      // off the button itself.
      alignmentOffset: const Offset(0, 8),
      onOpen: () => hadFocus = FocusManager.instance.primaryFocus?.hasFocus ?? false,
      onClose: () => onOpenClose(hadFocus),
      menuChildren: items,
      builder: (context, controller, _) => _BarButton(
        icon: icon,
        tooltip: tooltip,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// Small by request: a 40dp visual button inside a 44dp row. Below Material's
/// 48dp guidance, which is the deliberate cost of keeping the bar to one line —
/// the labels are short and the targets are still comfortably thumb-sized.
class _BarButton extends StatelessWidget {
  const _BarButton({
    this.icon,
    this.label,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
  }) : assert(icon != null || label != null);

  final IconData? icon;
  final String? label;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = selected ? scheme.onPrimary : scheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
          padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 8),
          decoration: BoxDecoration(
            color: selected ? scheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: icon != null
              ? Icon(icon, size: 20, color: foreground)
              : Text(
                  label!,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: foreground,
                  ),
                ),
        ),
      ),
    );
  }
}
