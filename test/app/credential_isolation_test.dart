import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ssh_mobile_app/app/providers.dart';
import 'package:ssh_mobile_app/domain/models/credential_ref.dart';
import 'package:ssh_mobile_app/domain/models/secret.dart';
import 'package:ssh_mobile_app/domain/ports/credential_store.dart';

void main() {
  test('credentialStoreProvider cannot be downcast to a CredentialResolver', () {
    // Regression test for the read/write split. Handing out the backing store
    // directly would leak read access even when typed as CredentialStore,
    // because Dart interface conformance is a property of the object, not of
    // the static type it is fetched through.
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final store = container.read(credentialStoreProvider);

    expect(store, isA<CredentialStore>());
    expect(store, isNot(isA<CredentialResolver>()),
        reason: 'the UI-facing store must not carry the read capability');
  });

  test('the write side can store and delete without ever reading back', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final store = container.read(credentialStoreProvider);
    final ref = await store.put(
        CredentialKind.password, Secret.fromString('hunter2'));

    expect(await store.exists(ref), isTrue);
    await store.delete(ref);
    expect(await store.exists(ref), isFalse);
  });

  test('Secret redacts in toString so it cannot leak into a log or error', () {
    expect(Secret.fromString('hunter2').toString(), 'Secret(<redacted>)');
    expect(Secret.fromString('hunter2').toString(), isNot(contains('hunter2')));
  });
}
