// Twin of Packages/TrapData/Tests/TrapDataTests/TrapDataTests.swift: the same eight tests under the same names.
//
// A test that uses a round repository runs once against every implementation in `stores` (gate A3, row 1); the
// Swift tests name one implementation each. `testBackupRoundTrip` and `testFinalsTravelInTheirOwnSection` use no
// repository and run once.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';

import 'support/stores.dart';

Future<List<String>> _ids(Future<List<RoundSummary>> rows) async => [for (final s in await rows) s.id];

void main() {
  for (final store in stores) {
    group('TrapDataTests, ${store.name}', () {
      // The Rounds list leaves out a round that was opened and never used, and nothing else.
      test('testStartedOnlyLeavesOutBlankRoundsOnly', () async {
        Round round(int n) => Round.create()
          ..id = 'b$n'
          ..createdAt = '2026-12-0${n}T07:00:00.000Z'
          ..place = 'KRC';
        final repo = await store.open();
        await repo.saveMany([
          round(1),
          round(2)..directions[0] = Direction.left,
          round(3)..firstShot[0] = 0.7,
          round(4)..noTarget[0] = 1,
          round(5)
            ..directions[0] = Direction.left
            ..results[0] = TargetResult.lost,
          round(6)
            ..notes = 'range data only'
            ..field = 2,
        ]);
        final listed = RoundFilter(startedOnly: true);
        expect(await _ids(repo.fetchSummaries(filter: listed)), ['b5', 'b4', 'b3', 'b2']);
        expect(await repo.count(filter: listed), 4);
        expect(await _ids(repo.fetchSummaries(filter: listed, limit: 2, offset: 2)), ['b3', 'b2'], reason: 'paging');
        expect(await repo.count(filter: RoundFilter(startedOnly: true, text: 'krc')), 4);
        expect(await repo.count(), 6, reason: 'hidden, not deleted');
      });

      test('testInMemoryRepository', () async {
        final repo = await store.open();
        await repo.save(sample(1));
        await repo.save(sample(2));
        expect([for (final r in await repo.fetchAll()) r.id], ['r2', 'r1']);
        expect((await repo.fetch('r1'))?.score, 1);
        final r = sample(1)..results[0] = TargetResult.lost;
        await repo.save(r);
        expect((await repo.fetch('r1'))?.score, 0);
        await repo.delete('r1');
        expect(await repo.fetch('r1'), isNull);
        final made = await repo.makeRound(now: DateTime.now(), shooter: 'Mohammad Tajudeen');
        expect(made.sessionId, endsWith('-MT'));
      });

      test('testSwiftDataRepositoryRoundTrip', () async {
        final repo = await store.open();
        final r1 = sample(1), r2 = sample(2);
        await repo.save(r1);
        await repo.save(r2);
        expect([for (final r in await repo.fetchAll()) r.id], ['r2', 'r1']);
        expect(await repo.fetch('r1'), r1);
        final changed = r1.copy()
          ..notes = 'edited'
          ..results[1] = TargetResult.hitSecond;
        await repo.save(changed);
        expect(await repo.fetch('r1'), changed);
        expect(await repo.sessionIdentifiers(), hasLength(2));
        await repo.delete('r2');
        expect(await repo.fetchAll(), hasLength(1));
      });

      test('testImporterAcceptsOldShapes', () async {
        final doc = RoundDocument.document(sample(3));
        final cache = <String, Object?>{
          'uid-1': [
            {'id': 'r3', 'uid': 'uid-1', 'doc': doc},
          ],
        };
        final pending = <String, Object?>{
          'r3': {'id': 'r3', 'uid': 'uid-1', 'doc': doc, 'at': 1},
        };
        final table = <Object?>[
          {'id': 'r3', 'uid': 'uid-1', 'doc': doc, 'created_at': 'x'},
          {'id': 'r3', 'doc': doc},
        ];
        for (final shape in [cache, pending]) {
          // through JSON text and back, as a file arrives
          final rounds = Importer.rounds(jsonDecode(jsonEncode(shape)));
          expect(rounds, hasLength(1));
          expect(rounds.first.id, 'r3');
          expect(rounds.first.uid, '');
        }
        expect(Importer.rounds(table), hasLength(1), reason: 'duplicates collapse');
        final repo = await store.open();
        await repo.save(sample(3));
        final result = await Importer.merge(
          [...Importer.rounds(table), sample(4)],
          into: repo,
          policy: ImportPolicy.skipExisting,
        );
        expect(result.added, 1);
        expect(result.skipped, 1);
        expect(await repo.count(), 2);
        expect(result.summary, '1 added, 0 replaced, 1 already present.');
      });

      test('testSummariesFilterPagingAndCountOnSwiftData', () async {
        final repo = await store.open();
        final rounds = <Round>[];
        for (var n = 1; n <= 9; n++) {
          final r = sample(n % 10)
            ..id = 's$n'
            ..createdAt = '2026-10-0${n}T07:00:00.000Z'
            ..date = '2026-10-0$n'
            ..scheme = n.isEven ? 2 : 5
            ..type = n > 6 ? 'Competition' : 'Training';
          if (n == 9) {
            for (var i = 0; i < 25; i++) {
              r.directions[i] = Direction.left;
              r.results[i] = TargetResult.lost;
            }
          }
          rounds.add(r);
        }
        await repo.saveMany(rounds);
        expect(await repo.count(), 9);
        expect(await _ids(repo.fetchSummaries()), [for (var n = 9; n >= 1; n--) 's$n'], reason: 'newest first');
        expect(await repo.fetchSummaries(filter: RoundFilter(scheme: 2)), hasLength(4));
        expect(await repo.count(filter: RoundFilter(type: 'Competition')), 3);
        expect(
          await _ids(
            repo.fetchSummaries(
              filter: RoundFilter(dateFrom: '2026-10-03', dateTo: '2026-10-05'),
            ),
          ),
          ['s5', 's4', 's3'],
        );
        expect(await _ids(repo.fetchSummaries(filter: RoundFilter(fullOnly: true))), ['s9']);
        expect(await _ids(repo.fetchSummaries(limit: 2, offset: 2)), ['s7', 's6'], reason: 'paging');
        expect((await repo.fetchSummaries()).first.score, 0);
        // text search on range and session id, case-insensitive
        final named = sample(1)
          ..id = 's10'
          ..place = 'Al Ain Range 2'
          ..sessionId = '20261022-0930-MT';
        await repo.save(named);
        expect(await _ids(repo.fetchSummaries(filter: RoundFilter(text: 'al ain'))), ['s10']);
        expect(await _ids(repo.fetchSummaries(filter: RoundFilter(text: '0930-mt'))), ['s10']);
        expect(
          await repo.fetchSummaries(filter: RoundFilter(text: '   ')),
          hasLength(10),
          reason: 'blank search is no filter',
        );
        expect(InMemoryRoundRepository([named]).length, 1);
        expect(await _ids(InMemoryRoundRepository([named]).fetchSummaries(filter: RoundFilter(text: 'RANGE'))), [
          's10',
        ]);

        // the in-memory repository answers the same questions over the same rounds (s10 included)
        final mem = InMemoryRoundRepository([...rounds, named]);
        expect(
          await _ids(mem.fetchSummaries(filter: RoundFilter(scheme: 2))),
          await _ids(repo.fetchSummaries(filter: RoundFilter(scheme: 2))),
        );
        expect(await _ids(mem.fetchSummaries(limit: 2, offset: 2)), ['s8', 's7']);
        expect(
          await _ids(mem.fetchSummaries(limit: 2, offset: 2)),
          await _ids(repo.fetchSummaries(limit: 2, offset: 2)),
        );
      });

      test('testSaveManyIsAllOrNothing', () async {
        final repo = await store.open();
        await repo.save(sample(1));
        expect(await repo.count(), 1);
        // a batch with a round that cannot be encoded (NaN is not JSON) must leave nothing behind
        final bad = sample(3)..temperature = double.nan;
        await expectLater(repo.saveMany([sample(2), bad]), throwsA(same(RoundDocumentError.notEncodable)));
        expect(() => Backup.encode([bad], appVersion: '1.0.0'), throwsA(same(RoundDocumentError.notEncodable)));
        expect(await repo.count(), 1, reason: 'rolled back: sample 2 was not kept');
        expect(await repo.fetch('r2'), isNull);
        // (Swift also checks its autosave flag is restored; there is no such flag here.)
        // a batch that succeeds leaves everything saved
        await repo.saveMany([sample(2), sample(3)]);
        expect(await repo.count(), 3);
      });
    });
  }

  group('TrapDataTests, no repository', () {
    test('testBackupRoundTrip', () {
      final rounds = [sample(1), sample(2)];
      final data = Backup.encode(rounds, appVersion: '1.0.0');
      final back = Backup.decode(data);
      expect([for (final r in back) r.id], ['r1', 'r2']);
      expect(back[0], rounds[0]);
    });

    test('testFinalsTravelInTheirOwnSection', () async {
      final f = FinalsRound(id: 'f1', createdAt: '2026-11-13T10:00:00.000Z', date: '2026-11-13', startTime: '10:00')
        ..startPosition = 7
        ..started = true
        ..record(hit: true)
        ..record(hit: false);
      final data = Backup.encode([sample(1)], finals: [f], appVersion: '1.0.0');
      expect(
        [for (final r in Backup.decode(data)) r.id],
        ['r1'],
        reason: 'rounds part unchanged; finals are not rounds',
      );
      expect(Backup.decodeFinals(data), [f]);
      expect(Backup.decodeFinals(Backup.encode([sample(1)], appVersion: '1.0.0')), isEmpty);
      // file store
      final dir = Directory.systemTemp.createTempSync('finals-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = FileFinalsStore(dir);
      await store.save(f);
      expect(await FileFinalsStore(dir).all(), [f]);
      await store.delete('f1');
      expect(await FileFinalsStore(dir).all(), isEmpty);
    });
  });
}
