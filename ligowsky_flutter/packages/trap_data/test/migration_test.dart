// Gate A3, row 8 and build item 1: schema version 1 with a migration test harness.
//
// The harness: a database file is written with one schema, closed, and opened with another; the tests then read
// SQLite's own tables (sqlite_master, PRAGMA table_info, PRAGMA user_version) and the rounds through the
// repository. Version 2 here is a dummy: one more column and its index, nothing the app uses.

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_data/trap_data.dart';

import 'support/stores.dart';

/// Version 2 for the test: the steps of this release plus one more.
final dummyV2 = TrapSchema([
  ...TrapSchema.current.steps,
  ["ALTER TABLE rounds ADD COLUMN dummy TEXT NOT NULL DEFAULT 'none'", 'CREATE INDEX rounds_dummy ON rounds (dummy)'],
]);

/// A version 2 whose second statement fails.
final brokenV2 = TrapSchema([
  ...TrapSchema.current.steps,
  [
    "ALTER TABLE rounds ADD COLUMN dummy TEXT NOT NULL DEFAULT 'none'",
    'CREATE INDEX rounds_dummy ON no_such_table (dummy)',
  ],
]);

/// What SQLite says the database is: version, columns of `rounds`, and every table and index with its SQL.
Future<({int version, List<String> columns, Map<String, String> objects})> describe(TrapDatabase db) async {
  final version = (await db.customSelect('PRAGMA user_version').getSingle()).data.values.first! as int;
  final columns = [
    for (final row in await db.customSelect('PRAGMA table_info(rounds)').get())
      '${row.data['name']} ${row.data['type']}${row.data['notnull'] == 1 ? ' NOT NULL' : ''}${row.data['pk'] == 1 ? ' PRIMARY KEY' : ''}',
  ];
  final objects = {
    for (final row
        in await db
            .customSelect("SELECT type, name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY name")
            .get())
      '${row.data['type']} ${row.data['name']}': '${row.data['sql']}'.replaceAll(RegExp(r'\s+'), ' '),
  };
  return (version: version, columns: columns, objects: objects);
}

