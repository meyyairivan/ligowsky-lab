// Twin of Packages/TrapCore/Tests/TrapCoreTests/AnalysisReportTests.swift (7 tests: 6 in AnalysisReportTests,
// 1 in RoundTitleTests).
//
// The 7.1-style analysis report (results, direction, station, lost traps, breaks, timing). No JavaScript source for
// these figures is in the repo, so they are checked against hand-worked rounds instead of golden fixtures.

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

/// Scheme 1 from station 1: targets run stations 1-2-3-4-5; each pass of five uses R, R, S, L, L in turn.
/// Lost: targets 1 and 7. Second barrel: targets 4, 9 and 14. Target 11 has a 2.0 s mis-trigger.
Round _sample({String id = 'r1', String createdAt = '2026-10-17T10:00:00.000Z'}) {
  final r = Round(id: id, createdAt: createdAt, date: '2026-10-17', startTime: '15:10');
  r.scheme = 1;
  const pattern = [Direction.right, Direction.right, Direction.straight, Direction.left, Direction.left];
  for (var i = 0; i < Round.targetCount; i++) {
    r.directions[i] = pattern[i ~/ 5];
    r.results[i] = const [0, 6].contains(i)
        ? TargetResult.lost
        : const [3, 8, 13].contains(i)
        ? TargetResult.hitSecond
        : TargetResult.hitFirst;
    r.firstShot[i] = i == 10 ? 2.0 : 0.76 + (i % 5) * 0.02;
    if (r.results[i] != TargetResult.hitFirst) r.secondShot[i] = r.firstShot[i]! + 0.4;
  }
  return r;
}

