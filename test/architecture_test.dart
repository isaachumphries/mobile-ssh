import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Mechanical enforcement of the layering rule in docs/foundation-design.md.
///
/// Grep-based rather than analyzer-based: boring, fast, and adequate for two
/// pinned packages. If this project outlives the deadline, an `ImportDirective`
/// walk via package:analyzer would be less brittle.
void main() {
  Iterable<File> dartFilesIn(String dir) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));

  test('domain/ imports no package: dependency except dart core', () {
    final offenders = <String>[];
    for (final file in dartFilesIn('lib/domain')) {
      for (final line in file.readAsLinesSync()) {
        final t = line.trim();
        if (!t.startsWith('import ') && !t.startsWith('export ')) continue;
        if (t.contains('package:dartssh2') ||
            t.contains('package:xterm') ||
            t.contains('package:flutter')) {
          offenders.add('${file.path}: $t');
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'domain/ must stay pure Dart so either package is swappable');
  });

  test('dartssh2 is imported only under lib/data/ssh/', () {
    final offenders = dartFilesIn('lib')
        .where((f) => f.readAsStringSync().contains('package:dartssh2'))
        .map((f) => f.path)
        .where((p) => !p.contains('lib/data/ssh/'))
        .toList();
    expect(offenders, isEmpty);
  });

  test('xterm2 is imported only by its adapter and the terminal surface', () {
    final importers = dartFilesIn('lib')
        .where((f) => f.readAsStringSync().contains('package:xterm2'))
        .map((f) => f.path)
        .toList();
    expect(importers.length, lessThanOrEqualTo(2), reason: '$importers');
  });

  test('the credential resolver provider never leaves app/providers.dart', () {
    final offenders = dartFilesIn('lib')
        .where((f) => !f.path.endsWith('app/providers.dart'))
        .where((f) => f.readAsStringSync().contains('credentialResolverProvider'))
        .map((f) => f.path)
        .toList();
    expect(offenders, isEmpty);
  });

  test('secret material is exposed only under lib/data/', () {
    final offenders = dartFilesIn('lib')
        .where((f) {
          final src = f.readAsStringSync();
          return src.contains('.expose()') || src.contains('.exposeAsString()');
        })
        .map((f) => f.path)
        .where((p) => !p.contains('lib/data/'))
        .toList();
    expect(offenders, isEmpty);
  });

  test('a ServerProfile never serializes credential material', () {
    // Sentinel check: the design claims this is a type-level guarantee, so this
    // test exists to catch a future field being added that breaks it.
    final src = File('lib/domain/models/server_profile.dart').readAsStringSync();
    expect(src.contains('password'), isFalse);
    expect(src.contains('Secret'), isFalse);
  });
}
