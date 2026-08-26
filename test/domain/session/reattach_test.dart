import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ssh_mobile_app/domain/models/terminal_geometry.dart';
import 'package:ssh_mobile_app/domain/session/default_terminal_session.dart';

import '../../fakes/fake_ports.dart';

void main() {
  test('reattach rebinds output and input to the NEW terminal port', () async {
    // A session outlives its route, so backing out of the terminal screen and
    // reopening it hands the session a brand-new TerminalPort. Without a rebind
    // the session keeps writing into the orphaned old emulator while the visible
    // one stays blank and its keystrokes go nowhere.
    final shell = FakeSshShell();
    final first = FakeTerminalPort();
    final session = DefaultTerminalSession(
      sessionId: 's', serverId: 'srv', shell: shell, terminal: first);
    await session.start();

    shell.pushStdout(Uint8List.fromList('before'.codeUnits));
    await Future<void>.delayed(Duration.zero);
    expect(first.written.join(), contains('before'));

    final second = FakeTerminalPort()
      ..geometry = const TerminalGeometry(columns: 111, rows: 44);
    await session.reattach(second);

    // Output now lands on the new port, not the old one.
    final oldCount = first.written.length;
    shell.pushStdout(Uint8List.fromList('after'.codeUnits));
    await Future<void>.delayed(Duration.zero);
    expect(second.written.join(), contains('after'));
    expect(first.written.length, oldCount,
        reason: 'the orphaned port must stop receiving output');

    // Input from the new port reaches the shell.
    shell.writes.clear();
    second.pushInput('x');
    await Future<void>.delayed(Duration.zero);
    expect(shell.writes.isNotEmpty, isTrue);

    // And the new port's geometry is pushed to the remote PTY.
    expect(shell.resizes.last,
        const TerminalGeometry(columns: 111, rows: 44));

    await session.dispose();
  });
}
