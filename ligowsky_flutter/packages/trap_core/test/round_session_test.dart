// Twin of Packages/TrapCore/Tests/TrapCoreTests/RoundSessionTests.swift (6 tests).

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

Round _ready() {
  final r = Round(id: 'r', createdAt: '2026-10-22T07:00:00.000Z', date: '2026-10-22', startTime: '09:30');
  r.place = 'Capri';
  r.field = 2;
  r.sky = 'sun';
  r.temperature = 24;
  r.humidity = 50;
  return r;
}

/// The error [body] throws, which must be a [RoundSessionError].
RoundSessionError _error(void Function() body) {
  try {
    body();
  } on RoundSessionError catch (e) {
    return e;
  }
  fail('nothing was thrown');
}

const _pattern = [Direction.right, Direction.right, Direction.straight, Direction.left, Direction.left];

void main() {
  group('RoundSessionTests', () {
    test('testStartGuardsSetup', () {
      final s = RoundSession(
        round: Round(id: 'r', createdAt: '', date: '2026-10-22', startTime: ''),
      );
      expect(s.phase, RoundPhase.setup);
      final e = _error(s.start);
      expect(e, const RoundSessionError.missingSetup([SetupField.range, SetupField.field]));
      expect(e.message, 'Enter Range, Field before you start.');
      expect(_error(() => s.record(direction: Direction.left)), const RoundSessionError.notRecording());
      // weather is optional: range and field are enough
      final bare = Round(id: 'b', createdAt: '', date: '2026-10-22', startTime: '');
      bare.place = 'Kongunadu (KRC)';
      bare.field = 1;
      final noWeather = RoundSession(round: bare);
      expect(noWeather.start, returnsNormally);
      expect(noWeather.phase, RoundPhase.recording);
      final ok = RoundSession(round: _ready());
      expect(ok.start, returnsNormally);
      expect(ok.phase, RoundPhase.recording);
      ok.editSetup();
      expect(ok.phase, RoundPhase.setup);
      expect(ok.start, returnsNormally, reason: 'second start has no guard');
    });

    test('testEntryAdvancesAndCompletes', () {
      final s = RoundSession(round: _ready())..start();
      expect(s.index, 0);
      expect(s.record(direction: Direction.right), isFalse);
      expect(s.index, 0, reason: 'direction alone does not advance');
      expect(s.record(result: TargetResult.hitFirst), isFalse);
      expect(s.index, 1);
      // a wrongly picked starting station can be corrected after targets are in; the stations are relabelled
      expect(() => s.updateSetup((r) => r.startStation = 3), returnsNormally);
      expect(s.round.station(0), 3);
      expect(() => s.updateSetup((r) => r.startStation = 1), returnsNormally);
      expect(() => s.updateSetup((r) => r.place = 'Elsewhere'), returnsNormally);
      // fill the rest respecting the station rule: the k-th visit to a station gets [R,R,S,L,L][k], k = i / 5
      var completed = false;
      for (var i = 1; i < 25; i++) {
        completed = s.record(direction: _pattern[i ~/ 5], result: TargetResult.lost);
      }
      expect(completed, isTrue);
      expect(s.phase, RoundPhase.complete);
      expect(s.isComplete, isTrue);
      s.previous();
      expect(s.phase, RoundPhase.recording);
      expect(s.index, 23);
    });

    test('testStationQuotaGuard', () {
      final s = RoundSession(round: _ready())..start();
      // targets 0, 5, 10 are all station 1 (start station 1): two rights allowed, the third refused
      s.record(direction: Direction.right, result: TargetResult.hitFirst);
      s.select(5);
      s.record(direction: Direction.right, result: TargetResult.hitFirst);
      s.select(10);
      final e = _error(() => s.record(direction: Direction.right));
      expect(e, const RoundSessionError.directionFull(station: 1, direction: Direction.right));
      expect(e.recovery, isNotNull);
      expect(s.round.directions[10], isNull, reason: 'nothing changed on error');
      s.record(direction: Direction.straight);
      expect(
        () => s.record(direction: Direction.straight),
        returnsNormally,
        reason: 're-entering the same direction is not a quota violation',
      );
    });

    test('testNoTargetAndUndo', () {
      final s = RoundSession(round: _ready())..start();
      s.record(direction: Direction.left);
      s.recordTiming(0, firstShot: 0.7, secondShot: null, callLevel: 90, mic: 'External microphone');
      s.skipTiming(0);
      s.noTarget();
      expect(s.round.directions[0], isNull);
      expect(s.round.firstShot[0], isNull);
      expect(s.round.noTarget[0], 1);
      expect(s.skipped.contains(0), isFalse);
      expect(s.undo(), 'No target undone. Target 1 is back as it was.');
      expect(s.round.directions[0], Direction.left);
      expect(s.round.firstShot[0], 0.7);
      expect(s.round.noTarget[0], 0);
      expect(s.skipped.contains(0), isTrue);
      expect(s.undo(), 'Target 1 is back in the timing queue.');
      expect(s.undo(), 'Time removed from target 1.');
      expect(s.round.firstShot[0], isNull);
      expect(s.undo(), 'Target 1 is back as it was.');
      expect(s.round.directions[0], isNull);
      expect(_error(s.undo), const RoundSessionError.nothingToUndo());
    });

    test('testUndoStackIsBounded', () {
      final s = RoundSession(round: _ready())..start();
      for (var k = 0; k < 80; k++) {
        s.recordTiming(3, firstShot: 0.6, secondShot: null, callLevel: null, mic: '');
      }
      expect(s.undoStack.length, RoundSession.undoLimit);
    });

    test('testInitFromExistingRound', () {
      final r = _ready();
      for (var i = 0; i < 25; i++) {
        r.directions[i] = _pattern[i ~/ 5];
        r.results[i] = TargetResult.hitFirst;
      }
      expect(RoundSession(round: r).phase, RoundPhase.complete);
      r.results[7] = null;
      final s = RoundSession(round: r);
      expect(s.phase, RoundPhase.recording);
      expect(s.index, 7);
      expect(s.hasStarted, isTrue);
    });
  });
}