void main() {
  // these tests open one file several times, one after the other
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('schema version 1 is exactly this (changing it needs a new step, not an edit)', () async {
    final db = TrapDatabase.inMemory();
    addTearDown(db.close);
    final d = await describe(db);
    expect(TrapSchema.current.version, 1);
    expect(d.version, 1);
    expect(d.columns, [
      'id TEXT NOT NULL PRIMARY KEY',
      'created_at TEXT NOT NULL',
      'updated_at TEXT NOT NULL',
      'date TEXT NOT NULL',
      'scheme INTEGER NOT NULL',
      'type TEXT NOT NULL',
      'session_id TEXT NOT NULL',
      'place TEXT NOT NULL',
      'score INTEGER NOT NULL',
      'recorded INTEGER NOT NULL',
      'document TEXT NOT NULL',
    ]);
    expect(
      d.objects.keys.toList(),
      [
        'table rounds',
        'index rounds_created_at',
        'index rounds_date',
        'index rounds_place',
        'index rounds_recorded',
        'index rounds_score',
      ]..sort((a, b) => a.split(' ')[1].compareTo(b.split(' ')[1])),
    );
    expect(d.objects['index rounds_created_at'], 'CREATE INDEX rounds_created_at ON rounds (created_at, id)');
    for (final column in ['date', 'score', 'recorded', 'place']) {
      expect(d.objects['index rounds_$column'], 'CREATE INDEX rounds_$column ON rounds ($column)');
    }
    final sqlite = (await db.customSelect('SELECT sqlite_version() AS v').getSingle()).data['v'];
    // ignore: avoid_print
    print('SQLite $sqlite');
    // ignore: avoid_print
    print('v1: ${d.columns.length} columns, ${d.objects.length - 1} indexes; user_version ${d.version}');
  });

  test('the list query and the date filter use their indexes', () async {
    final db = TrapDatabase.inMemory();
    addTearDown(db.close);
    Future<String> plan(String sql) async =>
        [for (final row in await db.customSelect('EXPLAIN QUERY PLAN $sql').get()) row.data['detail']].join(' | ');
    final list = await plan('SELECT id FROM rounds ORDER BY created_at DESC, id DESC LIMIT 50');
    expect(list, contains('rounds_created_at'));
    expect(list, isNot(contains('TEMP B-TREE')), reason: 'no sort step: $list');
    expect(
      await plan("SELECT id FROM rounds WHERE date >= '2026-01-01' AND date <= '2026-12-31'"),
      contains('rounds_date'),
    );
  });

  test('migration from v1 to a dummy v2: the rounds are kept, the new column and index are there', () async {
    final file = TrapDatabase.fileIn(tempFolder('migration'));
    final rounds = manyRounds(40);

    final v1 = TrapDatabase.openHere(file);
    await DriftRoundRepository(v1).saveMany(rounds);
    final before = await describe(v1);
    await v1.close();
    expect(before.version, 1);

    final v2 = TrapDatabase.openHere(file, schema: dummyV2);
    final repo = DriftRoundRepository(v2);
    final after = await describe(v2);
    expect(after.version, 2);
    expect(after.columns, [...before.columns, 'dummy TEXT NOT NULL']);
    expect(after.objects.keys.toSet().difference(before.objects.keys.toSet()), {'index rounds_dummy'});
    expect(await repo.fetchAll(), rounds.reversed.toList(), reason: 'every round, field for field');
    expect(await repo.fetchSummaries(limit: 5), [for (final r in rounds.reversed.take(5)) RoundSummary.of(r)]);
    final dummy = await v2.customSelect('SELECT DISTINCT dummy FROM rounds').get();
    expect([for (final row in dummy) row.data['dummy']], ['none'], reason: 'old rows get the default');
    // the repository of this release still reads and writes a v2 file's rows
    await repo.save(sample(1));
    expect(await repo.count(), 41);
    await v2.close();

    // a file migrated from v1 and a file created as v2 are the same database
    final fresh = TrapDatabase.inMemory(schema: dummyV2);
    addTearDown(fresh.close);
    final migrated = TrapDatabase.openHere(file, schema: dummyV2);
    addTearDown(migrated.close);
    final a = await describe(migrated), b = await describe(fresh);
    expect(a.version, b.version);
    expect(a.columns, b.columns);
    expect(a.objects, b.objects);
    expect(await DriftRoundRepository(migrated).count(), 41, reason: 'opening it again migrates nothing');
    // ignore: avoid_print
    print(
      'v1 → v2: ${rounds.length} rounds kept; columns ${before.columns.length} → ${after.columns.length}; user_version 1 → 2',
    );
  });

  test('a step that fails leaves the file at v1 with its rounds', () async {
    final file = TrapDatabase.fileIn(tempFolder('migration-broken'));
    final v1 = TrapDatabase.openHere(file);
    await DriftRoundRepository(v1).saveMany(manyRounds(10));
    await v1.close();

    final broken = TrapDatabase.openHere(file, schema: brokenV2);
    await expectLater(DriftRoundRepository(broken).count(), throwsA(anything));
    await broken.close();

    final again = TrapDatabase.openHere(file);
    addTearDown(again.close);
    final d = await describe(again);
    expect(d.version, 1);
    expect(d.columns, hasLength(11), reason: 'the column the failed step added is rolled back');
    expect(await DriftRoundRepository(again).fetchAll(), manyRounds(10).reversed.toList());
  });

  test('a file from a newer version is refused and not changed', () async {
    final file = TrapDatabase.fileIn(tempFolder('migration-newer'));
    final v2 = TrapDatabase.openHere(file, schema: dummyV2);
    await DriftRoundRepository(v2).saveMany(manyRounds(5));
    await v2.close();
    final bytes = File(file.path).readAsBytesSync();

    final old = TrapDatabase.openHere(file);
    await expectLater(
      DriftRoundRepository(old).fetchAll(),
      throwsA(isA<DatabaseTooNewError>().having((e) => (e.found, e.known), 'versions', (2, 1))),
    );
    await old.close();
    expect(File(file.path).readAsBytesSync(), bytes);
    expect(
      const DatabaseTooNewError(found: 2, known: 1).text,
      'The saved rounds were written by a newer version of LIGOWSKY LAB. Update the app to open them.',
    );

    final back = TrapDatabase.openHere(file, schema: dummyV2);
    addTearDown(back.close);
    expect(await DriftRoundRepository(back).count(), 5);
  });
}
