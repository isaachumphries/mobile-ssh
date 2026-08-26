import 'credential_ref.dart';

/// Auth variants, sealed so that adding a method (agent forwarding,
/// keyboard-interactive) is an additive change the compiler will point at every
/// site that must handle it — versus a `bool useKey` that silently does the
/// wrong thing in the three places you forgot.
///
/// Key-based auth is a first-class variant, not a flag on password auth.
sealed class SshAuthMethod {
  const SshAuthMethod();

  Map<String, Object?> toJson();

  static SshAuthMethod fromJson(Map<String, Object?> json) {
    switch (json['type']) {
      case 'password':
        return PasswordAuth(
          passwordRef: CredentialRef.fromJson(
              (json['passwordRef']! as Map).cast<String, Object?>()),
        );
      case 'privateKey':
        final pass = json['passphraseRef'];
        return PrivateKeyAuth(
          keyRef: CredentialRef.fromJson(
              (json['keyRef']! as Map).cast<String, Object?>()),
          passphraseRef: pass == null
              ? null
              : CredentialRef.fromJson((pass as Map).cast<String, Object?>()),
        );
      default:
        throw ArgumentError('Unknown auth type: ${json['type']}');
    }
  }
}

final class PasswordAuth extends SshAuthMethod {
  const PasswordAuth({required this.passwordRef});
  final CredentialRef passwordRef;

  @override
  Map<String, Object?> toJson() =>
      {'type': 'password', 'passwordRef': passwordRef.toJson()};
}

final class PrivateKeyAuth extends SshAuthMethod {
  const PrivateKeyAuth({required this.keyRef, this.passphraseRef});
  final CredentialRef keyRef;
  final CredentialRef? passphraseRef;

  @override
  Map<String, Object?> toJson() => {
        'type': 'privateKey',
        'keyRef': keyRef.toJson(),
        if (passphraseRef != null) 'passphraseRef': passphraseRef!.toJson(),
      };
}
