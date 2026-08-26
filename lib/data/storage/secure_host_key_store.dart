import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/ports/host_key_store.dart';

/// Pinned fingerprints, one entry per "host:port".
///
/// Fingerprints are public data — this uses secure storage for tamper-resistance,
/// not confidentiality.
final class SecureHostKeyStore implements HostKeyStore {
  SecureHostKeyStore(this._storage);

  final FlutterSecureStorage _storage;

  static String _key(String hostPort) => 'hostkey::$hostPort';

  @override
  Future<String?> fingerprintFor(String hostPort) =>
      _storage.read(key: _key(hostPort));

  @override
  Future<void> pin(String hostPort, String fingerprint) =>
      _storage.write(key: _key(hostPort), value: fingerprint);
}
