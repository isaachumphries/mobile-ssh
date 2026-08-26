import '../models/credential_ref.dart';
import '../models/secret.dart';

/// WRITE side. UI may hold this — it can store and delete, but never read back.
abstract interface class CredentialStore {
  Future<CredentialRef> put(CredentialKind kind, Secret secret);
  Future<void> replace(CredentialRef ref, Secret secret);
  Future<void> delete(CredentialRef ref);
  Future<bool> exists(CredentialRef ref);
  Future<List<CredentialRef>> listRefs();
}

/// READ side. Injected into exactly one object (the SSH connector) and
/// unreachable from any widget. Split from [CredentialStore] so that read
/// capability can be withheld — ~10 extra lines for a hard guarantee.
abstract interface class CredentialResolver {
  Future<Secret> resolve(CredentialRef ref);
}
