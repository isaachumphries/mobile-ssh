enum CredentialKind { password, privateKey, privateKeyPassphrase }

/// An opaque handle to a secret. Contains no secret material, so it is safe to
/// persist and safe to log.
final class CredentialRef {
  const CredentialRef(this.id, this.kind);

  final String id;
  final CredentialKind kind;

  factory CredentialRef.fromJson(Map<String, Object?> json) => CredentialRef(
        json['id']! as String,
        CredentialKind.values.byName(json['kind']! as String),
      );

  Map<String, Object?> toJson() => {'id': id, 'kind': kind.name};

  @override
  bool operator ==(Object other) =>
      other is CredentialRef && other.id == id && other.kind == kind;

  @override
  int get hashCode => Object.hash(id, kind);
}
