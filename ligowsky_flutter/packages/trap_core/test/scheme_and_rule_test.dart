// Twin of Packages/TrapCore/Tests/TrapCoreTests/SchemeAndRuleTests.swift (3 tests).

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

import 'support/fixtures.dart';

void main() {
  group('SchemeAndRuleTests', () {
    test('testSchemesMatchWebApp', () {
      final fx = Fixtures.dict('schemes');
      final schemes = object(fx['schemes']);
      expect(schemes.length, 10);
      for (final MapEntry(key: k, value: entries) in schemes.entries) {
        final scheme = int.parse(k);
        expect(Schemes.table[scheme]?.length, 15);
        for (final e in objects(entries)) {
          final d = Direction.fromRaw(e['d']! as String)!;
          final m = Schemes.machine(scheme: scheme, station: int_(e['stn'])!, direction: d);
          expect(m, isNotNull, reason: 'scheme $k $e');
          expect(m!.number, int_(e['n']), reason: '$k $e');
          expect(m.side, e['side'], reason: '$k $e');
          expect(m.angle, int_(e['angle']), reason: '$k $e');
          expect(m.signedAngle, int_(e['signed']), reason: '$k $e');
          expect(m.height, num_(e['h']), reason: '$k $e');
          expect(m.label, e['label'], reason: '$k $e');
        }
      }
      final quota = object(fx['quota']);
      for (final d in Direction.values) {
        expect(d.quota, int_(quota[d.rawValue]));
      }
      expect(RoundRules.predictionFrom, int_(fx['predFrom']));
      for (final g in objects(fx['grades'])) {
        expect(Grade.of(num_(g['p'])!), int_(g['g']), reason: 'grade of $g');
      }
    });

    test('testRoundRulesMatchWebApp', () {
      final rounds = Fixtures.array('rounds');
      expect(rounds, isNotEmpty);
      for (final (ri, fx) in rounds.indexed) {
        final r = fixtureRound(object(fx['round']));
        final tag = 'round $ri (${r.id})';
        expect(r.score, int_(fx['score']), reason: tag);
        expect(r.recorded, int_(fx['recorded']), reason: tag);
        expect(r.directionsRecorded, int_(fx['dirsRecorded']), reason: tag);
        final c = object(fx['counts']);
        expect(
          r.counts,
          ResultCounts(hitFirst: int_(c['G'])!, hitSecond: int_(c['Y'])!, lost: int_(c['R'])!),
          reason: tag,
        );
        final stations = [for (final v in list(fx['stations'])) int_(v)!];
        expect([for (var i = 0; i < 25; i++) r.stationIndex(i)], stations, reason: tag);
        final sc = objects(fx['stationCounts']);
        for (var s = 0; s < 5; s++) {
          expect(
            r.stationCounts(s),
            DirectionCounts(right: int_(sc[s]['R'])!, straight: int_(sc[s]['S'])!, left: int_(sc[s]['L'])!),
            reason: '$tag station $s',
          );
        }
        final over = list(fx['stationOver']).cast<bool>();
        expect([for (var s = 0; s < 5; s++) r.stationOver(s)], over, reason: tag);
        final full = list(fx['isFull']);
        for (var i = 0; i < 25; i++) {
          expect(
            [r.isFull(i, Direction.right), r.isFull(i, Direction.straight), r.isFull(i, Direction.left)],
            list(full[i]),
            reason: '$tag isFull $i',
          );
        }
        final odds = objects(fx['odds']);
        for (var i = 0; i < 25; i++) {
          final o = r.directionOdds(i);
          expect(o.right, closeTo(num_(odds[i]['R'])!, 1e-12), reason: '$tag odds $i');
          expect(o.straight, closeTo(num_(odds[i]['S'])!, 1e-12), reason: '$tag odds $i');
          expect(o.left, closeTo(num_(odds[i]['L'])!, 1e-12), reason: '$tag odds $i');
        }
        final pr = object(fx['predict']);
        final p = r.prediction();
        expect(p.recordedDirections, int_(pr['have']), reason: tag);
        expect(p.ready, pr['ready'], reason: tag);
        final items = objects(pr['items']);
        expect(p.items.length, items.length, reason: tag);
        for (var n = 0; n < items.length; n++) {
          final a = p.items[n], b = items[n];
          expect(a.index, int_(b['i']), reason: tag);
          expect(a.station, int_(b['stn']), reason: tag);
          final bp = object(b['p']);
          expect(a.odds.right, closeTo(num_(bp['R'])!, 1e-12), reason: tag);
          expect(a.odds.straight, closeTo(num_(bp['S'])!, 1e-12), reason: tag);
          expect(a.odds.left, closeTo(num_(bp['L'])!, 1e-12), reason: tag);
          expect(a.exact?.rawValue, b['exact'] as String?, reason: tag);
        }
      }
    });

    test('testStationOrder', () {
      final r = Round(id: 't', createdAt: '', date: '2026-10-22', startTime: '09:00');
      r.startStation = 3;
      expect([for (var i = 0; i < 6; i++) r.station(i)], [3, 4, 5, 1, 2, 3]);
      expect(r.nextIncomplete(24), 0);
      expect(r.firstIncomplete, 0);
      expect(r.hasData, isFalse);
      r.directions[0] = Direction.left;
      expect(r.hasData, isTrue);
    });
  });
}
