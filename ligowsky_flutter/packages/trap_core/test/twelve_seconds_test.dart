// Twin of Packages/TrapCore/Tests/TrapCoreTests/TwelveSecondsTests.swift (7 tests).
// "12 Seconds" (ADR-031): the tap-to-call time of a target, its place in the document, and the report of where in
// the 12 s the athlete calls, shoots and hits best.

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

const _g = TargetResult.hitFirst, _y = TargetResult.hitSecond, _r = TargetResult.lost;

/// A round with `calls[i]` s from the tap to the call of target i, a 1st shot 0.6 s later, and `results[i]`.
Round _round(List<double> calls, List<TargetResult> results) {
  final r = Round.create();
  for (var i = 0; i < calls.length; i++) {
    r.directions[i] = Direction.straight;
    r.results[i] = results[i];
    r.firstShot[i] = 0.6;
    r.readyTime[i] = calls[i];
  }
  return r;
}

void main() {
  group('TwelveSecondsTests', () {
    test('testReadyTimeFromTapAndCall', () {
      expect(TwelveSeconds.readyTime(tapToShot: 5.234, callToShot: 0.612), closeTo(4.62, 1e-12));
      expect(TwelveSeconds.readyTime(tapToShot: 0.60, callToShot: 0.612), 0, reason: 'never before the tap');
      expect(TwelveSeconds.readyTime(tapToShot: 12.5, callToShot: 0.6), closeTo(11.9, 1e-12));
      expect(TwelveSeconds.readyTime(tapToShot: 13.0, callToShot: 0.6), isNull, reason: 'outside the 12 s');
      expect(TwelveSeconds.readyTime(tapToShot: double.nan, callToShot: 0.6), isNull);
    });

    test('testDocumentHasReadyOnlyWhenTheRoundHasIt', () {
      final r = Round.create();
      r.directions[0] = Direction.right;
      r.results[0] = TargetResult.hitFirst;
      r.firstShot[0] = 0.612;
      expect(
        RoundDocument.document(r).containsKey('ready'),
        isFalse,
        reason: 'a round without 12 Seconds times is the 7.0.7 document',
      );
      r.readyTime[0] = 4.62;
      final doc = RoundDocument.document(r);
      expect((doc['ready']! as List).length, Round.targetCount);
      final back = RoundDocument.roundFromJson(r.id, RoundDocument.json(r));
      expect(back.readyTime[0], 4.62);
      expect(back.readyTime[1], isNull);
      expect(back.readyTime, r.readyTime);
      // CSV is unchanged by it
      final plain = r.copy()..readyTime[0] = null;
      final model = BreakDistanceModel();
      expect(CSVExport.csv(rounds: [r], breakModel: model), CSVExport.csv(rounds: [plain], breakModel: model));
    });

    test('testSanitizeDropsTimesOutsideTheWindow', () {
      final r = Round.create();
      r.readyTime[0] = 4.6;
      r.readyTime[1] = -1;
      r.readyTime[2] = 12.01;
      r.readyTime[3] = double.infinity;
      r.readyTime[4] = 12;
      final s = Validation.sanitized(r);
      expect(s.readyTime.take(5), [4.6, null, null, null, 12]);
    });

    test('testUndoRetimeAndNoTargetFollowTheReadyTime', () {
      final r = Round.create()
        ..place = 'Al Ain'
        ..field = 1;
      final s = RoundSession(round: r)..start();
      s.recordTiming(0, firstShot: 0.6, secondShot: null, callLevel: 90, readyTime: 4.62, mic: 'External microphone');
      expect(s.round.readyTime[0], 4.62);
      s.retime(0);
      expect(s.round.readyTime[0], isNull, reason: 'Re-time clears it with the times');
      s.undo();
      expect(s.round.readyTime[0], 4.62, reason: 'undo puts it back');
      s.noTarget();
      expect(s.round.readyTime[0], isNull, reason: 'NO TARGET clears it');
      s.undo();
      expect(s.round.readyTime[0], 4.62);
    });

    test('testReportBandsMeansAndBestSecond', () {
      // second 4: 5 targets, 4 hit (80 %). second 6: 6 targets, 3 hit (50 %). second 2: 2 targets, 2 hit (too few).
      final a = _round(
        [4.1, 4.2, 4.5, 4.7, 4.9, 6.0, 6.1, 6.2, 6.3, 6.4, 6.5, 2.5, 2.6],
        [_g, _g, _y, _g, _r, _g, _y, _g, _r, _r, _r, _g, _g],
      );
      final b = _round([11.99, 12.0], [_r, _g])..results[1] = null; // no result: left out
      final c = _round([3.0], [_g])..firstShot[0] = null; // no 1st shot time: left out
      final plain = Round.create(); // no 12 Seconds times at all
      final rep = TwelveSeconds.report([a, b, c, plain]);

      expect(rep.rounds, 2);
      expect(rep.targets, 14);
      expect(rep.hits, 9);
      expect(rep.bands.length, 12);
      expect([for (final x in rep.bands) x.targets], [0, 0, 2, 0, 5, 0, 6, 0, 0, 0, 0, 1]);
      expect([rep.bands[4].hitFirst, rep.bands[4].hitSecond, rep.bands[4].lost], [3, 1, 1]);
      expect(rep.bands[4].label, '4 to 5 s');
      expect(rep.bands[4].hitRate, closeTo(0.8, 1e-12));
      expect(rep.bands[0].hitRate, isNull);
      expect(rep.best, 4, reason: '80 % of 5 beats 50 % of 6; 2 of 2 is too few');
      expect(rep.tallestBand, 6);
      expect(rep.points[0], const TwelveSecondsPoint(call: 4.1, shot: 4.1 + 0.6, result: TargetResult.hitFirst));
      expect(
        rep.meanCall,
        closeTo((4.1 + 4.2 + 4.5 + 4.7 + 4.9 + 6.0 + 6.1 + 6.2 + 6.3 + 6.4 + 6.5 + 2.5 + 2.6 + 11.99) / 14, 1e-9),
      );
      expect(rep.meanShot, closeTo(rep.meanCall! + 0.6, 1e-9));
      expect(rep.summary, [
        '14 targets from 2 rounds, 9 hit (64 %).',
        'On average the call comes 5.5 s after the tap and the 1st shot at 6.1 s.',
        'Best: calls 4 to 5 s after the tap, 80 % hit (4 of 5).',
        'Hits: call at 4.5 s on average. Lost: 7.2 s.',
      ]);
    });

    test('testLinesOfOneRoundForTheShotRecord', () {
      final r = _round([4.62, 6.0], [_g, _r])..startStation = 3;
      r.firstShot[0] = 0.612;
      r.directions[1] = Direction.left;
      r.results[2] = TargetResult.hitSecond; // timed, but armed automatically
      r.directions[2] = Direction.right;
      r.firstShot[2] = 0.7;
      r.readyTime[3] = 5.0; // a call, no 1st shot time yet
      expect(TwelveSeconds.hasTimes(r), isTrue);
      expect(TwelveSeconds.hasTimes(Round.create()), isFalse);
      final lines = TwelveSeconds.lines(r);
      expect(lines.length, 25);
      expect(TwelveSeconds.lineHeads, ['Target', 'Station', 'Direction', 'Call', '1st shot', 'Result']);
      expect(lines[0].cells, ['1', '3', 'Straight', '4.62 s', '5.23 s', '1st barrel']);
      expect(lines[1].cells, ['2', '4', 'Left', '6.00 s', '6.60 s', 'Lost']);
      expect(lines[2].cells, ['3', '5', 'Right', '–', '–', '2nd barrel']);
      expect(lines[3].cells, ['4', '1', '–', '5.00 s', '–', '–']);
      expect(lines[24].cells, ['25', '2', '–', '–', '–', '–']);
      expect(lines[0].shot, closeTo(4.62 + 0.612, 1e-12));
      expect(lines[2].call, isNull);
    });

    test('testReportWithoutTimesAndTies', () {
      final none = TwelveSeconds.report([Round.create()]);
      expect(none.isEmpty, isTrue);
      expect(none.best, isNull);
      expect(none.tallestBand, 1);
      expect(none.summary, [
        'No 12 Seconds times yet. They are saved for every target armed with a tap on 12 Seconds.',
      ]);

      // too few in every second
      final few = TwelveSeconds.report([
        _round([1.0, 2.0, 3.0], [_g, _g, _r]),
      ]);
      expect(few.best, isNull);
      expect(few.summary[2], 'Best second: not yet. A second needs 5 targets before it is compared.');

      // equal rates: the second with more targets, then the earlier one
      final hit5 = List.filled(5, _g), hit6 = List.filled(6, _g);
      final tie = TwelveSeconds.report([
        _round([3.1, 3.2, 3.3, 3.4, 3.5], hit5),
        _round([7.1, 7.2, 7.3, 7.4, 7.5, 7.6], hit6),
        _round([9.1, 9.2, 9.3, 9.4, 9.5, 9.6], hit6),
      ]);
      expect(tie.best, 7);
      expect(TwelveSeconds.percent(0, 0), '–');
      expect(TwelveSeconds.seconds(4.649), '4.6 s');
    });
  });
}
