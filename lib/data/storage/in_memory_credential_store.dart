import 'dart:math';

import '../../domain/models/credential_ref.dart';
import '../../domain/models/secret.dart';
import '../../domain/ports/credential_store.dart';

/// Vertical-slice implementation: credentials for a manually-entered connection
/// live only for the lifetime of the process and are never written anywhere.
///
/// Swapping this for a `flutter_secure_storage`-backed store when saved servers
/// arrive touches only this file, because both capabilities are behind ports.
final class InMemoryCredentialStore
    implements CredentialStore, CredentialResolver {
  /// The kind is stored alongside the material rather than assumed, so
  /// [listRefs] cannot mislabel every entry as a password.
  final _secrets = <String, (CredentialKind, Secret)>{};
  final _rand = Random.secure();

  String _newId() => List.generate(
        16,
        (_) => _rand.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();

  @override
  Future<CredentialRef> put(CredentialKind kind, Secret secret) async {
    final ref = CredentialRef(_newId(), kind);
    _secrets[ref.id] = (kind, secret);
    return ref;
  }

  @override
  Future<void> replace(CredentialRef ref, Secret secret) async {
    _secrets[ref.id]?.$2.wipe();
    _secrets[ref.id] = (ref.kind, secret);
  }

  @override
  Future<void> delete(CredentialRef ref) async {
    _secrets.remove(ref.id)?.$2.wipe();
  }

  @override
  Future<bool> exists(CredentialRef ref) async => _secrets.containsKey(ref.id);

  @override
  Future<List<CredentialRef>> listRefs() async =>
      _secrets.entries.map((e) => CredentialRef(e.key, e.value.$1)).toList();

  @override
  Future<Secret> resolve(CredentialRef ref) async {
    final entry = _secrets[ref.id];
    if (entry == null) throw StateError('credential-missing');
    return entry.$2;
  }
}
