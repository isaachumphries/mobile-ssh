/// Sealed failure taxonomy. dartssh2 exceptions are mapped into these in exactly
/// one place (`Dartssh2Connector`), so no widget ever catches an `SSHError`.
sealed class SshFailure {
  const SshFailure();
  String get message;
}

final class HostUnreachable extends SshFailure {
  const HostUnreachable(this.host);
  final String host;
  @override
  String get message => 'Could not reach $host.';
}

final class ConnectTimeout extends SshFailure {
  const ConnectTimeout(this.phase);
  final String phase;
  @override
  String get message => 'Timed out during $phase.';
}

final class AuthRejected extends SshFailure {
  const AuthRejected(this.method);
  final String method;
  @override
  String get message => 'Authentication rejected ($method).';
}

final class HostKeyMismatch extends SshFailure {
  const HostKeyMismatch({required this.expected, required this.actual});
  final String expected;
  final String actual;
  @override
  String get message =>
      'HOST KEY CHANGED.\nExpected: $expected\nGot:      $actual\n'
      'This can mean the server was rebuilt — or that you are being '
      'intercepted. Connection refused.';
}

final class CredentialMissing extends SshFailure {
  const CredentialMissing(this.refId);
  final String refId;
  @override
  String get message => 'Stored credential is missing.';
}

final class ConnectionLost extends SshFailure {
  const ConnectionLost();
  @override
  String get message => 'Connection lost.';
}

/// Server ran out of channels (`MaxSessions`) or refused a PTY (`PermitTTY no`).
final class ShellOpenFailed extends SshFailure {
  const ShellOpenFailed(this.detail);
  final String detail;
  @override
  String get message => 'Server refused to open a shell: $detail';
}

final class ProtocolError extends SshFailure {
  const ProtocolError(this.detail);
  final String detail;
  @override
  String get message => 'SSH protocol error: $detail';
}

final class UnknownSshFailure extends SshFailure {
  const UnknownSshFailure(this.detail);
  final String detail;
  @override
  String get message => detail;
}
