import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/ssh/dartssh2_connector.dart';
import '../data/storage/in_memory_credential_store.dart';
import '../data/storage/secure_host_key_store.dart';
import '../domain/models/credential_ref.dart';
import '../domain/models/secret.dart';
import '../domain/ports/credential_store.dart';
import '../domain/ports/host_key_store.dart';
import '../domain/ports/ssh_connector.dart';
import '../domain/session/session_registry.dart';

final secureStorageProvider =
    Provider<FlutterSecureStorage>((ref) => const FlutterSecureStorage());

/// FILE-PRIVATE. Riverpod providers are ordinary top-level variables, so a public
/// name here would be reachable by every feature file that imports this one, and
/// "we just won't call it" is a convention rather than a control.
final _credentialBackingProvider =
    Provider<InMemoryCredentialStore>((ref) => InMemoryCredentialStore());

final _credentialResolverProvider =
    Provider<CredentialResolver>((ref) => ref.watch(_credentialBackingProvider));

/// Write-only facade.
///
/// Handing out the backing store directly would NOT be safe even typed as
/// `CredentialStore`: `InMemoryCredentialStore` implements both interfaces, and
/// Dart interface conformance is a property of the object, not of the static
/// type it is fetched through — so a widget could `as CredentialResolver` and
/// read every stored secret back. This facade's runtime type does not implement
/// `CredentialResolver`, so that downcast throws.
final class _CredentialStoreFacade implements CredentialStore {
  _CredentialStoreFacade(this._backing);
  final CredentialStore _backing;

  @override
  Future<CredentialRef> put(CredentialKind kind, Secret secret) =>
      _backing.put(kind, secret);
  @override
  Future<void> replace(CredentialRef ref, Secret secret) =>
      _backing.replace(ref, secret);
  @override
  Future<void> delete(CredentialRef ref) => _backing.delete(ref);
  @override
  Future<bool> exists(CredentialRef ref) => _backing.exists(ref);
  @override
  Future<List<CredentialRef>> listRefs() => _backing.listRefs();
}

final credentialStoreProvider = Provider<CredentialStore>(
    (ref) => _CredentialStoreFacade(ref.watch(_credentialBackingProvider)));

final hostKeyStoreProvider = Provider<HostKeyStore>(
    (ref) => SecureHostKeyStore(ref.watch(secureStorageProvider)));

final sshConnectorProvider = Provider<SshConnector>((ref) => Dartssh2Connector(
      resolver: ref.watch(_credentialResolverProvider),
      hostKeys: ref.watch(hostKeyStoreProvider),
    ));

/// App-scoped, NOT autoDispose: sessions must outlive the route. A Navigator pop
/// would otherwise kill a live SSH socket merely because the user navigated
/// away, and later health polling needs connections that outlive screens.
final sessionRegistryProvider = Provider<SessionRegistry>((ref) {
  final registry = SessionRegistry(connector: ref.watch(sshConnectorProvider));
  ref.onDispose(registry.disposeAll);
  return registry;
});
