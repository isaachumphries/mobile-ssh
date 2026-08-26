import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

import '../../domain/models/server_profile.dart';
import '../../domain/models/ssh_auth_method.dart';
import '../../domain/models/ssh_failure.dart';
import '../../domain/ports/credential_store.dart';
import '../../domain/ports/host_key_store.dart';
import '../../domain/ports/ssh_connection.dart';
import '../../domain/ports/ssh_connector.dart';
import 'dartssh2_connection.dart';

/// The only object holding a [CredentialResolver]. Credential material is read
/// here, handed to dartssh2, and allowed to go out of scope — never stored on a
/// field, never logged, never returned.
final class Dartssh2Connector implements SshConnector {
  Dartssh2Connector({
    required CredentialResolver resolver,
    required HostKeyStore hostKeys,
  })  : _resolver = resolver,
        _hostKeys = hostKeys;

  final CredentialResolver _resolver;
  final HostKeyStore _hostKeys;

  @override
  Future<SshConnection> connect(
    ServerProfile profile, {
    required Future<bool> Function(String hostPort, String fingerprint)
        onFirstSeenHostKey,
    Duration connectTimeout = const Duration(seconds: 15),
    Duration handshakeTimeout = const Duration(seconds: 15),
    Duration authTimeout = const Duration(seconds: 30),
  }) async {
    final hostPort = '${profile.host}:${profile.port}';
    SSHSocket socket;
    try {
      socket = await SSHSocket.connect(profile.host, profile.port,
          timeout: connectTimeout);
    } on SocketException {
      throw HostUnreachable(profile.host);
    } on TimeoutException {
      throw const ConnectTimeout('connect');
    }

    // Host key verification. dartssh2 accepts ANY host key when onVerifyHostKey
    // is null, even though disableHostkeyVerification defaults to false
    // (ssh_transport.dart:1783 -> `onVerifyHostKey != null ? ... : true`). So
    // this handler is not optional hardening; without it there is no
    // verification at all. The fingerprint arrives already formatted as
    // OpenSSH-style "SHA256:<base64>".
    HostKeyMismatch? mismatch;
    Future<bool> verify(String type, List<int> fingerprintBytes) async {
      final fingerprint = utf8.decode(fingerprintBytes);
      final pinned = await _hostKeys.fingerprintFor(hostPort);
      if (pinned == null) {
        final accepted = await onFirstSeenHostKey(hostPort, fingerprint);
        if (accepted) await _hostKeys.pin(hostPort, fingerprint);
        return accepted;
      }
      if (pinned == fingerprint) return true;
      mismatch = HostKeyMismatch(expected: pinned, actual: fingerprint);
      return false; // dartssh2 raises SSHHostkeyError and closes the transport.
    }

    final auth = profile.auth;
    SSHClient client;
    try {
      client = SSHClient(
        socket,
        username: profile.username,
        // All three timeouts set explicitly: handshakeTimeout and authTimeout
        // default to null in dartssh2, i.e. no timeout, which turns a firewalled
        // port into an infinite spinner with no error.
        handshakeTimeout: handshakeTimeout,
        authTimeout: authTimeout,
        onVerifyHostKey: verify,
        identities: switch (auth) {
          PrivateKeyAuth() => await _loadKeyPairs(auth),
          PasswordAuth() => null,
        },
        onPasswordRequest: switch (auth) {
          PasswordAuth(:final passwordRef) => () async {
              final secret = await _resolver.resolve(passwordRef);
              return secret.exposeAsString();
            },
          PrivateKeyAuth() => null,
        },
      );
      await client.authenticated;
    } on SSHAuthFailError {
      await socket.close();
      throw AuthRejected(switch (auth) {
        PasswordAuth() => 'password',
        PrivateKeyAuth() => 'publickey',
      });
    } on SSHAuthAbortError catch (e) {
      await socket.close();
      if (mismatch != null) throw mismatch!;
      throw UnknownSshFailure('${e.reason ?? e}');
    } on SSHHostkeyError {
      await socket.close();
      throw mismatch ?? const UnknownSshFailure('Host key rejected.');
    } on SSHStateError catch (e) {
      await socket.close();
      throw ProtocolError('$e');
    } on SSHPacketError catch (e) {
      await socket.close();
      throw ProtocolError('$e');
    } on SSHDisconnectError catch (e) {
      await socket.close();
      throw UnknownSshFailure(e.message);
    } on TimeoutException {
      await socket.close();
      throw const ConnectTimeout('handshake or authentication');
    } on StateError {
      await socket.close();
      throw CredentialMissing(switch (auth) {
        PasswordAuth(:final passwordRef) => passwordRef.id,
        PrivateKeyAuth(:final keyRef) => keyRef.id,
      });
    }

    return Dartssh2Connection(
      connectionId: '${profile.id}-${DateTime.now().microsecondsSinceEpoch}',
      serverId: profile.id,
      client: client,
    );
  }

  Future<List<SSHKeyPair>> _loadKeyPairs(PrivateKeyAuth auth) async {
    final keySecret = await _resolver.resolve(auth.keyRef);
    final passphrase = auth.passphraseRef == null
        ? null
        : (await _resolver.resolve(auth.passphraseRef!)).exposeAsString();
    return SSHKeyPair.fromPem(keySecret.exposeAsString(), passphrase);
  }
}
