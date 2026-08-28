import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssh_mobile_app/domain/models/quick_command.dart';
import 'package:ssh_mobile_app/domain/models/terminal_key.dart';
import 'package:ssh_mobile_app/features/terminal/commands/quick_commands.dart';
import 'package:ssh_mobile_app/features/terminal/widgets/terminal_control_bar.dart';

const _safe = QuickCommand(label: 'uptime', command: 'uptime');
const _danger =
    QuickCommand(label: 'reboot', command: 'sudo reboot', destructive: true);

/// Records what the bar sent, so every assertion is about behaviour reaching the
/// session rather than about widget internals.
class _Harness {
  final keys = <(TerminalKeyCode, bool)>[];
  final commands = <String>[];
  final focus = FocusNode();

  Widget widget({List<QuickCommand> commands = const [_safe, _danger]}) =>
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Expanded(child: Focus(focusNode: focus, child: const SizedBox())),
              TerminalControlBar(
                focusNode: focus,
                commands: commands,
                onKey: (key, {bool ctrl = false}) => keys.add((key, ctrl)),
                onRun: this.commands.add,
              ),
            ],
          ),
        ),
      );
}

void main() {
  late _Harness h;
  setUp(() => h = _Harness());
  tearDown(() => h.focus.dispose());

  group('persistent controls', () {
    testWidgets('^C, Ctrl and the keyboard toggle are visible without a menu',
        (t) async {
      await t.pumpWidget(h.widget());
      expect(find.text('^C'), findsOneWidget);
      expect(find.text('Ctrl'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard), findsOneWidget);
      // Everything else is behind a menu.
      expect(find.text('Esc'), findsNothing);
      expect(find.text('uptime'), findsNothing);
    });

    testWidgets('^C sends Ctrl-C even when sticky Ctrl is armed', (t) async {
      // ^C must not depend on hidden modifier state: arming Ctrl and tapping ^C
      // must still be exactly one Ctrl-C, not a double-modified key.
      await t.pumpWidget(h.widget());
      await t.tap(find.text('Ctrl'));
      await t.pump();
      await t.tap(find.text('^C'));
      expect(h.keys, [(TerminalKeyCode.keyC, true)]);
    });

    testWidgets('sticky Ctrl arms, applies to the next key, then disarms',
        (t) async {
      await t.pumpWidget(h.widget());
      await t.tap(find.text('Ctrl'));
      await t.pumpAndSettle();

      await t.tap(find.byIcon(Icons.keyboard_option_key));
      await t.pumpAndSettle();
      await t.tap(find.text('Esc'));
      await t.pumpAndSettle();
      expect(h.keys, [(TerminalKeyCode.escape, true)]);

      await t.tap(find.byIcon(Icons.keyboard_option_key));
      await t.pumpAndSettle();
      await t.tap(find.text('Tab'));
      await t.pumpAndSettle();
      expect(h.keys.last, (TerminalKeyCode.tab, false),
          reason: 'Ctrl must disarm after one key');
    });

    testWidgets('the keyboard button focuses the terminal when it is down',
        (t) async {
      await t.pumpWidget(h.widget());
      expect(h.focus.hasFocus, isFalse);
      await t.tap(find.byIcon(Icons.keyboard));
      await t.pumpAndSettle();
      expect(h.focus.hasFocus, isTrue);
    });

    testWidgets('the keyboard button shows the hide icon while the IME is up',
        (t) async {
      // viewInsets is the live signal; a cached bool would render the wrong
      // icon after a system back-gesture dismissal. Set on the test view rather
      // than via a MediaQuery override, because Scaffold strips the bottom
      // inset from its body's MediaQuery -- which is exactly the trap the
      // widget documents.
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(t.view.reset);
      await t.pumpWidget(h.widget());
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.keyboard_hide), findsOneWidget);
      expect(find.byIcon(Icons.keyboard), findsNothing);
    });
  });

  group('keys menu', () {
    testWidgets('holds every key that is not ^C', (t) async {
      await t.pumpWidget(h.widget());
      await t.tap(find.byIcon(Icons.keyboard_option_key));
      await t.pumpAndSettle();
      for (final label in const [
        'Esc', 'Tab', 'Up', 'Down', 'Left', 'Right', '^D',
      ]) {
        expect(find.text(label), findsOneWidget, reason: '$label missing');
      }
    });

    testWidgets('^D is sent with ctrl', (t) async {
      await t.pumpWidget(h.widget());
      await t.tap(find.byIcon(Icons.keyboard_option_key));
      await t.pumpAndSettle();
      await t.tap(find.text('^D'));
      await t.pumpAndSettle();
      expect(h.keys, [(TerminalKeyCode.keyD, false)]);
    });
  });

  group('commands menu', () {
    Future<void> openMenu(WidgetTester t) async {
      await t.pumpWidget(h.widget());
      await t.tap(find.byIcon(Icons.bolt));
      await t.pumpAndSettle();
    }

    testWidgets('a safe command runs straight from the menu', (t) async {
      await openMenu(t);
      await t.tap(find.text('uptime'));
      await t.pumpAndSettle();
      expect(h.commands, ['uptime']);
    });

    testWidgets('a destructive command still asks first', (t) async {
      await openMenu(t);
      await t.tap(find.text('reboot'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(h.commands, isEmpty);
    });

    testWidgets('cancelling a destructive command sends nothing', (t) async {
      await openMenu(t);
      await t.tap(find.text('reboot'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(h.commands, isEmpty);
    });

    testWidgets('confirming a destructive command sends it once', (t) async {
      await openMenu(t);
      await t.tap(find.text('reboot'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Run'));
      await t.pumpAndSettle();
      expect(h.commands, ['sudo reboot']);
    });

    testWidgets('destructive entries are marked in the menu itself', (t) async {
      await openMenu(t);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    });
  });

  group('the bar fits one row at every width', () {
    for (final width in <double>[300, 320, 360, 412]) {
      testWidgets('no overflow at ${width.toInt()}dp', (t) async {
        t.view.physicalSize = Size(width, 800);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);
        await t.pumpWidget(h.widget(commands: kQuickCommands));
        await t.pumpAndSettle();
        // A RenderFlex overflow is reported as a framework exception.
        expect(t.takeException(), isNull);
        final bar = t.getRect(find.byType(TerminalControlBar));
        expect(bar.height, lessThanOrEqualTo(60),
            reason: 'the bar must stay one row');
        for (final label in const ['^C', 'Ctrl']) {
          expect(t.getRect(find.text(label)).right,
              lessThanOrEqualTo(bar.right + 0.01),
              reason: '$label runs off the edge');
        }
      });
    }
  });

  group('catalog', () {
    test('every command is bare, with no trailing newline', () {
      // sendCommand appends the newline; a '\n' here would run it twice.
      for (final c in kQuickCommands) {
        expect(c.command.endsWith('\n'), isFalse, reason: c.label);
        expect(c.command.trim(), c.command, reason: c.label);
        expect(c.command, isNotEmpty, reason: c.label);
      }
    });

    test('covers the four checks plan.md names', () {
      final commands = kQuickCommands.map((c) => c.command).toList();
      expect(commands, containsAll(['df -h', 'uptime', 'docker ps', 'free -h']));
    });

    test('reboot is classified destructive', () {
      final reboot =
          kQuickCommands.firstWhere((c) => c.command.contains('reboot'));
      expect(reboot.destructive, isTrue);
    });
  });
}
