/// Pinned host-key fingerprints, keyed by "host:port".
///
/// Fingerprints are public data, so this is about tamper-resistance rather than
/// confidentiality. Exists because dartssh2 accepts ANY host key when
/// `onVerifyHostKey` is null — see `Dartssh2Connector` for the full note.
abstract interface class HostKeyStore {
  Future<String?> fingerprintFor(String hostPort);
  Future<void> pin(String hostPort, String fingerprint);
}
