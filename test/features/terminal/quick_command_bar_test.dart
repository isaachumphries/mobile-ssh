import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssh_mobile_app/domain/models/quick_command.dart';
import 'package:ssh_mobile_app/features/terminal/commands/quick_commands.dart';
import 'package:ssh_mobile_app/features/terminal/widgets/key_accessory_bar.dart';
import 'package:ssh_mobile_app/features/terminal/widgets/quick_command_bar.dart';

const _safe = QuickCommand(label: 'uptime', command: 'uptime');
const _danger =
    QuickCommand(label: 'reboot', command: 'sudo reboot', destructive: true);

const _accessoryLabels = [
  'Ctrl', 'Esc', 'Tab', '←', '↓', '↑', '→', '^C', '^D',
];

void main() {
  group('destructive gating', () {
    Future<List<String>> pumpAndTap(WidgetTester tester, String chip) async {
      final sent = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: QuickCommandBar(
              commands: const [_safe, _danger], onRun: sent.add),
        ),
      ));
      await tester.tap(find.text(chip));
      await tester.pumpAndSettle();
      return sent;
    }

    testWidgets('a safe command runs immediately, with no dialog', (t) async {
      final sent = await pumpAndTap(t, 'uptime');
      expect(find.byType(AlertDialog), findsNothing);
      expect(sent, ['uptime']);
    });

    testWidgets('a destructive command asks first and does not run yet',
        (t) async {
      final sent = await pumpAndTap(t, 'reboot');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(sent, isEmpty, reason: 'must not fire before the user confirms');
    });

    testWidgets('cancelling a destructive command sends nothing', (t) async {
      final sent = await pumpAndTap(t, 'reboot');
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(sent, isEmpty);
    });

    testWidgets('confirming a destructive command sends it once', (t) async {
      final sent = await pumpAndTap(t, 'reboot');
      await t.tap(find.widgetWithText(FilledButton, 'Run'));
      await t.pumpAndSettle();
      expect(sent, ['sudo reboot']);
    });

    testWidgets('the dialog shows the real command, not just the label',
        (t) async {
      await pumpAndTap(t, 'reboot');
      expect(find.textContaining('sudo reboot'), findsOneWidget);
    });

    testWidgets('a barrier tap cannot dismiss the confirmation', (t) async {
      // Fail-closed: barrierDismissible is false, so an accidental tap outside
      // must neither run the command nor resolve the dialog as "maybe".
      final sent = await pumpAndTap(t, 'reboot');
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(sent, isEmpty);
    });
  });

  group('catalog', () {
    test('every command is a bare string with no trailing newline', () {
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

  // Layout regression. Both bars were horizontal ListViews, which pushed the
  // overflowing buttons off-screen behind a scroll gesture with no affordance:
  // present in the tree, unreachable on the device.
  group('bars fit the device width', () {
    Future<void> pumpAt(WidgetTester tester, double width, Widget child) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
      await tester.pumpAndSettle();
    }

    void expectAllWithin(
        WidgetTester tester, Finder barFinder, List<String> labels) {
      final bar = tester.getRect(barFinder);
      for (final label in labels) {
        final chip = tester.getRect(find.text(label));
        expect(chip.left, greaterThanOrEqualTo(bar.left - 0.01),
            reason: '"$label" is clipped at the left edge');
        expect(chip.right, lessThanOrEqualTo(bar.right + 0.01),
            reason: '"$label" runs off the right edge');
      }
    }

    // 300 stands in for a split-screen window; 320 is the narrowest phone worth
    // supporting; 360 and 412 are the common ones.
    for (final width in <double>[300, 320, 360, 412]) {
      testWidgets('every quick command fits at ${width.toInt()}dp', (t) async {
        await pumpAt(t, width, QuickCommandBar(onRun: (_) {}));
        expectAllWithin(t, find.byType(QuickCommandBar),
            kQuickCommands.map((c) => c.label).toList());
        expect(t.takeException(), isNull);
      });

      testWidgets('every accessory key fits at ${width.toInt()}dp', (t) async {
        await pumpAt(
            t, width, KeyAccessoryBar(onKey: (_, {bool ctrl = false}) {}));
        expectAllWithin(t, find.byType(KeyAccessoryBar), _accessoryLabels);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a large accessibility text scale does not overflow',
        (t) async {
      t.view.physicalSize = const Size(320, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2.0)),
          child: child!,
        ),
        home: Scaffold(body: QuickCommandBar(onRun: (_) {})),
      ));
      await t.pumpAndSettle();
      // A RenderFlex overflow is reported as a framework exception, so this
      // catches clipping that the rect assertions alone would miss.
      expect(t.takeException(), isNull);
      expectAllWithin(t, find.byType(QuickCommandBar),
          kQuickCommands.map((c) => c.label).toList());
    });
  });
}
