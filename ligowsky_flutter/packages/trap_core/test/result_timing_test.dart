// Twin of Packages/TrapCore/Tests/TrapCoreTests/ResultTimingTests.swift (5 tests: 4 in ResultTimingTests,
// 1 in AfterHitAnalyticsTests).

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

void _set(Round r, int i, TargetResult result, [double? first, double? second]) {
  r.results[i] = result;
  r.firstShot[i] = first;
  r.secondShot[i] = second;
}

void main() {
  group('ResultTimingTests', () {
    test('testAveragesPerResult', () {
      final r = Round.create();
      _set(r, 0, TargetResult.hitFirst, 0.600);
      _set(r, 1, TargetResult.hitFirst, 0.700);
      _set(r, 2, TargetResult.hitSecond, 0.650, 1.000);
      _set(r, 3, TargetResult.lost, 0.800, 1.200);
      _set(r, 4, TargetResult.lost); // lost without times: counted, not averaged
      _set(r, 5, TargetResult.hitFirst); // hit without a time

      final first = r.timing(TargetResult.hitFirst);
      expect(first.count, 3);
      expect(first.firstShot, closeTo(0.650, 1e-9));
      expect(first.secondShot, isNull);
      expect(first.firstRange, const ClosedRange(0.600, 0.700));
      expect(first.secondRange, isNull);

      final second = r.timing(TargetResult.hitSecond);
      expect(second.count, 1);
      expect(second.firstShot, closeTo(0.650, 1e-9));
      expect(second.secondShot, closeTo(1.000, 1e-9));

      final lost = r.timing(TargetResult.lost);
      expect(lost.count, 2);
      expect(lost.firstShot, closeTo(0.800, 1e-9));
      expect(lost.secondShot, closeTo(1.200, 1e-9));
      expect(lost.firstRange, const ClosedRange(0.800, 0.800));
      expect(lost.secondRange, const ClosedRange(1.200, 1.200));
    });

    test('testAcrossRoundsAndInAnalysisReport', () {
      final a = Round.create(), b = Round.create();
      _set(a, 0, TargetResult.hitFirst, 0.600);
      _set(b, 0, TargetResult.hitFirst, 0.800);
      _set(b, 1, TargetResult.lost, 0.700, 1.100);
      final all = ResultTiming.of([a, b], result: TargetResult.hitFirst);
      expect(all.count, 2);
      expect(all.firstShot, closeTo(0.700, 1e-9));

      final rows = AnalysisReport(rounds: [a, b], scheme: 1).timingByResult;
      expect([for (final row in rows!) row.result], [TargetResult.hitFirst, TargetResult.hitSecond, TargetResult.lost]);
      expect(rows[1].timing, const ResultTiming(count: 0, firstShot: null, secondShot: null));
      expect(rows[2].timing.secondShot, closeTo(1.100, 1e-9));

      final untimed = Round.create();
      untimed.results[0] = TargetResult.lost;
      expect(AnalysisReport(rounds: [untimed], scheme: 1).timingByResult, isNull);
    });

    test('testNoTimesGivesNil', () {
      final r = Round.create();
      r.results[0] = TargetResult.lost;
      expect(r.timing(TargetResult.lost), const ResultTiming(count: 1, firstShot: null, secondShot: null));
      expect(r.timing(TargetResult.hitFirst), const ResultTiming(count: 0, firstShot: null, secondShot: null));
    });

    // Field trial 15 Nov 2026: a shooter fired a 2nd shot after two 1st-barrel hits. Those shots stay out of the
    // 2nd-shot average and the splits, are reported apart, and the break is measured at the 1st shot.
    test('testSecondShotAfterAHitIsKeptApart', () {
      final r = Round.create();
      r.directions = List.filled(Round.targetCount, Direction.right);
      _set(r, 0, TargetResult.hitFirst, 0.755, 1.322);
      _set(r, 1, TargetResult.hitFirst, 0.706, 1.241);
      _set(r, 2, TargetResult.lost, 0.748, 1.108);
      _set(r, 3, TargetResult.hitSecond, 0.723, 1.106);
      final first = r.timing(TargetResult.hitFirst);
      expect(first.secondShot, isNull);
      expect(first.afterHitShots, 2);
      expect(first.afterHit, closeTo(1.2815, 1e-9));
      expect(r.timing(TargetResult.lost).afterHitShots, 0);
      expect(r.breakShot(0), 1);
      expect(r.breakShot(3), 2);
      expect(r.countedSecondShot(0), isNull);
      expect(r.countedSecondShot(2), 1.108);
      final model = BreakDistanceModel();
      expect(
        r.breakDistance(0, model),
        model.distance(scheme: r.scheme, station: r.station(0), direction: Direction.right, timeSec: 0.755),
      );
    });
  });

  group('AfterHitAnalyticsTests', () {
    // The whole Analysis report follows the after-hit rule: breaks at the 1st shot, splits and 2nd-shot times
    // without them.
    test('testAnalysisReportLeavesAfterHitShotsOut', () {
      final r = Round.create();
      r.directions = List.filled(Round.targetCount, Direction.right);
      _set(r, 0, TargetResult.hitFirst, 0.755, 1.322);
      _set(r, 1, TargetResult.hitSecond, 0.723, 1.106);
      _set(r, 2, TargetResult.lost, 0.748, 1.108);
      final report = AnalysisReport(rounds: [r], scheme: r.scheme, breakModel: BreakDistanceModel());
      expect(report.timing?.averageSplit, closeTo(((1.106 - 0.723) + (1.108 - 0.748)) / 2, 1e-9));
      expect(report.breaks?.samples.where((s) => s.barrel == 1).length, 1);
      expect(report.breaks?.samples.where((s) => s.barrel == 2).length, 1);
      expect(report.timingByResult?[0].timing.afterHitShots, 1);
      expect(report.timingByResult?[0].timing.secondShot, isNull);
    });
  });
}
