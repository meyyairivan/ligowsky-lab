// Twin of Packages/TrapCore/Tests/TrapCoreTests/DocumentAndExportTests.swift (9 tests).

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

import 'support/fixtures.dart';

void main() {
  group('DocumentAndExportTests', () {
    test('testDocumentRoundTripMatchesWebApp', () {
      final rounds = Fixtures.array('rounds');
      expect(rounds, isNotEmpty);
      for (final (ri, fx) in rounds.indexed) {
        final r = fixtureRound(object(fx['round']));
        expectDocument(RoundDocument.document(r), object(fx['doc']));
        // and back again through JSON
        final again = RoundDocument.roundFromJson(r.id, RoundDocument.json(r));
        expect(again, r, reason: 'round $ri JSON round trip');
      }
    });

    test('testTolerantImportMatchesNorm', () {
      final cases = Fixtures.array('norm');
      expect(cases, isNotEmpty);
      for (final c in cases) {
        final id = c['id']! as String;
        final r = RoundDocument.round(id, object(c['doc']));
        expect(r.id, id);
        final out = object(c['out']);
        // out is the JavaScript round object; it carries the same keys as the document plus id, minus v/updatedAt
        expectDocument(RoundDocument.document(r), out, ignoring: const {'updatedAt', 'v'});
        expect(r.appVersion, out['ver'], reason: id);
      }
    });

    // A field the app dropped (ADR-035): a document that still has it opens, and what the app writes has none.
    test('testADroppedFieldInAnOldDocumentIsIgnored', () {
      final dropped = ['ch', 'oke'].join();
      final src = {...object(Fixtures.array('rounds').first['round']), '${dropped}1': '3/4', '${dropped}2': 'Full'};
      final r = fixtureRound(src);
      expect(r.weapon, src['weapon']);
      expect(r.ammo, src['ammo']);
      expect(RoundDocument.document(r).keys.where((k) => k.startsWith(dropped)), isEmpty);
      expect(CSVExport.header.where((k) => k.startsWith(dropped)), isEmpty);
    });

    test('testBreakDistanceMatchesWebApp', () {
      final fx = Fixtures.dict('break');
      final tables = object(fx['shotTime']);
      final models = <int, BreakDistanceModel>{};
      for (final MapEntry(key: si, value: table) in tables.entries) {
        final t = object(table);
        final m = BreakDistanceModel(settings: _breakSettings(object(t['settings'])));
        models[int.parse(si)] = m;
        for (final a in objects(t['at'])) {
          expect(m.shotTime(num_(a['x'])!), closeTo(num_(a['t'])!, 1e-12), reason: 'settings $si shotTime(${a['x']})');
        }
      }
      final distances = objects(fx['distance']);
      expect(distances, isNotEmpty);
      for (final d in distances) {
        final m = models[int_(d['si'])!]!;
        final ours = m.distance(
          scheme: int_(d['scheme'])!,
          station: int_(d['stn'])!,
          direction: Direction.fromRaw(d['d']! as String)!,
          timeSec: optDouble(d['t']),
        );
        expectOptional(ours, optDouble(d['m']), '$d');
      }
      // the README example: scheme 2, station 3, straight, 1st shot 0.704 s
      expect(
        BreakDistanceModel().distance(scheme: 2, station: 3, direction: Direction.straight, timeSec: 0.704),
        isNotNull,
      );
    });

    test('testBreakPerTargetAndCSVMatchWebApp', () {
      // The page's own break settings (BRK_DEF, timing offset 50 ms), not the app's default, which is 149 ms since
      // ADR-025: the fixture was computed with these.
      final model = BreakDistanceModel(settings: _breakSettings(object(Fixtures.dict('break')['defaults'])));
      for (final (ri, fx) in Fixtures.array('rounds').indexed) {
        final r = fixtureRound(object(fx['round']));
        final shots = [for (final v in list(fx['brkShot'])) int_(v)!];
        expect([for (var i = 0; i < 25; i++) r.breakShot(i)], shots, reason: 'round $ri');
        final brk = list(fx['brk']);
        for (var i = 0; i < 25; i++) {
          expectOptional(r.breakDistance(i, model), optDouble(brk[i]), 'round $ri target $i');
        }
        final csv = CSVExport.csv(rounds: [r], breakModel: model);
        final theirs = fx['csv']! as String;
        final a = csv.split('\n'), b = theirs.split('\n');
        expect(a.length, b.length, reason: 'round $ri csv line count');
        for (var n = 0; n < a.length; n++) {
          expect(a[n], b[n], reason: 'round $ri csv line $n');
        }
        // gate A2 row 5: the whole text, byte for byte
        expect(csv, theirs, reason: 'round $ri csv');
      }
    });

    test('testAnalysisMatchesWebApp', () {
      for (final (ri, fx) in Fixtures.array('rounds').indexed) {
        final r = fixtureRound(object(fx['round']));
        final st = object(fx['stats']);
        expect(
          Analysis.stats([r]),
          RoundStats(
            rounds: int_(st['rounds'])!,
            targets: int_(st['n'])!,
            hits: int_(st['hit'])!,
            firstShotHits: int_(st['g'])!,
          ),
          reason: 'round $ri',
        );
        final theirs = objects(fx['analyse']);
        final ours = Analysis.tables([r]);
        expect([for (final t in ours) t.title], [for (final t in theirs) t['t']], reason: 'round $ri dimensions');
        for (var n = 0; n < ours.length; n++) {
          final a = ours[n], rows = objects(theirs[n]['rows']);
          expect(a.rows.length, rows.length, reason: 'round $ri ${a.title}');
          for (var k = 0; k < rows.length; k++) {
            final x = a.rows[k], y = rows[k];
            expect(x.key, y['k'], reason: 'round $ri ${a.title}');
            expect(x.targets, int_(y['n']), reason: 'round $ri ${a.title} ${x.key}');
            expect(x.hits, int_(y['hit']), reason: 'round $ri ${a.title} ${x.key}');
            expect(x.firstShotHits, int_(y['g']), reason: 'round $ri ${a.title} ${x.key}');
          }
        }
      }
    });

    test('testSessionIdsMatchWebApp', () {
      final fx = Fixtures.dict('sessions');
      for (final c in objects(fx['initials'])) {
        expect(SessionID.initials(c['name']! as String), c['out'], reason: "initials of '${c['name']}'");
      }
      const existing = [(id: 'x1', sessionId: '20261022-0930-MT'), (id: 'x2', sessionId: '20261022-0930-MT-2')];
      for (final c in objects(fx['genSid'])) {
        final s = object(c['r']);
        final r = Round(
          id: s['id']! as String,
          createdAt: '',
          date: s['date']! as String,
          startTime: s['startTime']! as String,
        );
        r.shooter = s['shooter']! as String;
        expect(SessionID.make(r, existing: existing), c['out'], reason: '$s');
      }
    });

    test('testJavaScriptNumberText', () {
      expect(JSText.number(2), '2');
      expect(JSText.number(2.5), '2.5');
      expect(JSText.number(0.704), '0.704');
      expect(JSText.number(-20), '-20');
      expect(JSText.number(1.75), '1.75');
      expect(JSText.number(1e-7), '1e-7');
      expect(CSVExport.cell('a,b'), '"a,b"');
      expect(CSVExport.cell('say "hi"'), '"say ""hi"""');
      expect(CSVExport.cell(null), '');
    });

    test('testNewRoundHasWebAppShapes', () {
      final r = Round.create();
      expect(r.id.startsWith('r'), isTrue);
      expect(r.date.length, 10);
      expect(r.startTime.length, 5);
      expect(r.createdAt.length, 24);
      expect(r.createdAt.endsWith('Z'), isTrue);
      expect(r.directions.length, 25);
      expect(r.scheme, 2);
    });
  });
}

/// Break settings from the page's `BRK` object as the fixture stores it (`delay`, `v`, `vs`, `size`).
BreakSettings _breakSettings(Json st) => BreakSettings()
  ..timingOffsetMs = num_(st['delay'])!
  ..claySpeed = num_(st['v'])!
  ..shotSpeed = num_(st['vs'])!
  ..shotSize = ShotSize.fromRaw(st['size']! as String)!;
