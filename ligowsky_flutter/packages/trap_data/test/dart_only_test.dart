// Tests with no Swift twin: gate A3 rows 2, 4 and 6, and what the port added or changed (copies instead of
// values, the text search, the size limit, the finals file).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';

import 'support/backup_compare.dart';
import 'support/stores.dart';

/// A row `{ id, doc }` of a backup.
Map<String, Object?> _row(Object? id, Object? doc) => {'id': id, 'doc': doc};

/// A backup text around [rows].
String _backup(List<Object?> rows, {Object? finals}) =>
    jsonEncode({'format': Backup.format, 'rounds': rows, 'finals': ?finals});

/// Files nobody should be able to hurt the app with: name → text.
Map<String, String> hostileFiles() {
  final good = RoundDocument.document(sample(1));
  final everyTypeWrong = <String, Object?>{
    for (final k in good.keys) k: k.length.isEven ? [null, <Object?>[], true] : {'x': k},
  };
  final longText = 'A' * 1000000;
  return {
    'empty': '',
    'not JSON': 'this is not a backup',
    'cut off in the middle': Backup.encode([sample(1), sample(2)], appVersion: '1.0.0').substring(0, 400),
    'null': 'null',
    'a number': '42',
    'a text': '"rounds"',
    'a list of numbers': '[1, 2, 3, null, true]',
    'an empty object': '{}',
    'rounds is a text': '{"rounds": "all of them"}',
    'rounds is an object': '{"rounds": {"id": "r1"}}',
    '100,000 lists deep': '${'[' * 100000}${']' * 100000}',
    '20,000 objects deep': '${'{"a":' * 20000}1${'}' * 20000}',
    'a round 600 levels down': '${'[' * 600}${jsonEncode(_row('deep', good))}${']' * 600}',
    'ids of every wrong type': _backup([
      _row(7, good),
      _row(null, good),
      _row(['r1'], good),
      _row({'a': 1}, good),
      _row(true, good),
    ]),
    'docs of every wrong type': _backup([
      _row('a', 1),
      _row('b', 'doc'),
      _row('c', null),
      _row('d', [good]),
      _row('e', true),
    ]),
    'every field the wrong type': _backup([_row('wrong', everyTypeWrong)]),
    'wrong scalars': _backup([
      _row('scalars', {
        ...good,
        'dirs': 5,
        'res': <Object?>[],
        't1': 'fast',
        't2': {'0': 0.9},
        'call': 7,
        'tmic': [1, 2, 3],
        'nt': {'a': 1},
        'scheme': 'two',
        'temp': 'hot',
        'hum': true,
        'startStn': 99,
        'session': -4,
        'field': -1,
        'date': 20261120,
        'startTime': 930,
        'createdAt': null,
        'type': 3,
      }),
    ]),
    'numbers out of every range': _backup([
      _row('numbers', {
        ...good,
        'temp': 1e308,
        'hum': -40000,
        'session': 1.2345678901234568e22,
        'scheme': 3.5,
        'field': 1e300,
        'startStn': 2.5,
        't1': [-1, 99, 0.7, 1e300, -0.0, 5.0000001, ...List.filled(40, 0.5)],
        't2': [0.2, 0.3, 0.1],
        'call': [-1e300, 1e300],
        'nt': [-5, 1e12, 3.7, 'x', null],
      }),
    ]),
    // 1e999 is JSON, and no double: Dart reads it as infinity
    'infinite numbers': _backup([_row('inf', jsonDecode(jsonEncode(good)))])
        .replaceAll('0.7', '1e999')
        .replaceFirst('"temp":null', '"temp":-1e999'),
    'a million characters in every text': _backup([
      _row('long', {
        ...good,
        'shooter': longText,
        'place': longText,
        'notes': longText * 3,
        'type': longText,
        'weapon': longText,
        'tmic': List.filled(25, longText),
      }),
    ]),
    'control characters, formulas and SQL': _backup([
      _row("r'; DROP TABLE rounds; --", {
        ...good,
        'shooter': '=HYPERLINK("http://example.invalid","x")',
        'place': "Range'); DELETE FROM rounds; --",
        'notes': 'a\u0000b\u0000\u202Ec\r\n\t\u{1F3AF}',
        'sessionId': '%_\\"\'',
        'weapon': '+cmd|calc',
        'ammo': '@SUM(1+1)',
      }),
    ]),
    'ids that look like paths': _backup([
      _row('../../../etc/passwd', good),
      _row('', good),
      _row('x' * 10000, good),
      _row('C:\\Windows\\win.ini', good),
    ]),
    'one id 2,000 times': _backup(List.filled(2000, _row('same', good))),
    '20,000 rows of junk': _backup([
      for (var i = 0; i < 20000; i++) i.isEven ? {'id': i, 'junk': 'x'} : [i, 'y', null],
    ]),
    'against the station rule': _backup([
      _row('quota', {...good, 'dirs': 'R' * 25, 'res': 'G' * 25, 'date': 'tomorrow', 'startTime': '25:99'}),
    ]),
    'dirs and res of wrong length and letters': _backup([
      _row('len', {...good, 'dirs': 'L' * 26, 'res': 'QQQQQQQQQQQQQQQQQQQQQQQQQ'}),
    ]),
    'a document without doc, with date only': jsonEncode([
      {'id': 'bare', 'date': null},
      {'id': 'bare2', 'dirs': null},
    ]),
    'the 7.x cache with junk beside the rows': jsonEncode({
      'uid-1': [
        _row('c1', good),
        5,
        null,
        'x',
        {'no': 'id'},
      ],
      'uid-2': 'not a list',
      'uid-3': {'id': 'c2', 'uid': 'uid-3', 'doc': good, 'at': 'yesterday'},
    }),
    'broken finals': _backup(
      [_row('r1', good)],
      finals: [
        1,
        null,
        'final',
        {'id': 'f-empty'},
        {..._final('f-short').toJson(), 'results': List.filled(29, true)},
        {..._final('f-types').toJson(), 'startPosition': 'seven'},
        {
          ..._final('f-finish').toJson(),
          'finish': {'eliminated': <String, Object?>{}},
        },
        {..._final('f-results').toJson(), 'results': List.filled(30, 'hit')},
        {..._final('f-ok').toJson(), 'startPosition': 99, 'place': longText, 'notes': longText, 'shooter': longText},
      ],
    ),
    'finals is not a list': _backup([_row('r1', good)], finals: {'id': 'f1'}),
  };
}

