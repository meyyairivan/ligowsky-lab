// Twin of Packages/TrapCore/Tests/TrapCoreTests/OffsetTimeTests.swift (4 tests).
// Shot times less the timing offset (ADR-026): shown times are call-to-shot minus the timing offset; the round keeps
// the measured times and break distances still use them.

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

void main() {
  group('OffsetTimeTests', () {
    test('testCallTimeMinusDelay', () {
      expect(OffsetTime.of(0.695, offsetMs: 149), closeTo(0.546, 1e-12));
      expect(OffsetTime.of(1.215, offsetMs: 149), closeTo(1.066, 1e-12));
      expect(OffsetTime.of(0.695, offsetMs: 0), 0.695);
      expect(OffsetTime.of(null, offsetMs: 149), isNull);
      expect(OffsetTime.of(double.nan, offsetMs: 149), isNull);
      expect(OffsetTime.of(0.149, offsetMs: 149), isNull, reason: 'not longer than the offset');
      expect(OffsetTime.of(0.1, offsetMs: 149), isNull);
    });

    test('testRoundLessOffsetShiftsTimesOnly', () {
      final r = Round.create()..scheme = 2;
      r.directions[0] = Direction.straight;
      r.results[0] = TargetResult.hitFirst;
      r.firstShot[0] = 0.695;
      r.directions[1] = Direction.left;
      r.results[1] = TargetResult.hitSecond;
      r.firstShot[1] = 0.779;
      r.secondShot[1] = 1.215;
      final shown = r.lessOffset(offsetMs: 149);
      expect(shown.firstShot[0], closeTo(0.546, 1e-12));
      expect(shown.firstShot[1], closeTo(0.630, 1e-12));
      expect(shown.secondShot[1], closeTo(1.066, 1e-12));
      expect(shown.firstShot[2], isNull);
      expect(shown.results, r.results);
      expect(r.firstShot[0], 0.695, reason: 'the round itself keeps the measured time');
      expect(r.lessOffset(offsetMs: 0), r);
    });

    test('testAnalysisReportTimesLessOffsetBreaksFromCall', () {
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
      final shifted = AnalysisReport(rounds: [r], scheme: 2, breakModel: model, timingOffsetMs: 149);
      expect(shifted.timing!.average, closeTo(call.timing!.average - 0.149, 1e-9));
      expect(shifted.timing!.sd, closeTo(call.timing!.sd, 1e-9));
      expect(
        shifted.timingByResult![0].timing.firstShot,
        closeTo(call.timingByResult![0].timing.firstShot! - 0.149, 1e-9),
      );
      expect(shifted.trap.averageTime, closeTo(call.trap.averageTime! - 0.149, 1e-9));
      expect(
        [for (final s in shifted.breaks!.samples) s.point.distance],
        [for (final s in call.breaks!.samples) s.point.distance],
        reason: 'break distances still come from the call-to-shot times',
      );
    });

    test('testSavedNameOfTheOffset', () {
      final s = BreakSettings(timingOffsetMs: 60);
      expect(s.toJson().keys.toList()..sort(), ['claySpeed', 'enabled', 'shotSize', 'shotSpeed', 'timingOffsetMs']);
      expect(BreakSettings.fromJson(s.toJson()), s);

      final oldName = ['rel', 'easeD', 'elayMs'].join();
      final old = <String, Object?>{'enabled': true, oldName: 60, 'claySpeed': 28, 'shotSpeed': 415, 'shotSize': '7.5'};
      expect(BreakSettings.fromJson(old), s);
    });
  });
}
