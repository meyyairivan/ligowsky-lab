// The repository implementations every test runs against (gate A3, row 1), and the rounds the Swift tests use.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/tools/storage_timing.dart';
import 'package:trap_data/trap_data.dart';

/// One implementation of [RoundRepository] under test.
final class Store {
  /// An implementation called [name]; [open] gives a new, empty repository that is closed when the test ends.
  const Store(this.name, this.open);

  /// The name in the test output.
  final String name;

  /// A new, empty repository.
  final Future<RoundRepository> Function() open;
}

/// Every implementation. A test written with `for (final store in stores)` runs once against each.
final List<Store> stores = [
  Store('in memory', () async => InMemoryRoundRepository()),
  Store('drift', () async {
    final repo = DriftRoundRepository(TrapDatabase.inMemory());
    addTearDown(repo.close);
    return repo;
  }),
];

/// A new folder for a test's files, removed when the test ends.
Directory tempFolder(String name) {
  final dir = Directory.systemTemp.createTempSync('trap_data-$name-');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

/// The round the Swift tests call `sample(n)`.
Round sample(int n) {
  final r = Round(id: 'r$n', createdAt: '2026-10-2${n}T07:00:00.000Z', date: '2026-10-2$n', startTime: '09:00');
  r.directions[0] = Direction.left;
  r.results[0] = TargetResult.hitFirst;
  r.firstShot[0] = 0.7;
  r.sessionId = '2026102$n-0900-USR';
  return r;
}

/// The golden fixture folder of the Swift package, read in place (fixed decision 8).
const fixtureFolder = '../../../Packages/TrapCore/Tests/TrapCoreTests/Fixtures';

/// The seven rounds of the golden fixture `rounds.json`, with the document the JavaScript wrote for each.
List<({Round round, Map<String, Object?> doc})> goldenRounds() {
  final file = File('$fixtureFolder/rounds.json');
  if (!file.existsSync()) fail('Missing fixture rounds.json at ${file.absolute.path}');
  return [
    for (final fx in (jsonDecode(file.readAsStringSync()) as List<Object?>).cast<Map<String, Object?>>())
      (
        round: RoundDocument.round(
          (fx['round']! as Map<String, Object?>)['id']! as String,
          fx['round']! as Map<String, Object?>,
        ),
        doc: fx['doc']! as Map<String, Object?>,
      ),
  ];
}

/// [count] different valid rounds for volume tests (the rounds of the timing tool).
List<Round> manyRounds(int count) => timingRounds(count);

/// JSON equality: numbers by value (2 equals 2.0), lists and objects element by element.
bool jsonEquals(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !jsonEquals(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}