FinalsRound _final(String id) =>
    FinalsRound(id: id, createdAt: '2026-11-13T10:00:00.000Z', date: '2026-11-13', startTime: '10:00')
      ..started = true
      ..record(hit: true)
      ..record(hit: false);

void main() {
  // several tests open a second database beside the first
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('gate A3 row 2: saveMany with one bad round in 50 writes nothing', () {
    for (final store in stores) {
      test(store.name, () async {
        final repo = await store.open();
        final batch = manyRounds(50);
        batch[36].firstShot[3] = double.nan; // round 37 of 50 cannot be written
        await expectLater(repo.saveMany(batch), throwsA(same(RoundDocumentError.notEncodable)));
        expect(await repo.count(), 0, reason: 'the 36 rounds before the bad one were not kept');
        expect(await repo.fetchAll(), isEmpty);
        expect(await repo.sessionIdentifiers(), isEmpty);

        // with a library already there: nothing added, and the round the batch would have replaced is as it was
        final before = manyRounds(3);
        await repo.saveMany(before);
        final replacing = manyRounds(50);
        replacing[0].notes = 'changed by the batch';
        replacing[49].temperature = double.infinity; // the last one this time
        await expectLater(repo.saveMany(replacing), throwsA(same(RoundDocumentError.notEncodable)));
        expect(await repo.count(), 3);
        expect(await repo.fetchAll(), before.reversed.toList());
        expect((await repo.fetch(before[0].id))?.notes, 'round 0');

        // the same 50 without the fault are all written
        await repo.saveMany(manyRounds(50));
        expect(await repo.count(), 50);
      });
    }

    test('drift, in a file on a background isolate (as the app opens it)', () async {
      final file = TrapDatabase.fileIn(tempFolder('row2'));
      final repo = DriftRoundRepository(TrapDatabase.open(file));
      final batch = manyRounds(50);
      batch[36].callLevel[0] = double.nan;
      await expectLater(repo.saveMany(batch), throwsA(same(RoundDocumentError.notEncodable)));
      expect(await repo.count(), 0);
      await repo.close();
      // and nothing is in the file when it is opened again
      final again = DriftRoundRepository(TrapDatabase.open(file));
      expect(await again.count(), 0);
      await again.saveMany(manyRounds(50));
      await again.close();
      final third = DriftRoundRepository(TrapDatabase.openHere(file));
      addTearDown(third.close);
      expect(await third.count(), 50);
      expect(await third.fetchAll(), manyRounds(50).reversed.toList());
    });
  });

  group('gate A3 row 4: a backup made by Dart passes the rules of the Swift importer', () {
    final golden = goldenRounds();
    // the importer clears the old account id (`uid`), so the rounds are compared without it
    final rounds = [for (final g in golden) g.round.copy()..uid = '', ...manyRounds(40), sample(1), sample(2)];
    final finals = [
      _final('f1')..startPosition = 7,
      _final('f2')
        ..place = 'Kongunadu (KRC)'
        ..field = 2
        ..temperature = 21.5,
    ];
    final text = Backup.encode(rounds, finals: finals, now: DateTime.utc(2026, 11, 20, 12), appVersion: '1.0.0');

    test('the file has the shape Importer.rounds(fromJSONObject:) reads: { rounds: [ { id, doc } ] }', () {
      expect(golden, hasLength(7));
      final any = jsonDecode(text) as Map<String, Object?>;
      expect(any.keys.toSet(), {'app', 'appVersion', 'count', 'exported', 'finals', 'format', 'rounds', 'v'});
      expect(any['app'], 'LIGOWSKY-LAB');
      expect(any['format'], 'ligowsky-backup');
      expect(any['v'], 1);
      expect(any['count'], rounds.length);
      expect(any['exported'], '2026-11-20T12:00:00.000Z');
      final rows = any['rounds']! as List<Object?>;
      expect(rows, hasLength(rounds.length));
      // the fixture leaves out updatedAt, the time of the export; the app leaves out the page's chokes (ADR-035)
      final docKeys = {...golden.first.doc.keys, 'updatedAt'}.difference(const {'choke1', 'choke2'});
      for (final row in rows.cast<Map<String, Object?>>()) {
        expect(row.keys.toSet(), {'id', 'doc'});
        expect(row['id'], isA<String>());
        final doc = row['doc']! as Map<String, Object?>;
        expect(
          doc.keys.toSet(),
          docKeys,
          reason: 'the keys of the JavaScript document less the chokes, no more and no fewer',
        );
        expect(doc['v'], RoundDocument.version);
      }
      // sorted keys, as Swift writes with .sortedKeys
      expect(any.keys.toList(), any.keys.toList()..sort());
    });

    test('the golden rounds are in it as the JavaScript document, key by key', () {
      final rows = ((jsonDecode(text) as Map<String, Object?>)['rounds']! as List<Object?>)
          .cast<Map<String, Object?>>();
      for (final (i, g) in golden.indexed) {
        final doc = rows[i]['doc']! as Map<String, Object?>;
        for (final key in g.doc.keys.toSet().difference({...notCompared, 'uid'})) {
          expect(jsonEquals(doc[key], g.doc[key]), isTrue, reason: 'round ${g.round.id}, key $key');
        }
      }
    });

    test('every round passes the ported validator untouched, and comes back equal', () {
      final back = Backup.decode(text);
      expect(back, hasLength(rounds.length));
      var withIssues = 0;
      for (final (i, r) in back.indexed) {
        final original = rounds[i];
        expect(r, original, reason: 'round ${r.id}');
        expect(Validation.sanitized(r), r, reason: 'round ${r.id}: sanitising changes nothing');
        final issues = Validation.issues(r);
        // the seven golden rounds were written to exercise the rules; the rest must be clean
        if (i >= golden.length) {
          expect(issues, isEmpty, reason: 'round ${r.id}: ${issues.map((e) => e.message).join(' ')}');
        }
        if (issues.isNotEmpty) withIssues++;
      }
      // ignore: avoid_print
      print(
        '${back.length} rounds read back equal; $withIssues of the ${golden.length} golden rounds carry issues by design',
      );
    });

    test('the finals are read by the strict rules of the Swift decoder', () {
      expect(Backup.decodeFinals(text), finals);
    });

    for (final store in stores) {
      test('it restores into ${store.name} and exports the same rounds field for field', () async {
        final repo = await store.open();
        final result = await restoreAndExport(text, repo: repo, finals: InMemoryFinalsStore());
        expect(result.report.added, rounds.length);
        expect(result.report.skipped, 0);
        expect(compareBackups(text, result.exported), isEmpty);
        expect(backupCounts(result.exported), (rounds: rounds.length, finals: 2));
      });
    }

    test('the comparison reports a changed field, a missing round and a changed final', () {
      final any = jsonDecode(text) as Map<String, Object?>;
      final rows = (any['rounds']! as List<Object?>).cast<Map<String, Object?>>();
      (rows[0]['doc']! as Map<String, Object?>)['place'] = 'Somewhere else';
      ((rows[1]['doc']! as Map<String, Object?>)['t1']! as List<Object?>)[0] = 0.701;
      (rows[2]['doc']! as Map<String, Object?>).remove('notes');
      rows.removeLast();
      ((any['finals']! as List<Object?>)[0]! as Map<String, Object?>)['started'] = false;
      final differences = compareBackups(text, jsonEncode(any));
      expect(differences, hasLength(5), reason: differences.join('\n'));
      expect(
        differences.join('\n'),
        allOf(contains('place was'), contains('t1 was'), contains('key notes is missing')),
      );
      expect(differences.join('\n'), allOf(contains('is missing from the export'), contains('final f1 differs')));
    });
  });

  group('gate A3 row 6: malformed, oversized and hostile files', () {
    final files = hostileFiles();

    test('every file is read or refused with a BackupError, never anything else', () {
      var refused = 0, read = 0, rounds = 0;
      for (final MapEntry(key: name, value: text) in files.entries) {
        try {
          rounds += Backup.decode(text).length;
          read++;
        } on BackupError catch (e) {
          expect(e, same(BackupError.notABackup), reason: name);
          refused++;
        }
        expect(() => Backup.decodeFinals(text), returnsNormally, reason: name);
      }
      // ignore: avoid_print
      print(
        '${files.length} hostile files: $refused refused as not a backup, $read read, $rounds rounds found in them',
      );
      expect(refused, 3, reason: 'empty, not JSON, cut off');
    });

    test('what each kind of file gives', () {
      List<String> ids(String name) => [for (final r in Backup.decode(files[name]!)) r.id];
      for (final name in ['null', 'a number', 'a text', 'a list of numbers', 'an empty object', 'rounds is a text']) {
        expect(ids(name), isEmpty, reason: name);
      }
      expect(ids('rounds is an object'), isEmpty, reason: 'a row needs a doc or round fields');
      expect(ids('100,000 lists deep'), isEmpty);
      expect(ids('20,000 objects deep'), isEmpty);
      expect(ids('a round 600 levels down'), isEmpty, reason: 'deeper than ${Backup.maxDepth} levels is not followed');
      expect(ids('ids of every wrong type'), isEmpty);
      expect(ids('docs of every wrong type'), isEmpty);
      expect(ids('one id 2,000 times'), ['same']);
      expect(ids('20,000 rows of junk'), isEmpty);
      expect(ids('a document without doc, with date only'), ['bare', 'bare2']);
      expect(ids('the 7.x cache with junk beside the rows'), ['c1', 'c2']);
      expect(ids('ids that look like paths'), hasLength(4), reason: 'an id is a key, never a file name');
    });

    test('wrong types fall back to the defaults of an empty round', () {
      for (final name in ['every field the wrong type', 'wrong scalars']) {
        final r = Backup.decode(files[name]!).single;
        expect(r.scheme, Schemes.defaultScheme, reason: name);
        expect(r.startStation, 1, reason: name);
        expect(r.recorded, 0, reason: name);
        expect(r.type, 'Training', reason: name);
        expect(r.timerMic, List.filled(25, ''), reason: name);
        expect(r.noTarget, List.filled(25, 0), reason: name);
      }
    });

    test('sanitising brings every value into range and reports what it cannot fix', () {
      final numbers = Validation.sanitized(Backup.decode(files['numbers out of every range']!).single);
      expect(numbers.temperature, 60);
      expect(numbers.humidity, 0);
      expect(numbers.session, 1);
      expect(numbers.field, isNull);
      expect(numbers.scheme, Schemes.defaultScheme);
      expect(numbers.firstShot.take(6), [null, null, 0.7, null, 0, null]);
      expect(numbers.secondShot.take(4), [0.2, 0.3, null, null], reason: 'the third is before its first shot');
      expect(numbers.noTarget.take(5), [0, 99, 4, 0, 0]);
      expect(numbers.firstShot, hasLength(25));

      final inf = Validation.sanitized(Backup.decode(files['infinite numbers']!).single);
      expect(inf.temperature, isNull);
      expect(inf.firstShot[0], isNull);

      final long = Validation.sanitized(Backup.decode(files['a million characters in every text']!).single);
      expect(long.shooter.length, Validation.textLimit);
      expect(long.place.length, Validation.textLimit);
      expect(long.notes.length, Validation.notesLimit);
      expect(long.timerMic.every((m) => m.length == 80), isTrue);

      final odd = Validation.sanitized(Backup.decode(files['control characters, formulas and SQL']!).single);
      expect(odd.notes.contains('\u0000'), isFalse);
      expect(odd.id, "r'; DROP TABLE rounds; --");

      final quota = Backup.decode(files['against the station rule']!).single;
      final kinds = {for (final i in Validation.issues(Validation.sanitized(quota))) i.kind};
      expect(kinds, {
        ValidationIssueKind.badDate,
        ValidationIssueKind.badStartTime,
        ValidationIssueKind.stationOverQuota,
      });
      expect(Validation.sanitized(quota).directions, quota.directions, reason: 'reported, never silently changed');
    });

    test('broken finals are skipped; the one good final is capped', () {
      final finals = Backup.decodeFinals(files['broken finals']!);
      expect([for (final f in finals) f.id], ['f-ok']);
      expect(finals.single.startPosition, 1);
      expect(finals.single.place.length, Validation.textLimit);
      expect(finals.single.notes.length, Validation.notesLimit);
      expect(finals.single.shooter.length, Validation.textLimit);
      expect(Backup.decodeFinals(files['finals is not a list']!), isEmpty);
    });

    test('oversized, not UTF-8, UTF-16, with a byte order mark, missing', () async {
      expect(() => Backup.text(Uint8List(Backup.maxBytes + 1)), throwsA(same(BackupError.tooLarge)));
      expect(() => Backup.text([0x7B, 0xFF, 0xFE, 0x7D]), throwsA(same(BackupError.notABackup)));
      final good = Backup.encode([sample(1)], appVersion: '1.0.0');
      final utf16 = [
        0xFF,
        0xFE,
        for (final u in good.codeUnits) ...[u & 0xFF, u >> 8],
      ];
      expect(() => Backup.decode(Backup.text(utf16)), throwsA(same(BackupError.notABackup)));
      expect(Backup.decode(Backup.text([0xEF, 0xBB, 0xBF, ...utf8.encode(good)])).single.id, 'r1');
      expect(Backup.decode('\uFEFF$good').single.id, 'r1');

      final dir = tempFolder('row6');
      final big = File('${dir.path}/big.trapbackup.json');
      // a sparse 50 MB + 1 byte file: the size is refused before a byte is read
      final handle = await big.open(mode: FileMode.write);
      await handle.setPosition(Backup.maxBytes);
      await handle.writeByte(0x20);
      await handle.close();
      await expectLater(Backup.read(big), throwsA(same(BackupError.tooLarge)));
      await expectLater(Backup.read(File('${dir.path}/not-there.json')), throwsA(same(BackupError.unreadable)));
      await expectLater(Backup.read(File(dir.path)), throwsA(same(BackupError.unreadable)), reason: 'a folder');
      final ok = File('${dir.path}/ok.json')..writeAsStringSync(good);
      expect(Backup.decode(await Backup.read(ok)).single, sample(1));
      for (final e in [BackupError.tooLarge, BackupError.notABackup, BackupError.unreadable]) {
        expect(e.text, isNotEmpty);
      }
      expect(BackupError.notABackup.text, 'That file is not a LIGOWSKY LAB backup or round export.');
    });

    for (final store in stores) {
      test('every readable file imports into ${store.name}: sanitised, reported, one transaction', () async {
        final repo = await store.open();
        await repo.save(sample(1));
        var imported = 0, flagged = 0;
        for (final MapEntry(key: name, value: text) in files.entries) {
          final List<Round> rounds;
          try {
            rounds = Backup.decode(text);
          } on BackupError {
            continue;
          }
          for (final policy in ImportPolicy.values) {
            final report = await Importer.merge(rounds, into: repo, policy: policy);
            expect(report.added + report.replaced + report.skipped, rounds.length, reason: name);
            expect(report.summary, startsWith('${report.added} added, '), reason: name);
            imported += report.added;
            flagged += report.issues.length;
          }
        }
        // what is in the store now is clean, readable and can be exported
        final all = await repo.fetchAll();
        expect(all, hasLength(await repo.count()));
        expect(all.length, greaterThan(10));
        for (final r in all) {
          expect(Validation.sanitized(r), r, reason: 'round ${r.id} is stored sanitised');
        }
        expect(await repo.fetch("r'; DROP TABLE rounds; --"), isNotNull);
        expect(await repo.fetch('../../../etc/passwd'), isNotNull);
        expect(await repo.fetch(''), isNotNull);
        expect(Backup.decode(Backup.encode(all, appVersion: '1.0.0')), hasLength(all.length));
        expect((await repo.fetchSummaries()).length, all.length);
        // ignore: avoid_print
        print('${store.name}: $imported hostile rounds imported, $flagged reports of values to check');
        expect(flagged, greaterThan(0));
      });
    }

    for (final store in stores) {
      test('search text is a value, never SQL or a pattern (${store.name})', () async {
        final repo = await store.open();
        await repo.saveMany([
          sample(1)..place = '100% Range_A',
          sample(2)..place = "O'Neill's \"Field\"",
          sample(3)..place = 'Åre SKYTTE',
          sample(4)..place = 'plain',
        ]);
        Future<List<String>> find(String text) async => [
          for (final s in await repo.fetchSummaries(filter: RoundFilter(text: text))) s.id,
        ];
        expect(await find('%'), ['r1']);
        expect(await find('_'), ['r1']);
        expect(await find("' OR 1=1 --"), isEmpty);
        expect(await find("o'neill"), ['r2']);
        expect(await find('"field"'), ['r2']);
        expect(await find('åre skytte'), ['r3'], reason: 'case of letters outside ASCII too');
        expect(await find('are'), isEmpty, reason: 'accents are not folded (Swift folds them)');
        expect(await find("x'); DROP TABLE rounds; --"), isEmpty);
        expect(await repo.count(), 4);
        expect(await repo.count(filter: RoundFilter(text: '  PLAIN  ')), 1);
      });
    }
  });

  group('both repositories answer alike', () {
    test('the same summaries, counts and rounds for 300 rounds, 16 filters and 8 pagings of each', () async {
      final rounds = manyRounds(300);
      final mem = await stores[0].open(), db = await stores[1].open();
      await mem.saveMany(rounds);
      await db.saveMany(rounds);
      expect(await db.fetchAll(), await mem.fetchAll());
      final a = await mem.sessionIdentifiers(), b = await db.sessionIdentifiers();
      expect({for (final e in b) e.id: e.sessionId}, {for (final e in a) e.id: e.sessionId});
      final filters = [
        RoundFilter.all,
        RoundFilter(scheme: 3),
        RoundFilter(scheme: 11),
        RoundFilter(type: 'Competition'),
        RoundFilter(type: 'competition'),
        RoundFilter(dateFrom: '2021-02-01'),
        RoundFilter(dateTo: '2021-02-01'),
        RoundFilter(dateFrom: '2021-02-01', dateTo: '2021-02-28'),
        RoundFilter(dateFrom: '2021-03-01', dateTo: '2021-02-01'),
        RoundFilter(fullOnly: true),
        RoundFilter(text: 'krc'),
        RoundFilter(text: 'ÅRE'),
        RoundFilter(text: '-0912-'),
        RoundFilter(text: 'nothing has this'),
        RoundFilter(scheme: 1, type: 'Training', fullOnly: true, text: 'range'),
        RoundFilter(scheme: 5, dateFrom: '2021-01-10', dateTo: '2021-03-20', text: 'lonato'),
      ];
      const pages = [(null, 0), (10, 0), (10, 10), (7, 295), (0, 0), (50, 1000), (-1, -5), (1000, 3)];
      var compared = 0;
      for (final f in filters) {
        expect(await db.count(filter: f), await mem.count(filter: f));
        for (final (limit, offset) in pages) {
          final x = await mem.fetchSummaries(filter: f, limit: limit, offset: offset);
          final y = await db.fetchSummaries(filter: f, limit: limit, offset: offset);
          expect(y, x, reason: 'filter ${filters.indexOf(f)}, limit $limit, offset $offset');
          compared++;
        }
      }
      expect(await db.count(filter: RoundFilter(text: 'krc')), 60);
      expect(await db.count(filter: RoundFilter(fullOnly: true)), 266);
      // ignore: avoid_print
      print('$compared pages compared: ${filters.length} filters, ${pages.length} pagings of each; all equal');
    });

    for (final store in stores) {
      test('rounds created in the same millisecond keep one order (${store.name})', () async {
        final repo = await store.open();
        final same = [
          for (final id in ['b', 'a', 'd', 'c']) sample(1)..id = id,
        ];
        await repo.saveMany(same);
        expect([for (final r in await repo.fetchAll()) r.id], ['d', 'c', 'b', 'a']);
        expect([for (final s in await repo.fetchSummaries(limit: 2, offset: 1)) s.id], ['c', 'b']);
      });

      test('a fetched round is a copy: changing it does not change the library (${store.name})', () async {
        final repo = await store.open();
        final mine = sample(1);
        await repo.save(mine);
        mine.notes = 'changed after the save';
        final fetched = (await repo.fetch('r1'))!;
        expect(fetched.notes, '');
        fetched.results[0] = TargetResult.lost;
        (await repo.fetchAll()).single.place = 'elsewhere';
        expect(await repo.fetch('r1'), sample(1));
      });

      test('save refuses a round that is not valid JSON and keeps the old one (${store.name})', () async {
        final repo = await store.open();
        await repo.save(sample(1));
        final bad = sample(1)
          ..notes = 'new'
          ..humidity = double.nan;
        await expectLater(repo.save(bad), throwsA(same(RoundDocumentError.notEncodable)));
        expect(await repo.fetch('r1'), sample(1));
        await repo.delete('not there');
        expect(await repo.count(), 1);
      });

      test('makeRound numbers a second round of the same minute (${store.name})', () async {
        final repo = await store.open();
        final now = DateTime(2026, 11, 20, 9, 30);
        final first = await repo.makeRound(now: now, shooter: 'Mohammad Tajudeen');
        expect(first.sessionId, '20261120-0930-MT');
        await repo.save(first);
        final second = await repo.makeRound(now: now, shooter: 'Mohammad Tajudeen');
        expect(second.sessionId, '20261120-0930-MT-2');
        expect(second.id, isNot(first.id));
      });

      test('replaceExisting replaces, skipExisting keeps (${store.name})', () async {
        final repo = await store.open();
        await repo.save(sample(1));
        final incoming = [sample(1)..notes = '  from the file  ', sample(2)];
        final kept = await Importer.merge(incoming, into: repo, policy: ImportPolicy.skipExisting);
        expect((kept.added, kept.replaced, kept.skipped), (1, 0, 1));
        expect((await repo.fetch('r1'))?.notes, '');
        final replaced = await Importer.merge(incoming, into: repo, policy: ImportPolicy.replaceExisting);
        expect((replaced.added, replaced.replaced, replaced.skipped), (0, 2, 0));
        expect((await repo.fetch('r1'))?.notes, 'from the file', reason: 'trimmed on the way in');
        expect(replaced.summary, '0 added, 2 replaced, 0 already present.');
      });
    }
  });

  group('what the database keeps', () {
    test('the columns are the document: ids, createdAt and updatedAt as the document has them', () async {
      final db = TrapDatabase.inMemory();
      final repo = DriftRoundRepository(db);
      addTearDown(repo.close);
      final r = goldenRounds().first.round;
      final before = DateText.iso(DateTime.now());
      await repo.save(r);
      final row = (await db.customSelect('SELECT * FROM rounds').getSingle()).data;
      final doc = jsonDecode(row['document']! as String) as Map<String, Object?>;
      expect(row['id'], r.id);
      expect(row['created_at'], r.createdAt);
      expect(row['created_at'], doc['createdAt']);
      expect(row['updated_at'], doc['updatedAt']);
      expect((row['updated_at']! as String).compareTo(before), greaterThanOrEqualTo(0));
      expect(doc['uid'], 'u-1', reason: 'the old owner id stays in the document');
      expect((row['date'], row['scheme'], row['type']), (r.date, r.scheme, r.type));
      expect((row['session_id'], row['place']), (r.sessionId, r.place));
      expect((row['score'], row['recorded']), (r.score, r.recorded));
      expect(row.keys.toSet(), {
        'id',
        'created_at',
        'updated_at',
        'date',
        'scheme',
        'type',
        'session_id',
        'place',
        'score',
        'recorded',
        'document',
      });
    });

    test('a row whose document is not JSON is left out of fetchAll, as in Swift', () async {
      final db = TrapDatabase.inMemory();
      final repo = DriftRoundRepository(db);
      addTearDown(repo.close);
      await repo.saveMany([sample(1), sample(2)]);
      await db.customStatement("UPDATE rounds SET document = 'not json' WHERE id = 'r1'");
      expect([for (final r in await repo.fetchAll()) r.id], ['r2']);
      expect(await repo.fetch('r1'), isNull);
      expect(await repo.count(), 2, reason: 'the row is still there and can be saved over');
      await repo.save(sample(1));
      expect(await repo.fetch('r1'), sample(1));
    });

    test('the file is LIGOWSKY.sqlite in the folder it is given, and holds the rounds after a restart', () async {
      final dir = tempFolder('file');
      final file = TrapDatabase.fileIn(dir);
      expect(file.uri.pathSegments.last, 'LIGOWSKY.sqlite');
      final repo = DriftRoundRepository(TrapDatabase.open(file));
      await repo.saveMany(manyRounds(25));
      await repo.close();
      expect(file.existsSync(), isTrue);
      final again = DriftRoundRepository(TrapDatabase.open(file));
      addTearDown(again.close);
      expect(await again.fetchAll(), manyRounds(25).reversed.toList());
      expect(await again.fetchSummaries(filter: RoundFilter(text: 'KRC'), limit: 3), hasLength(3));
    });
  });

  group('finals stores', () {
    Future<void> contract(FinalsStore store) async {
      final a = _final('a')..createdAt = '2026-11-01T10:00:00.000Z';
      final b = _final('b')..createdAt = '2026-11-03T10:00:00.000Z';
      final c = _final('c')..createdAt = '2026-11-02T10:00:00.000Z';
      await store.saveMany([a, b]);
      await store.save(c);
      expect([for (final f in await store.sorted()) f.id], ['b', 'c', 'a'], reason: 'newest first');
      a.notes = 'changed after the save';
      expect((await store.all()).firstWhere((f) => f.id == 'a').notes, '');
      (await store.all()).first.notes = 'changed after the fetch';
      expect((await store.all()).every((f) => f.notes.isEmpty), isTrue);
      await store.save(_final('b')..place = 'KRC');
      expect((await store.all()).firstWhere((f) => f.id == 'b').place, 'KRC');
      await store.delete('c');
      await store.delete('not there');
      expect({for (final f in await store.all()) f.id}, {'a', 'b'});
    }

    test('in memory', () async {
      await contract(InMemoryFinalsStore());
      expect(await InMemoryFinalsStore([_final('x'), _final('x')..notes = 'later']).all(), [
        _final('x')..notes = 'later',
      ]);
    });

    test('file: the same contract, one finals.json, no swap file left', () async {
      final dir = tempFolder('finals');
      final folder = Directory('${dir.path}/Finals');
      await contract(FileFinalsStore(folder));
      expect([for (final f in folder.listSync()) f.uri.pathSegments.last], [FileFinalsStore.fileName]);
      final onDisk = jsonDecode(File('${folder.path}/finals.json').readAsStringSync()) as List<Object?>;
      expect(
        [for (final f in onDisk.cast<Map<String, Object?>>()) f['id']],
        ['a', 'b'],
        reason: 'oldest first, as Swift writes',
      );
      expect({for (final f in await FileFinalsStore(folder).all()) f.id}, {'a', 'b'});
    });

    test('file: an unreadable finals.json is an error the shooter can read, not a crash', () async {
      final dir = tempFolder('finals-bad');
      for (final text in ['not json', '{"id": "f1"}', '[1, 2]', '']) {
        File('${dir.path}/finals.json').writeAsStringSync(text);
        await expectLater(FileFinalsStore(dir).all(), throwsA(same(FinalsStoreError.unreadable)), reason: text);
        await expectLater(FileFinalsStore(dir).save(_final('a')), throwsA(same(FinalsStoreError.unreadable)));
        expect(File('${dir.path}/finals.json').readAsStringSync(), text, reason: 'the file is not written over');
      }
      expect(FinalsStoreError.unreadable.text, 'The saved finals could not be read. Restore them from a backup file.');
    });

    test('a final that is not valid JSON is refused and the file keeps the old finals', () async {
      final dir = tempFolder('finals-nan');
      final store = FileFinalsStore(dir);
      await store.save(_final('a'));
      await expectLater(
        store.save(_final('b')..temperature = double.nan),
        throwsA(same(RoundDocumentError.notEncodable)),
      );
      expect([for (final f in await FileFinalsStore(dir).all()) f.id], ['a']);
      expect([for (final f in await store.all()) f.id], ['a']);
    });
  });

  test('the backup file name', () {
    expect(Backup.fileName(now: DateTime(2026, 11, 20, 9)), 'LIGOWSKY-LAB-backup-2026-11-20.trapbackup.json');
  });

  test('the title of a summary is the title of its round without the start time', () {
    final r = goldenRounds().first.round;
    final s = RoundSummary.of(r);
    expect(s.title, SessionID.title(sessionId: r.sessionId, date: r.date, startTime: '', place: r.place));
    expect(s.isFull, r.recorded == Round.targetCount);
    expect(s, RoundSummary.of(r.copy()));
    expect(s.hashCode, RoundSummary.of(r.copy()).hashCode);
    expect(RoundFilter(text: ' a '), RoundFilter(text: 'a'));
    expect(RoundFilter(text: ' a ').hashCode, RoundFilter(text: 'a').hashCode);
    expect(RoundFilter(text: '\t '), RoundFilter.all);
  });
}
