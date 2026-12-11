// Twin of Packages/TrapCore/Tests/TrapCoreTests/TrapAnalysisTests.swift (3 tests).

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

import 'support/fixtures.dart';

void main() {
  group('TrapAnalysisTests', () {
    test('testTrapAnalysisMatchesWebApp', () {
      final sets = Fixtures.array('analysis');
      expect(sets, isNotEmpty);
      for (final set in sets) {
        final name = set['name']! as String;
        final rounds = [for (final r in objects(set['rounds'])) fixtureRound(r)];
        // scheme counts and dominant scheme
        final counts = object(set['schemeCounts']);
        expect(Analysis.schemeCounts(rounds), {
          for (final e in counts.entries) int.parse(e.key): int_(e.value)!,
        }, reason: name);
        final dominant = int_(set['dominant']);
        expect(Analysis.dominantScheme(rounds), dominant, reason: name);
        // overview
        final ov = object(set['overview']);
        final o = Analysis.overview(rounds);
        expect(o.rounds, int_(ov['rounds']), reason: name);
        expect(o.fullRounds, int_(ov['fullRounds']), reason: name);
        expect(o.averageScore == null ? null : o.averageScoreText, ov['avgScore'] as String?, reason: name);
        expect(o.bestScore, int_(ov['best']), reason: name);
        expect(o.hitRateText, ov['hitRate'], reason: name);
        expect(o.firstBarrelText, ov['firstBarrel'], reason: name);
        expect(o.secondBarrelText, ov['secondBarrel'], reason: name);
        // trend
        final trend = objects(set['trend']);
        final t = Analysis.trend(rounds);
        expect([for (final p in t) p.roundID], [for (final p in trend) p['id']], reason: name);
        expect([for (final p in t) p.score], [for (final p in trend) int_(p['score'])], reason: name);
        expect([for (final p in t) p.date], [for (final p in trend) p['date']], reason: name);
        // trap analysis
        if (dominant == null) {
          expect(set['trapStats'], isNull, reason: name);
          continue;
        }
        final ts = object(set['trapStats']);
        final a = Analysis.trapAnalysis(rounds, scheme: dominant);
        expect(a.rounds, int_(ts['rounds']), reason: name);
        expect(a.skipped, int_(ts['skipped']), reason: name);
        expect(a.timed, int_(ts['timed']), reason: name);
        expect(a.outliers, int_(ts['outl']), reason: name);
        expectOptional(a.averageTime, optDouble(ts['avgT']), '$name avgT');
        final tot = object(ts['tot']);
        expect(
          [a.totals.shots, a.totals.hitFirst, a.totals.hitSecond, a.totals.lost],
          [int_(tot['shots']), int_(tot['g']), int_(tot['y']), int_(tot['r'])],
          reason: name,
        );
        for (final (b, k) in [(a.early, 'early'), (a.late, 'late')]) {
          final e = object(ts[k]);
          expect([b.targets, b.hits], [int_(e['n']), int_(e['hit'])], reason: '$name $k');
        }
        final st = objects(ts['stations']);
        expect(a.stations.length, st.length, reason: name);
        for (var n = 0; n < st.length; n++) {
          final s = a.stations[n], e = st[n];
          expect(
            [s.station, s.shots, s.hitFirst, s.hitSecond, s.lost],
            [int_(e['stn']), int_(e['shots']), int_(e['g']), int_(e['y']), int_(e['r'])],
            reason: name,
          );
        }
        if (ts['fit'] == null) {
          expect(a.fit, isNull, reason: name);
        } else {
          final f = object(ts['fit']), fit = a.fit;
          expect(fit, isNotNull, reason: name);
          expect(fit!.b0, closeTo(num_(f['b0'])!, 1e-9), reason: name);
          expect(fit.b1, closeTo(num_(f['b1'])!, 1e-9), reason: name);
          expect(fit.b2, closeTo(num_(f['b2'])!, 1e-9), reason: name);
          expect(fit.r2, closeTo(num_(f['r2'])!, 1e-9), reason: name);
        }
        final traps = objects(ts['traps']);
        expect(a.traps.length, traps.length, reason: name);
        for (var n = 0; n < traps.length; n++) {
          final x = a.traps[n], y = traps[n];
          final tag = '$name trap ${x.number}';
          expect(
            [x.number, x.station, x.angle, x.shots, x.hitFirst, x.hitSecond, x.lost],
            [
              int_(y['n']),
              int_(y['stn']),
              int_(y['angle']),
              int_(y['shots']),
              int_(y['g']),
              int_(y['y']),
              int_(y['r']),
            ],
            reason: tag,
          );
          expect(x.label, y['label'], reason: tag);
          expect(x.height, num_(y['h']), reason: tag);
          expect(x.times, [for (final v in list(y['times'])) num_(v)], reason: tag);
          expectOptional(x.averageTime, optDouble(y['avg']), '$tag avg');
          expectOptional(x.versusFit, optDouble(y['vs']), '$tag vs', accuracy: 1e-7);
        }
        final dev = objects(ts['dev']);
        expect(a.deviations.length, dev.length, reason: name);
        for (var n = 0; n < dev.length; n++) {
          final x = a.deviations[n], y = dev[n];
          expect(x.key, y['k'], reason: name);
          expect([x.targets, x.misses], [int_(y['n']), int_(y['miss'])], reason: '$name ${x.key}');
        }
        // findings, word for word
        expect(Analysis.findings(a), list(set['findings']), reason: name);
      }
    });

    test('testSolve3AndHelpers', () {
      final x = Analysis.solve3(
        [
          [2, 1, -1],
          [-3, -1, 2],
          [-2, 1, 2],
        ],
        [8, -11, -3],
      )!;
      expect(x[0], closeTo(2, 1e-12));
      expect(x[1], closeTo(3, 1e-12));
      expect(x[2], closeTo(-1, 1e-12));
      expect(
        Analysis.solve3(
          [
            [1, 2, 3],
            [2, 4, 6],
            [1, 1, 1],
          ],
          [1, 2, 3],
        ),
        isNull,
      );
      expect(Analysis.signedMs(12.4), '+12 ms');
      expect(Analysis.signedMs(-7.6), '−8 ms');
      expect(Analysis.signedMs(0), '0 ms');
      expect(Analysis.signedMs(null), '–');
      expect(Analysis.heightLabel(1.75), '1.75 m');
      expect(Analysis.heightLabel(2), '2 m');
      expect(Analysis.jsRound(2.5), 3);
      expect(Analysis.jsRound(-2.5), -2);
    });

    // Reference values from node: `(81.25).toFixed(1)` and so on.
    test('testFixedMatchesJavaScriptToFixed', () {
      const cases = [
        (81.25, 1, '81.3'),
        (1.005, 2, '1.00'),
        (2.5, 0, '3'),
        (-2.5, 0, '-3'),
        (0.125, 2, '0.13'),
        (-0.04, 1, '-0.0'),
        (0.0, 1, '0.0'),
        (99.95, 1, '100.0'),
        (-45.5, 0, '-46'),
      ];
      for (final (v, d, js) in cases) {
        expect(JSText.fixed(v, d), js, reason: '$v.toFixed($d)');
      }
      expect(Analysis.percent(13, 16), '81.3%');
    });
  });
}
