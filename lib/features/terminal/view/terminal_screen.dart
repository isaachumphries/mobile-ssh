import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data/terminal/xterm2_terminal_adapter.dart';
import '../../../domain/models/server_profile.dart';
import '../../../domain/models/credential_ref.dart';
import '../../../domain/models/ssh_auth_method.dart';
import '../../../domain/models/ssh_failure.dart';
import '../../../domain/session/terminal_session.dart';
import '../../../domain/session/terminal_session_state.dart';
import '../widgets/key_accessory_bar.dart';
import '../widgets/quick_command_bar.dart';
import '../widgets/terminal_surface.dart';

class TerminalScreen extends ConsumerStatefulWidget {
  const TerminalScreen({super.key, required this.profile});

  final ServerProfile profile;

  @override
  ConsumerState<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends ConsumerState<TerminalScreen> {
  /// The adapter is created here because it must exist before the terminal view
  /// lays out. The SSH piping itself lives in DefaultTerminalSession, not here —
  /// this widget never touches a stream.
  final _adapter = Xterm2TerminalAdapter();
  final _focus = FocusNode();

  TerminalSession? _session;
  SshFailure? _failure;
  bool _connecting = true;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  /// Fail-closed host-key confirmation, bound to THIS screen's context and passed
  /// per connect call rather than parked in a shared mutable slot.
  Future<bool> _confirmHostKey(String hostPort, String fingerprint) async {
      if (!mounted) return false;
      return await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: const Text('First connection'),
              content: SelectableText(
                'Unrecognised host $hostPort.\n\nFingerprint:\n$fingerprint\n\n'
                'Verify this matches the server before accepting. It will be '
                'pinned, and a future mismatch will be refused.',
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Trust')),
              ],
            ),
          ) ??
          false;
  }

  Future<void> _connect() async {
    try {
      final registry = ref.read(sessionRegistryProvider);
      final session = await registry.acquire(
        widget.profile,
        terminal: _adapter,
        onFirstSeenHostKey: _confirmHostKey,
      );
      await _evictCredentials();
      if (!mounted) return;
      setState(() {
        _session = session;
        _connecting = false;
      });
    } on SshFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _failure = f;
        _connecting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _failure = UnknownSshFailure('$e');
        _connecting = false;
      });
    }
  }

  /// Credential material is only needed for the handshake. Dropping it once the
  /// connection is up keeps a password or PEM from sitting unwiped in a
  /// heap-reachable buffer for the life of the process.
  ///
  /// Explicit tradeoff: this is why auto-reconnect (deferred, see
  /// docs/android-risks.md Tier C) will need to re-prompt rather than silently
  /// re-resolve. That is the intended behaviour, not an oversight.
  Future<void> _evictCredentials() async {
    final store = ref.read(credentialStoreProvider);
    final refs = <CredentialRef>[
      ...switch (widget.profile.auth) {
        PasswordAuth(:final passwordRef) => [passwordRef],
        PrivateKeyAuth(:final keyRef, :final passphraseRef) => [
            keyRef,
            ?passphraseRef,
          ],
      },
    ];
    for (final r in refs) {
      await store.delete(r);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    // Session lifetime belongs to the registry, not this route: leaving the
    // screen must not kill the SSH connection. Release is explicit, via the
    // Disconnect action.
    super.dispose();
  }

  Future<void> _disconnect() async {
    await ref.read(sessionRegistryProvider).release(widget.profile.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.profile.label.isEmpty
            ? widget.profile.host
            : widget.profile.label),
        actions: [
          if (session != null)
            StreamBuilder<TerminalSessionState>(
              stream: session.states,
              initialData: session.state,
              builder: (_, snap) => _StatusChip(state: snap.data),
            ),
          IconButton(
            tooltip: 'Disconnect',
            onPressed: _disconnect,
            icon: const Icon(Icons.link_off),
          ),
        ],
      ),
      body: SafeArea(
        child: switch ((_connecting, _failure, session)) {
          (true, _, _) => const Center(child: CircularProgressIndicator()),
          (_, final SshFailure f, _) => _FailureView(failure: f),
          (_, _, final TerminalSession s) => Column(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _focus.requestFocus,
                    child: TerminalSurface(adapter: _adapter, focusNode: _focus),
                  ),
                ),
                QuickCommandBar(onRun: s.sendCommand),
                KeyAccessoryBar(
                  onKey: (key, {bool ctrl = false}) =>
                      s.sendKey(key, ctrl: ctrl),
                ),
              ],
            ),
          _ => const SizedBox.shrink(),
        },
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({this.state});
  final TerminalSessionState? state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      SessionRunning() => ('live', Colors.green),
      SessionStarting() => ('…', Colors.orange),
      SessionClosed(:final exitCode) => ('closed${exitCode == null ? '' : ' ($exitCode)'}', Colors.grey),
      SessionFailed() => ('failed', Colors.red),
      _ => ('', Colors.grey),
    };
    if (label.isEmpty) return const SizedBox.shrink();
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Text(label, style: TextStyle(color: color, fontSize: 12)),
      ),
    );
  }
}

class _FailureView extends StatelessWidget {
  const _FailureView({required this.failure});
  final SshFailure failure;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline,
                  size: 40, color: Theme.of(context).colorScheme.error),
              const SizedBox(height: 12),
              SelectableText(failure.message, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}
