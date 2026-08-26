// Tests written FIRST, before DefaultTerminalSession exists (TDD red step).
// These encode the five wiring steps + hard-won decisions from
// docs/foundation-design.md section (c) / "DefaultTerminalSession.start()
// does exactly FIVE things". Do not weaken an assertion to make this
// compile/pass -- fix the implementation instead.
//
// Timing note: resize-debounce test (7) uses real `Future.delayed` with a
// generous tolerance rather than `package:fake_async`, because fake_async is
// currently only a *transitive* dependency of this project (pulled in by
// flutter_test), not a direct dev_dependency. If it gets added directly,
// prefer switching that test to `fakeAsync` for determinism.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ssh_mobile_app/domain/models/terminal_geometry.dart';
import 'package:ssh_mobile_app/domain/session/default_terminal_session.dart';
import 'package:ssh_mobile_app/domain/session/terminal_session_state.dart';

import '../../fakes/fake_ports.dart';

void main() {
  group('DefaultTerminalSession', () {
    test(
      '1. decodes a multi-byte UTF-8 character split across two stdout '
      'chunks (proves a chunked/streaming decoder, not per-chunk utf8.decode)',
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's1',
          serverId: 'srv1',
          shell: shell,
          terminal: terminal,
        );

        await session.start();

        // 'é' (U+00E9) is UTF-8 [0xC3, 0xA9]. Split across two separate
        // stdout events, exactly like two independent TCP reads landing on
        // either side of a multi-byte character boundary.
        shell.pushStdout(const [0xC3]);
        await Future<void>.delayed(Duration.zero);
        shell.pushStdout(const [0xA9]);
        await Future<void>.delayed(Duration.zero);

        expect(terminal.written.join(), 'é');
        expect(terminal.written.join(), isNot(contains('�')));
      },
    );

    test(
      '2. malformed bytes do not kill the stdout stream '
      '(allowMalformed: true)',
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's2',
          serverId: 'srv2',
          shell: shell,
          terminal: terminal,
        );

        await session.start();

        // 0xFF is not a valid UTF-8 lead byte anywhere. A naive utf8.decode
        // would throw a FormatException that (without allowMalformed) kills
        // the subscription -- e.g. `cat /dev/urandom` would end the session.
        shell.pushStdout(const [0xFF]);
        await Future<void>.delayed(Duration.zero);
        shell.pushStdout(utf8.encode('ok'));
        await Future<void>.delayed(Duration.zero);

        expect(session.state, isNot(isA<SessionFailed>()));
        expect(terminal.written.join(), contains('ok'));
      },
    );

    test(
      '3. stdout and stderr use independent decoders -- interleaving split '
      'multi-byte characters on both streams must not corrupt either',
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's3',
          serverId: 'srv3',
          shell: shell,
          terminal: terminal,
        );

        await session.start();

        // stdout: 'é' = [0xC3, 0xA9]. stderr: '€' (U+20AC) = [0xE2, 0x82, 0xAC].
        // Interleaved so a single shared decoder instance would see
        // [0xC3, 0xE2, 0x82, 0xA9, 0xAC] and produce garbage on both sides.
        shell.pushStdout(const [0xC3]);
        await Future<void>.delayed(Duration.zero);
        shell.pushStderr(const [0xE2, 0x82]);
        await Future<void>.delayed(Duration.zero);
        shell.pushStdout(const [0xA9]);
        await Future<void>.delayed(Duration.zero);
        shell.pushStderr(const [0xAC]);
        await Future<void>.delayed(Duration.zero);

        final all = terminal.written.join();
        expect(all, contains('é'));
        expect(all, contains('€'));
        expect(all, isNot(contains('�')));
      },
    );

    test(
      '4. issues a corrective resize with the CURRENT terminal geometry on '
      'start(), even though no onResize event is ever emitted (the '
      'layout-already-happened race)',
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort(
          initialGeometry: const TerminalGeometry(columns: 100, rows: 40),
        );
        final session = DefaultTerminalSession(
          sessionId: 's4',
          serverId: 'srv4',
          shell: shell,
          terminal: terminal,
        );

        await session.start();
        await Future<void>.delayed(Duration.zero);

        expect(
          shell.resizes,
          contains(const TerminalGeometry(columns: 100, rows: 40)),
        );
      },
    );

    test('5. forwards terminal.onInput to shell.write as UTF-8 bytes', () async {
      final shell = FakeSshShell();
      final terminal = FakeTerminalPort();
      final session = DefaultTerminalSession(
        sessionId: 's5',
        serverId: 'srv5',
        shell: shell,
        terminal: terminal,
      );

      await session.start();

      terminal.pushInput('ls\n');
      await Future<void>.delayed(Duration.zero);

      final decodedWrites = shell.writes.map(utf8.decode).toList();
      expect(decodedWrites, contains('ls\n'));
    });

    test(
      '6a. sendText delivers raw text to the shell via non-bracketed input '
      '(never pasteText) and does NOT append a newline',
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's6a',
          serverId: 'srv6a',
          shell: shell,
          terminal: terminal,
        );

        await session.start();
        await session.sendText('ls -la');
        await Future<void>.delayed(Duration.zero);

        // R13: sendText/sendCommand must never go through pasteText. Whether
        // the implementation routes through terminal.writeInput first or
        // writes to the shell directly is an internal choice -- what matters
        // is observable: no bracketed paste, and the shell receives exactly
        // the raw text with no newline appended.
        expect(terminal.pasteTextCalls, isEmpty);

        final sentText = shell.writes.map(utf8.decode).join();
        expect(sentText, 'ls -la');
        expect(sentText, isNot(endsWith('\n')));
      },
    );

    // NOTE: docs/foundation-design.md's abstract signature is
    // `sendCommand(QuickCommand command)`, but lib/domain/session/
    // terminal_session.dart (already written) declares
    // `sendCommand(String command)` -- a simpler, equally-safe design that
    // never routes through a QuickCommand model at the session layer at all.
    // This test targets the real, already-declared interface.
    test(
      '6b. sendCommand appends a newline and NEVER uses pasteText '
      "(bracketed paste would turn a trailing '\\n' into literal text under "
      "bash's bracketed-paste mode, and the command would never run)",
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's6b',
          serverId: 'srv6b',
          shell: shell,
          terminal: terminal,
        );

        await session.start();
        await session.sendCommand('ls -la');
        await Future<void>.delayed(Duration.zero);

        expect(terminal.pasteTextCalls, isEmpty);

        final sentText = shell.writes.map(utf8.decode).join();
        expect(sentText, 'ls -la\n');
      },
    );

    test(
      '7. debounces and de-duplicates a resize burst, delivering '
      'substantially fewer wire resizes than events emitted, with the LAST '
      'geometry as the one that reaches the shell',
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's7',
          serverId: 'srv7',
          shell: shell,
          terminal: terminal,
        );

        await session.start();
        await Future<void>.delayed(Duration.zero);
        // Drop the corrective start() resize so only burst-driven resizes
        // are counted below.
        shell.resizes.clear();

        // Simulates the Android soft-keyboard show/hide animation: a rapid
        // burst of layout passes, some repeating identical geometry.
        final burst = <TerminalGeometry>[
          const TerminalGeometry(columns: 81, rows: 24),
          const TerminalGeometry(columns: 82, rows: 24),
          const TerminalGeometry(columns: 82, rows: 24), // duplicate
          const TerminalGeometry(columns: 82, rows: 24), // duplicate
          const TerminalGeometry(columns: 83, rows: 25),
          const TerminalGeometry(columns: 90, rows: 30),
        ];
        for (final geometry in burst) {
          terminal.pushResize(geometry);
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }

        // Wait comfortably past the documented ~100-150ms trailing debounce
        // window.
        await Future<void>.delayed(const Duration(milliseconds: 500));

        expect(shell.resizes.length, lessThan(burst.length));
        expect(shell.resizes, isNotEmpty);
        expect(
          shell.resizes.last,
          const TerminalGeometry(columns: 90, rows: 30),
        );
      },
    );

    test(
      '8. shell.done completing emits SessionClosed with the shell exit code',
      () async {
        final shell = FakeSshShell();
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's8',
          serverId: 'srv8',
          shell: shell,
          terminal: terminal,
        );

        final closed = expectLater(
          session.states,
          emitsThrough(
            isA<SessionClosed>().having(
              (s) => s.exitCode,
              'exitCode',
              7,
            ),
          ),
        );

        await session.start();
        shell.completeDone(exitCode: 7);

        await closed;
      },
    );

    test('9. dispose() is idempotent and never throws', () async {
      final shell = FakeSshShell();
      final terminal = FakeTerminalPort();
      final session = DefaultTerminalSession(
        sessionId: 's9',
        serverId: 'srv9',
        shell: shell,
        terminal: terminal,
      );

      await session.start();

      await expectLater(session.dispose(), completes);
      await expectLater(session.dispose(), completes);
    });

    test(
      "9b. dispose() never throws even when the underlying shell's close() "
      'throws',
      () async {
        final shell = FakeSshShell()
          ..closeError = StateError('socket already gone');
        final terminal = FakeTerminalPort();
        final session = DefaultTerminalSession(
          sessionId: 's9b',
          serverId: 'srv9b',
          shell: shell,
          terminal: terminal,
        );

        await session.start();

        await expectLater(session.dispose(), completes);
        expect(terminal.disposeCallCount, greaterThanOrEqualTo(1));
      },
    );
  });
}
