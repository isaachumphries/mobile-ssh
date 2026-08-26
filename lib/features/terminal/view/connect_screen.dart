import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../domain/models/credential_ref.dart';
import '../../../domain/models/secret.dart';
import '../../../domain/models/server_profile.dart';
import '../../../domain/models/ssh_auth_method.dart';
import 'terminal_screen.dart';

/// Vertical slice: one manually-entered connection. No saved-server list yet.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '22');
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _privateKey = TextEditingController();
  bool _useKey = false;
  bool _busy = false;

  @override
  void dispose() {
    // Clear credential-bearing controllers explicitly: Secret.wipe() cannot
    // reach the String these hold.
    _password.clear();
    _privateKey.clear();
    for (final c in [_host, _port, _user, _password, _privateKey]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() => _busy = true);
    try {
      final store = ref.read(credentialStoreProvider);

      // Credential material goes straight into the store and is referenced by an
      // opaque id from here on. Nothing credential-shaped enters ServerProfile.
      final SshAuthMethod auth;
      if (_useKey) {
        final ref0 = await store.put(
            CredentialKind.privateKey, Secret.fromString(_privateKey.text));
        auth = PrivateKeyAuth(keyRef: ref0);
      } else {
        final ref0 = await store.put(
            CredentialKind.password, Secret.fromString(_password.text));
        auth = PasswordAuth(passwordRef: ref0);
      }
      _password.clear();
      _privateKey.clear();

      final profile = ServerProfile(
        id: 'manual',
        label: _host.text,
        host: _host.text.trim(),
        port: int.tryParse(_port.text.trim()) ?? 22,
        username: _user.text.trim(),
        auth: auth,
      );

      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TerminalScreen(profile: profile),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Connect')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _host,
            decoration: const InputDecoration(
                labelText: 'Host', hintText: '192.168.1.10'),
            autocorrect: false,
            enableSuggestions: false,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _port,
            decoration: const InputDecoration(labelText: 'Port'),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _user,
            decoration: const InputDecoration(labelText: 'Username'),
            autocorrect: false,
            enableSuggestions: false,
          ),
          const SizedBox(height: 20),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Password')),
              ButtonSegment(value: true, label: Text('Private key')),
            ],
            selected: {_useKey},
            onSelectionChanged: (s) => setState(() => _useKey = s.first),
          ),
          const SizedBox(height: 12),
          if (_useKey)
            TextField(
              controller: _privateKey,
              decoration: const InputDecoration(
                labelText: 'Private key (PEM)',
                hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
              ),
              maxLines: 6,
              autocorrect: false,
              enableSuggestions: false,
            )
          else
            TextField(
              controller: _password,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _connect,
            child: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Connect'),
          ),
        ],
      ),
    );
  }
}
