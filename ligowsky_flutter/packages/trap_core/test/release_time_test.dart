// Twin of Packages/TrapCore/Tests/TrapCoreTests/ReleaseTimeTests.swift (3 tests).
// Shot times from clay release (ADR-026): shown times are call-to-shot minus the release delay; the round keeps
// the measured times and break distances still use them.

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

void main() {
  group('ReleaseTimeTests', () {
    test('testCallTimeMinusDelay', () {
      expect(ReleaseTime.of(0.695, delayMs: 150), closeTo(0.545, 1e-12));
      expect(ReleaseTime.of(1.215, delayMs: 150), closeTo(1.065, 1e-12));
      expect(ReleaseTime.of(0.695, delayMs: 0), 0.695);
      expect(ReleaseTime.of(null, delayMs: 150), isNull);
      expect(ReleaseTime.of(double.nan, delayMs: 150), isNull);
      expect(ReleaseTime.of(0.150, delayMs: 150), isNull, reason: 'not after the release');
      expect(ReleaseTime.of(0.1, delayMs: 150), isNull);
    });

    test('testRoundFromReleaseShiftsTimesOnly', () {
      final r = Round.create()..scheme = 2;
      r.directions[0] = Direction.straight;
      r.results[0] = TargetResult.hitFirst;
      r.firstShot[0] = 0.695;
      r.directions[1] = Direction.left;
      r.results[1] = TargetResult.hitSecond;
      r.firstShot[1] = 0.779;
      r.secondShot[1] = 1.215;
      final shown = r.fromRelease(delayMs: 150);
      expect(shown.firstShot[0], closeTo(0.545, 1e-12));
      expect(shown.firstShot[1], closeTo(0.629, 1e-12));
      expect(shown.secondShot[1], closeTo(1.065, 1e-12));
      expect(shown.firstShot[2], isNull);
      expect(shown.results, r.results);
      expect(r.firstShot[0], 0.695, reason: 'the round itself keeps the measured time');
      expect(r.fromRelease(delayMs: 0), r);
    });

    test('testAnalysisReportTimesFromReleaseBreaksFromCall', () {
      final r = Round.create()..scheme = 2;
      const dirs = [Direction.right, Direction.straight, Direction.left];
      for (var i = 0; i < Round.targetCount; i++) {
        r.directions[i] = dirs[i % 3];
        r.results[i] = i % 4 == 0 ? TargetResult.lost : TargetResult.hitFirst;
        r.firstShot[i] = 0.70 + (i % 5) * 0.02;
        if (r.results[i] == TargetResult.lost) r.secondShot[i] = r.firstShot[i]! + 0.4;
      }
      final model = BreakDistanceModel();
      final call = AnalysisReport(rounds: [r], scheme: 2, breakModel: model);
      final release = AnalysisReport(rounds: [r], scheme: 2, breakModel: model, releaseDelayMs: 150);
      expect(release.timing!.average, closeTo(call.timing!.average - 0.150, 1e-9));
      expect(release.timing!.sd, closeTo(call.timing!.sd, 1e-9));
      expect(
        release.timingByResult![0].timing.firstShot,
        closeTo(call.timingByResult![0].timing.firstShot! - 0.150, 1e-9),
      );
      expect(release.trap.averageTime, closeTo(call.trap.averageTime! - 0.150, 1e-9));
      expect(
        [for (final s in release.breaks!.samples) s.point.distance],
        [for (final s in call.breaks!.samples) s.point.distance],
        reason: 'break distances still come from the call-to-shot times',
      );
    });
  });
}
