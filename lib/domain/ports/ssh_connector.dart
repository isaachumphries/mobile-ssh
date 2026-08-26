import '../models/server_profile.dart';
import 'ssh_connection.dart';

abstract interface class SshConnector {
  /// Resolves credentials internally via `CredentialResolver`, then connects and
  /// authenticates. Note there is no parameter here through which a caller could
  /// pass a secret.
  ///
  /// THREE timeouts, because dartssh2 has three and two of them default to null.
  /// A socket that connects but never finishes key exchange otherwise hangs
  /// forever with no error and no log line.
  /// [onFirstSeenHostKey] is asked to confirm a host key that has never been
  /// seen for this host:port. Threaded per call rather than held in a shared
  /// mutable slot, so that concurrent connections cannot misroute each other's
  /// confirmation prompt once a multi-server dashboard exists.
  Future<SshConnection> connect(
    ServerProfile profile, {
    required Future<bool> Function(String hostPort, String fingerprint)
        onFirstSeenHostKey,
    Duration connectTimeout = const Duration(seconds: 15),
    Duration handshakeTimeout = const Duration(seconds: 15),
    Duration authTimeout = const Duration(seconds: 30),
  });
}