void main() {
  group('AnalysisReportTests', () {
    test('testResultsDirectionStationAndBlocks', () {
      final rep = AnalysisReport(rounds: [_sample()], scheme: 1);
      expect(rep.results, ResultSplit(first: 20, second: 3, lost: 2));
      expect(rep.results.hitText, '92%');
      expect([for (final r in rep.byDirection) r.label], ['Left', 'Straight', 'Right']);
      expect([for (final r in rep.byDirection) r.split.targets], [10, 5, 10]);
      expect([for (final r in rep.byStation) r.label], ['St 1', 'St 2', 'St 3', 'St 4', 'St 5']);
      expect(rep.byStation.fold<int>(0, (a, r) => a + r.split.targets), 25);
      expect([for (final r in rep.throughRound) r.label], AnalysisReport.blockLabels);
      expect(rep.throughRound[1].split, ResultSplit(first: 3, second: 1, lost: 1));
      expect([for (final g in rep.conditions) g.title], ['Angle', 'Height at 10 m']);
      expect(rep.breaks, isNull);
    });

    test('testLostTrapsWorstFirst', () {
      final lost = AnalysisReport.lostTraps([_sample()]);
      // target 1: station 1 right = 30R 2.5 m; target 7: station 2 right = 40R 1.7 m; each lost once in two
      expect([for (final t in lost) t.label]..sort(), ['30R', '40R']);
      expect([for (final t in lost) t.lostRate], [0.5, 0.5]);
      expect(lost.every((t) => t.direction == Direction.right), isTrue);
    });

    test('testTimingLeavesOutMisTriggers', () {
      final t = AnalysisReport.timingOf([_sample()])!;
      expect(t.timed, 24);
      expect(t.fastest, closeTo(0.76, 1e-9));
      expect(t.slowest, closeTo(0.84, 1e-9));
      expect(t.averageSplit, closeTo(0.4, 1e-9));
      expect(t.histogram.fold<int>(0, (a, b) => a + b.total), 24);
      expect(t.histogram.fold<int>(0, (a, b) => a + b.b), 2);
      expect([for (final s in t.byStation) s.label], [for (var n = 1; n <= 5; n++) 'Station $n']);
      expect([for (final s in t.byDirection) s.label], ['Left', 'Straight', 'Right']);
      expect(t.sd, greaterThan(0));
    });

    test('testBreaksMatchTheBreakDistance', () {
      final model = BreakDistanceModel();
      final r = _sample();
      final b = AnalysisReport.breaksOf([r], model: model)!;
      final expected = [for (var i = 0; i < 25; i++) ?r.breakDistance(i, model)];
      expect([for (final s in b.samples) s.point.distance], expected);
      expect(b.samples.where((s) => s.barrel == 2).length, 3);
      expect(b.histogram.fold<int>(0, (a, bin) => a + bin.total), b.samples.length);
      expect(b.nearest, expected.reduce((x, y) => x < y ? x : y));
      expect(b.farthest, expected.reduce((x, y) => x > y ? x : y));
      // right-hand clays break to the shooter's right, left-hand ones to the left
      for (final s in b.samples) {
        if (s.direction == Direction.right) expect(s.point.across, greaterThan(0));
        if (s.direction == Direction.left) expect(s.point.across, lessThan(0));
      }
      // the 7.0.5 clay path has no lift, so a slow second barrel can find the clay on the ground (height 0)
      for (final s in b.samples) {
        expect(s.point.height, greaterThanOrEqualTo(0));
        expect(s.point.forward, greaterThan(15));
      }
    });

    test('testBreakPointAgreesWithDistance', () {
      final m = BreakDistanceModel();
      for (var scheme = 1; scheme <= 10; scheme++) {
        for (var station = 1; station <= 5; station++) {
          for (final d in Direction.values) {
            for (final t in const [0.5, 0.7, 0.9, 1.2]) {
              expect(
                m.breakPoint(scheme: scheme, station: station, direction: d, timeSec: t)?.distance,
                m.distance(scheme: scheme, station: station, direction: d, timeSec: t),
              );
            }
          }
        }
      }
    });

    test('testScopes', () {
      final a = _sample(id: 'a', createdAt: '2026-10-01T10:00:00.000Z');
      final b = _sample(id: 'b', createdAt: '2026-10-02T10:00:00.000Z');
      final empty = Round(id: 'e', createdAt: '2026-10-03T10:00:00.000Z', date: '2026-10-03', startTime: '');
      empty.scheme = 1;
      final rounds = [b, empty, a];
      expect([for (final r in ReportScope.all.apply(rounds)) r.id], ['a', 'b']);
      expect([for (final r in const ReportScope.latest(1).apply(rounds)) r.id], ['b']);
      expect([for (final r in const ReportScope.round('a').apply(rounds)) r.id], ['a']);
      expect(const ReportScope.latest(5).title(rounds), 'Latest 5 rounds');
    });
  });

  group('RoundTitleTests', () {
    test('testTitleUsesTheRangeCode', () {
      expect(SessionID.rangeCode('Kongunadu (KRC)'), 'KRC');
      expect(SessionID.rangeCode('  Abu Dhabi Shooting Club '), 'Abu Dhabi Shooting Club');
      expect(SessionID.rangeCode('Range ( )'), 'Range ( )');
      String title(String sessionId, String date, String startTime, String place) =>
          SessionID.title(sessionId: sessionId, date: date, startTime: startTime, place: place);
      expect(title('20261113-0930-MT', '2026-11-13', '09:30', 'Kongunadu (KRC)'), '13-11-2026 | 09:30am | KRC');
      expect(title('20261113-1845-MT-2', '2026-11-13', '18:45', 'Kongunadu (krc)'), '13-11-2026 | 06:45pm | KRC (2)');
      expect(title('20261113-0005-MT', '2026-11-13', '00:05', ''), '13-11-2026 | 12:05am | MT');
      expect(title('20261113-1200-MT', '', '', 'KRC'), '13-11-2026 | 12:00pm | KRC');
      expect(title('', '2026-11-13', '', 'KRC'), '13-11-2026 | KRC');
      expect(title('', '', '', ''), '');
    });
  });
}
