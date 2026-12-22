// Tests with no Swift twin: what the Dart port adds or does differently (copies and value equality in place of
// Swift value types, JSON maps in place of Codable, the hand-written number text), and the moves of RoundSession,
// the messages and the edges that the 48 twins do not reach.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

Round _round() {
  final r = Round(id: 'r', createdAt: '2026-10-22T07:00:00.000Z', date: '2026-10-22', startTime: '09:30');
  r.place = 'Capri';
  r.field = 2;
  return r;
}

const _pattern = [Direction.right, Direction.right, Direction.straight, Direction.left, Direction.left];

Round _full() {
  final r = _round();
  for (var i = 0; i < 25; i++) {
    r.directions[i] = _pattern[i ~/ 5];
    r.results[i] = TargetResult.hitFirst;
  }
  return r;
}

void main() {
  group('number text', () {
    test('JSText.number follows the Swift rules outside the usual range', () {
      expect(JSText.number(double.nan), 'NaN');
      expect(JSText.number(double.infinity), 'Infinity');
      expect(JSText.number(double.negativeInfinity), '-Infinity');
      expect(JSText.number(-0.0), '0');
      expect(JSText.number(0.1 + 0.2), '0.30000000000000004');
      expect(JSText.number(0.0001), '0.0001');
      expect(JSText.number(0.00001), '1e-5', reason: 'Swift switches to the exponent under 0.0001');
      expect(JSText.number(1.5e-7), '1.5e-7');
      expect(JSText.number(-1e19), '-1e+19');
      expect(JSText.number(9007199254740991), '9007199254740991');
      expect(JSText.number(9007199254740992), '9007199254740992.0', reason: 'as Swift prints 2^53 itself');
      expect(JSText.number(123456.789), '123456.789');
    });

    test('JSText.fixed prints the exact binary value', () {
      expect(JSText.fixed(1.45, 1), '1.4', reason: '1.45 is stored just under 1.45');
      expect(JSText.fixed(8.345, 2), '8.35', reason: '8.345 is stored just over 8.345');
      expect(JSText.fixed(0.5, 0), '1');
      expect(JSText.fixed(1.5, 0), '2');
      expect(JSText.fixed(999.9999, 2), '1000.00');
      expect(JSText.fixed(0.000001, 3), '0.000');
      expect(JSText.fixed(5e-324, 2), '0.00', reason: 'the smallest double');
      expect(JSText.fixed(123456789012, 2), '123456789012.00');
      expect(JSText.fixed(1e20, 1), '100000000000000000000.0');
      expect(JSText.fixed(2.5, 3), '2.500');
      expect(JSText.fixed(1e21, 2), '1e+21', reason: 'from 1e21 on toFixed gives the plain number text');
      expect(JSText.fixed(double.nan, 2), 'NaN');
      expect(JSText.fixed(1.5, -1), '1.5');
    });

    test('JSText.fixed agrees with toStringAsFixed on a spread of values', () {
      // not used by the port (phase A2: "do not use toStringAsFixed"), but both claim the JavaScript result
      for (var k = 0; k < 4000; k++) {
        final v = (k * 7919 % 100003) / 997 - 40;
        for (final d in const [0, 1, 2, 3]) {
          expect(JSText.fixed(v, d), v.toStringAsFixed(d), reason: '$v to $d places');
        }
      }
    });

    test('JSMath', () {
      expect(JSMath.round(0.5), 1);
      expect(JSMath.round(-0.5), 0);
      expect(JSMath.safeInt(-3.9), -3);
      expect(JSMath.safeInt(9007199254740992), isNull);
      expect(JSMath.exactInt(3), 3);
      expect(JSMath.exactInt(3.5), isNull);
      expect(JSMath.exactInt(1e300), isNull);
      expect(JSMath.exactInt(double.nan), isNull);
    });

    test('SwiftText and the stable sort', () {
      expect(SwiftText.trimSpaces(' \t a b  '), 'a b');
      expect(SwiftText.trimSpaces('a\n'), 'a\n', reason: 'line breaks stay, as in Swift');
      expect(SwiftText.integer('+12'), 12);
      expect(SwiftText.integer(' 12'), isNull);
      expect(SwiftText.integer('0x10'), isNull);
      expect(SwiftText.count('a😀b'), 3);
      expect(SwiftText.prefix('😀😀😀😀', 2), '😀😀');
      expect(SwiftText.prefix('ab', 5), 'ab');
      // 100 pairs with only ten different keys: the order inside a key must not change
      final pairs = [for (var i = 0; i < 100; i++) (key: i * 37 % 10, seq: i)];
      final sorted = stableSorted(pairs, (a, b) => a.key < b.key);
      for (var i = 1; i < sorted.length; i++) {
        final a = sorted[i - 1], b = sorted[i];
        expect(a.key < b.key || (a.key == b.key && a.seq < b.seq), isTrue, reason: 'position $i');
      }
      expect(stableSorted(<int>[], (a, b) => a < b), isEmpty);
      expect(listEquals([1, 2], [1, 2]), isTrue);
      expect(listEquals([1, 2], [1, 3]), isFalse);
      expect(listEquals([1], [1, 2]), isFalse);
    });

    test('shared names', () {
      expect(AppConstants.displayName, 'LIGOWSKY LAB');
      expect(AppConstants.exportName, 'LIGOWSKY-LAB');
      expect(AppConstants.publisherLine, 'LIGOWSKY LAB is a product of Artha Gnanam Catalysts LLP.');
      expect(AppConstants.bundleID, 'com.arthagnanam.ligowsky');
      expect(AppConstants.storeName, 'LIGOWSKY');
      expect(AppConstants.recordingsFolder, 'Recordings');
      expect(Wind.names, ['Calm', 'Light', 'Moderate', 'Strong']);
      expect(Sky.fromRaw('fog'), isNull);
      expect(Wind.fromRaw(''), isNull);
      expect(Sky.rain.rawValue, 'rain');
      expect(Wind.calm.rawValue, 'calm');
      expect(Direction.left.arrow, '↖');
      expect(Direction.fromRaw('-'), isNull);
      expect(TargetResult.fromRaw('x'), isNull);
      expect(Schemes.numbers, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
      expect(Schemes.machine(scheme: 11, station: 1, direction: Direction.left), isNull);
      expect(Schemes.machine(scheme: 1, station: 6, direction: Direction.left), isNull);
      expect(Grade.of(0), 0);
      expect(Grade.of(1), 4);
    });
  });

  group('copies and equality', () {
    test('a copy of a round is equal and independent', () {
      final a = _full()
        ..temperature = 24
        ..firstShot[3] = 0.7
        ..timerMic[3] = 'External microphone'
        ..noTarget[4] = 1;
      final b = a.copy();
      expect(b, a);
      expect(b.hashCode, a.hashCode);
      b.directions[0] = Direction.left;
      expect(b == a, isFalse);
      expect(a.directions[0], Direction.right, reason: 'the copy has its own lists');
      for (final change in <void Function(Round r)>[
        (r) => r.id = 'other',
        (r) => r.notes = 'n',
        (r) => r.temperature = 25,
        (r) => r.results[24] = TargetResult.lost,
        (r) => r.firstShot[3] = 0.71,
        (r) => r.timerMic[3] = 'Phone',
        (r) => r.noTarget[4] = 2,
        (r) => r.callLevel[0] = 80,
        (r) => r.secondShot[0] = 1,
      ]) {
        final c = a.copy();
        change(c);
        expect(c == a, isFalse);
      }
    });

    test('small value types compare by value', () {
      expect(Schemes.machine(scheme: 2, station: 1, direction: Direction.right), Schemes.table[2]![0]);
      expect(Schemes.table[2]![0].hashCode, Schemes.table[2]![0].hashCode);
      expect(Schemes.table[2]![0] == Schemes.table[2]![1], isFalse);
      expect(DirectionCounts(right: 1), DirectionCounts(right: 1));
      expect(DirectionCounts(right: 1).hashCode, DirectionCounts(right: 1).hashCode);
      expect(ResultCounts(lost: 2).hashCode, ResultCounts(lost: 2).hashCode);
      expect(ResultCounts(hitFirst: 1, hitSecond: 2).hits, 3);
      final odds = DirectionOdds(right: 0.5, straight: 0.25, left: 0.25);
      expect(odds, DirectionOdds(right: 0.5, straight: 0.25, left: 0.25));
      expect(odds.hashCode, DirectionOdds(right: 0.5, straight: 0.25, left: 0.25).hashCode);
      expect([for (final d in Direction.values) odds[d]], [0.5, 0.25, 0.25]);
      expect(RoundStats(rounds: 1).hashCode, RoundStats(rounds: 1).hashCode);
      const row = AnalysisRow(key: 'Left', targets: 4, hits: 3, firstShotHits: 2);
      expect(row, const AnalysisRow(key: 'Left', targets: 4, hits: 3, firstShotHits: 2));
      expect(row.hashCode, const AnalysisRow(key: 'Left', targets: 4, hits: 3, firstShotHits: 2).hashCode);
      expect(row.hitRate, 0.75);
      expect(const AnalysisRow(key: '', targets: 0, hits: 0, firstShotHits: 0).hitRate, 0);
      final split = ResultSplit(first: 1, lost: 1);
      expect(SplitRow(label: 'a', split: split), SplitRow(label: 'a', split: ResultSplit(first: 1, lost: 1)));
      expect(SplitRow(label: 'a', split: split).hashCode, SplitRow(label: 'a', split: split).hashCode);
      expect(split.toString(), 'ResultSplit(first: 1, second: 0, lost: 1)');
      expect(ResultSplit().hitText, '–');
      expect(ResultSplit().hitRate, 0);
      expect(const ClosedRange(1, 2).hashCode, const ClosedRange(1, 2).hashCode);
      expect(const ClosedRange(1, 2).toString(), '1.0...2.0');
      const timing = ResultTiming(count: 1, firstShot: 0.7, secondShot: null);
      expect(timing.hashCode, const ResultTiming(count: 1, firstShot: 0.7, secondShot: null).hashCode);
      const timingRow = ResultTimingRow(result: TargetResult.lost, timing: timing);
      expect(timingRow, const ResultTimingRow(result: TargetResult.lost, timing: timing));
      expect(timingRow.hashCode, const ResultTimingRow(result: TargetResult.lost, timing: timing).hashCode);
      const point = BreakPoint(forward: 3, across: 4, height: 2, distance: 5.4);
      expect(point, const BreakPoint(forward: 3, across: 4, height: 2, distance: 5.4));
      expect(point.hashCode, const BreakPoint(forward: 3, across: 4, height: 2, distance: 5.4).hashCode);
      expect(point.ground, 5);
      expect(ReportScope.all, ReportScope.all);
      expect(const ReportScope.latest(3), const ReportScope.latest(3));
      expect(const ReportScope.latest(3) == const ReportScope.latest(4), isFalse);
      expect(<ReportScope>{const ReportScope.round('a'), ReportScope.round('a'.toLowerCase())}.length, 1);
      expect(const FinalsFinish.eliminated(after: 10).hashCode, const FinalsFinish.eliminated(after: 10).hashCode);
      expect(FinalsFinish.gold == FinalsFinish.silver, isFalse);
    });

    test('snapshots and undo entries compare by value', () {
      final r = _full()..firstShot[2] = 0.7;
      final snap = TargetSnapshot.of(r, 2);
      expect(snap, TargetSnapshot.of(r.copy(), 2));
      expect(snap.hashCode, TargetSnapshot.of(r.copy(), 2).hashCode);
      expect(snap == TargetSnapshot.cleared, isFalse);
      expect(UndoEntry.entry(index: 2, before: snap), UndoEntry.entry(index: 2, before: snap));
      expect(UndoEntry.entry(index: 2, before: snap) == UndoEntry.timing(index: 2, before: snap), isFalse);
      expect(const UndoEntry.skip(index: 1).hashCode, const UndoEntry.skip(index: 1).hashCode);
      expect(
        UndoEntry.noTarget(index: 2, before: snap, wasSkipped: true) ==
            UndoEntry.noTarget(index: 2, before: snap, wasSkipped: false),
        isFalse,
      );
    });
  });

  group('errors', () {
    test('every RoundSessionError has a message', () {
      const full = RoundSessionError.directionFull(station: 3, direction: Direction.straight);
      expect(
        full.message,
        'Wrong entry. Station 3 already has 1 straight. Each station gets 2 right, 1 straight and 2 left.',
      );
      expect(full.text, '${full.message} ${full.recovery}');
      expect(full.toString(), full.text);
      expect(const RoundSessionError.notRecording().message, 'Start the round before recording targets.');
      expect(const RoundSessionError.notRecording().recovery, isNull);
      expect(const RoundSessionError.targetOutOfRange(25).message, 'There is no target 26.');
      expect(const RoundSessionError.nothingToUndo().message, 'Nothing to undo.');
      expect(const RoundSessionError.nothingToUndo().hashCode, const RoundSessionError.nothingToUndo().hashCode);
      expect(const RoundSessionError.missingSetup([SetupField.field]).message, 'Enter Field before you start.');
      expect(
        const RoundSessionError.missingSetup([SetupField.field]) ==
            const RoundSessionError.missingSetup([SetupField.range]),
        isFalse,
      );
    });

    test('every ValidationIssue has a message', () {
      expect(const ValidationIssue.badDate('x').message, 'The date "x" is not in the form yyyy-mm-dd.');
      expect(const ValidationIssue.badStartTime('x').message, 'The start time "x" is not in the form hh:mm.');
      expect(const ValidationIssue.badStartStation(7).message, 'Start station 7 is not between 1 and 5.');
      expect(const ValidationIssue.badSession(0).message, 'Session 0 must be 1 or more.');
      expect(
        const ValidationIssue.textTooLong(field: 'Notes', limit: 2000).message,
        'Notes is longer than 2000 characters.',
      );
      expect(const ValidationIssue.temperatureOutOfRange(80.6).message, 'Temperature 80 °C is outside -50 to 60.');
      expect(const ValidationIssue.humidityOutOfRange(-1).message, 'Humidity -1 % is outside 0 to 100.');
      expect(
        const ValidationIssue.humidityOutOfRange(double.nan).message,
        'Humidity NaN % is outside 0 to 100.',
        reason: 'Swift would stop here; the port prints the value',
      );
      expect(
        const ValidationIssue.shotTimeOutOfRange(target: 1, seconds: 9).message,
        'Target 2: a shot time of 9.0 s is outside 0 to 5 s.',
      );
      expect(const ValidationIssue.secondBeforeFirst(target: 2).message, 'Target 3: the 2nd shot is before the 1st.');
      expect(
        const ValidationIssue.stationOverQuota(station: 2).message,
        'Station 2 has more of one direction than the rule allows.',
      );
      expect(const ValidationIssue.badScheme(0).recovery, isNull);
      expect(const ValidationIssue.badScheme(0).hashCode, const ValidationIssue.badScheme(0).hashCode);
    });

    test('RoundDocumentError and DisplayError', () {
      expect(RoundDocumentError.notEncodable.message, 'This round has a value that cannot be saved.');
      expect(RoundDocumentError.notEncodable.recovery, isNotNull);
      expect(const DisplayError('A'), const DisplayError('A'));
      expect(const DisplayError('A').hashCode, const DisplayError('A').hashCode);
      expect(const DisplayError('A').text, 'A');
      final wrapped = DisplayError.any(RoundDocumentError.notEncodable);
      expect(wrapped.recovery, RoundDocumentError.notEncodable.recovery);
      expect(DisplayError.any(const FormatException('x'), fallback: 'No.').message, 'No.');
    });
  });

  group('validation edges', () {
    test('more issues and more repairs', () {
      final r = _round()
        ..shooter = 'x' * 201
        ..secondShot[0] = double.nan
        ..callLevel[0] = double.infinity
        ..temperature = double.nan
        ..timerMic[0] = ' ${'m' * 90} '
        ..noTarget[1] = 500
        ..firstShot[4] = -1
        ..secondShot[5] = 6
        ..humidity = 140;
      final issues = Validation.issues(r);
      expect(issues, contains(const ValidationIssue.textTooLong(field: 'Shooter', limit: 200)));
      expect(issues.where((i) => i.kind == ValidationIssueKind.shotTimeOutOfRange).length, 3);
      expect(issues.where((i) => i.kind == ValidationIssueKind.temperatureOutOfRange).length, 1);
      final s = Validation.sanitized(r);
      expect(s.shooter.length, 200);
      expect(s.secondShot[0], isNull);
      expect(s.callLevel[0], isNull);
      expect(s.temperature, isNull);
      expect(s.humidity, 100);
      expect(s.timerMic[0].length, 80);
      expect(s.noTarget[1], 99);
      expect(s.firstShot[4], isNull);
      expect(s.secondShot[5], isNull);
      expect(r.shooter.length, 201, reason: 'the input is not changed');
      expect(Validation.issues(s), isEmpty);
    });
  });

  group('round document edges', () {
    test('what is not JSON is refused, not written', () {
      final r = _round()..firstShot[0] = double.nan;
      expect(() => RoundDocument.json(r), throwsA(RoundDocumentError.notEncodable));
      expect(() => RoundDocument.jsonText({'a': DateTime(2026)}), throwsA(RoundDocumentError.notEncodable));
      expect(() => RoundDocument.jsonText({1: 'a'}), throwsA(RoundDocumentError.notEncodable));
      expect(() => RoundDocument.roundFromJson('x', '[1, 2]'), throwsFormatException);
      expect(() => RoundDocument.roundFromJson('x', 'not json'), throwsFormatException);
    });

    test('keys are sorted, and the pretty form reads back the same', () {
      final r = _full()
        ..temperature = 24.5
        ..firstShot[0] = 0.704;
      final now = DateTime.utc(2026, 11, 20, 8, 30, 15, 42);
      final compact = RoundDocument.json(r, now: now);
      final keys = (jsonDecode(compact) as Map<String, Object?>).keys.toList();
      expect(keys, [...keys]..sort());
      expect(compact, contains('"updatedAt":"2026-11-20T08:30:15.042Z"'));
      expect(compact, contains('"temp":24.5'));
      expect(compact, contains('"field":2'));
      final pretty = RoundDocument.json(r, now: now, pretty: true);
      expect(pretty, contains('\n'));
      expect(jsonDecode(pretty), jsonDecode(compact));
      expect(RoundDocument.roundFromJson('r', pretty), r);
    });

    test('nulls and wrong types in a document', () {
      final r = RoundDocument.round('x', {
        'field': null,
        'temp': null,
        'hum': null,
        'scheme': 3.5,
        'startStn': 9,
        'session': true,
        'dirs': 'RSL',
        'tmic': ['External microphone', 7],
        'nt': [2.5, -1, 'x', 20000],
        't1': [0.7, '0.8', true],
      }, now: DateTime.utc(2026, 11, 20));
      expect(r.field, isNull);
      expect(r.temperature, isNull);
      expect(r.scheme, Schemes.defaultScheme);
      expect(r.startStation, 1);
      expect(r.session, 1);
      expect(r.directions.every((d) => d == null), isTrue, reason: 'a direction text of the wrong length is dropped');
      expect(r.timerMic.take(3), ['External microphone', '', '']);
      expect(r.noTarget.take(5), [3, 0, 0, 9999, 0]);
      expect(r.firstShot.take(4), [0.7, null, null, null]);
      expect(r.createdAt, '2026-11-20T00:00:00.000Z');
      expect(RoundDocument.jsNumber(2.5), 2.5);
      expect(RoundDocument.jsNumber(double.nan).toString(), 'NaN');
    });

    test('dates and ids', () {
      final t = DateTime(2026, 3, 5, 7, 9);
      expect(DateText.day(t), '2026-03-05');
      expect(DateText.hourMinute(t), '07:09');
      expect(DateText.iso(DateTime.utc(2026, 3, 5, 7, 9, 1, 5)), '2026-03-05T07:09:01.005Z');
      final id = RoundID.make(now: DateTime.fromMillisecondsSinceEpoch(1795000000000));
      expect(id, matches(RegExp(r'^r[0-9a-z]+$')));
      expect(id.substring(1, id.length - 3), 1795000000000.toRadixString(36));
      expect(SessionID.base(date: '', startTime: '', shooter: 'A B', now: t), '20260305-0000-AB');
      expect(_round().displayTitle, '22-10-2026 | 09:30am | Capri');
      expect(
        SessionID.title(sessionId: 'abc', date: 'x', startTime: '', place: ''),
        'abc',
        reason: 'no date to show',
      );
      expect(
        SessionID.title(sessionId: '', date: '2026-11-13', startTime: 'ab:cd', place: ''),
        '13-11-2026',
        reason: 'a time that is not a number is left out',
      );
    });
  });

  group('RoundSession moves', () {
    test('next, previous and select wrap and reopen', () {
      final s = RoundSession(round: _full());
      expect(s.phase, RoundPhase.complete);
      expect(s.canUndo, isFalse);
      s.next();
      expect((s.index, s.phase), (1, RoundPhase.recording));
      s.start();
      expect(s.phase, RoundPhase.complete);
      s.previous();
      s.previous();
      expect(s.index, 24);
      s.next();
      expect(s.index, 0);
      expect(() => s.select(25), throwsA(const RoundSessionError.targetOutOfRange(25)));
      expect(() => s.select(-1), throwsA(const RoundSessionError.targetOutOfRange(-1)));
      expect(s.index, 0, reason: 'nothing changed on error');
    });

    test('the session works on its own copy of the round', () {
      final r = _round();
      final s = RoundSession(round: r)..start();
      s.record(direction: Direction.left, result: TargetResult.lost);
      expect(r.directions[0], isNull);
      expect(s.round.directions[0], Direction.left);
      final before = s.round;
      s.updateSetup((round) => round.place = 'Elsewhere');
      expect(before.place, 'Capri', reason: 'updateSetup swaps the round, it does not edit the old one');
      expect(s.round.place, 'Elsewhere');
      expect(RoundSession.missingSetup(Round(id: '', createdAt: '', date: '', startTime: '')..place = ' \t'), [
        SetupField.range,
        SetupField.field,
      ]);
    });

    test('skip, re-time and timing outside the round', () {
      final s = RoundSession(round: _round())..start();
      s.recordTiming(25, firstShot: 0.7, secondShot: null, callLevel: null, mic: '');
      s.skipTiming(-1);
      expect(s.canUndo, isFalse, reason: 'targets outside 0...24 are ignored');
      s.skipTiming(4);
      s.skipTiming(4);
      expect(s.undoStack.length, 1, reason: 'a second skip of the same target is not a step');
      expect(s.undoStack.single, const UndoEntry.skip(index: 4));
      s.recordTiming(4, firstShot: 0.71, secondShot: 1.1, callLevel: 88, mic: 'External microphone');
      s.retime(4);
      expect(s.skipped, isEmpty);
      expect(s.round.firstShot[4], isNull);
      expect(s.round.timerMic[4], '');
      expect(s.undo(), 'Time removed from target 5.');
      expect((s.round.firstShot[4], s.round.secondShot[4], s.round.callLevel[4]), (0.71, 1.1, 88));
      expect(s.round.timerMic[4], 'External microphone');
    });

    test('NO TARGET on a complete round reopens it, and undo completes it again', () {
      final s = RoundSession(round: _full());
      s.select(24);
      s.start();
      expect(s.phase, RoundPhase.complete);
      s.select(24);
      s.noTarget();
      expect(s.phase, RoundPhase.recording);
      expect(s.round.results[24], isNull);
      expect(s.round.noTarget[24], 1);
      expect(s.isComplete, isFalse);
      expect(s.undo(), 'No target undone. Target 25 is back as it was.');
      expect(s.phase, RoundPhase.complete);
      expect(s.round.noTarget[24], 0);
    });

    test('undo of the entry that completed the round reopens it', () {
      final r = _full()..results[24] = null;
      final s = RoundSession(round: r);
      expect((s.phase, s.index), (RoundPhase.recording, 24));
      expect(s.record(result: TargetResult.hitSecond), isTrue);
      expect(s.phase, RoundPhase.complete);
      expect(s.undo(), 'Target 25 is back as it was.');
      expect((s.phase, s.index), (RoundPhase.recording, 24));
      s.editSetup();
      expect(() => s.record(result: TargetResult.lost), throwsA(const RoundSessionError.notRecording()));
    });
  });

  group('break distance edges', () {
    test('settings as JSON, with the keys Swift writes', () {
      final s = BreakSettings(enabled: false, timingOffsetMs: 60, claySpeed: 27.5, shotSpeed: 400, shotSize: .s9);
      expect(s.toJson(), {
        'enabled': false,
        'timingOffsetMs': 60.0,
        'claySpeed': 27.5,
        'shotSpeed': 400.0,
        'shotSize': '9',
      });
      final back = BreakSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect(back, s);
      expect(back.hashCode, s.hashCode);
      expect(BreakSettings.fromJson(const {'shotSize': 'x', 'claySpeed': 'fast'}), BreakSettings());
      // settings saved by an earlier build, under the old name, still load
      final oldName = ['rel', 'easeD', 'elayMs'].join();
      expect(BreakSettings.fromJson({oldName: 60}).timingOffsetMs, 60.0);
      expect(BreakSettings.fromJson({oldName: 60, 'timingOffsetMs': 80}).timingOffsetMs, 80.0);
      expect(ShotSize.fromRaw('7.5'), ShotSize.s7_5);
      expect([for (final z in ShotSize.values) z.pelletMm], [2.5, 2.4, 2.25, 2.0]);
    });

    test('what cannot be computed is null', () {
      final m = BreakDistanceModel();
      double? at(double? t, {int scheme = 2, int station = 3}) =>
          m.distance(scheme: scheme, station: station, direction: Direction.straight, timeSec: t);
      expect(at(null), isNull);
      expect(at(double.nan), isNull);
      expect(at(0.05), isNull, reason: 'the shot time is not longer than the offset');
      expect(at(0.7, scheme: 12), isNull);
      expect(at(0.7, station: 0), isNull);
      expect(m.breakPoint(scheme: 2, station: 3, direction: Direction.straight, timeSec: null), isNull);
      final slowClay = BreakDistanceModel(settings: BreakSettings(claySpeed: 5));
      expect(
        slowClay.distance(scheme: 2, station: 3, direction: Direction.straight, timeSec: 0.7),
        isNull,
        reason: 'a clay this slow never reaches the height at 10 m',
      );
      final noShot = BreakDistanceModel(settings: BreakSettings(shotSpeed: 0));
      expect(noShot.distance(scheme: 2, station: 3, direction: Direction.straight, timeSec: 0.7), isNull);
      expect(m.shotTime(500), greaterThan(m.shotTime(80)), reason: 'beyond the table the last step is extended');
      final r = _round()
        ..results[0] = TargetResult.hitSecond
        ..firstShot[0] = 0.7
        ..results[1] = TargetResult.lost
        ..firstShot[1] = 0.7;
      expect(r.breakShot(0), 1, reason: 'a 2nd-barrel hit with only the 1st time');
      expect(r.breakShot(1), 0);
      expect(r.breakShot(2), 0);
      expect(r.breakDistance(0, m), isNull, reason: 'no direction');
    });
  });

  group('exports and reports', () {
    test('a NO TARGET press alone makes a CSV row; an empty target does not', () {
      final r = _round()..noTarget[6] = 2;
      final lines = CSVExport.csv(rounds: [r], breakModel: BreakDistanceModel()).split('\n');
      expect(lines.length, 2);
      expect(lines[0].split(',').length, 39);
      final cells = lines[1].split(',');
      expect(cells.length, 39);
      expect((cells[18], cells[19], cells[20], cells[38]), ('7', '2', '', '2'));
      expect(CSVExport.cell(true), 'true');
      expect(CSVExport.cell('\tx'), "'\tx");
      expect(CSVExport.cell('two\nlines'), '"two\nlines"');
    });

    test('report scope titles', () {
      final r = _full()..sessionId = '20261022-0930-MT';
      expect(ReportScope.all.title([r]), 'All rounds');
      expect(const ReportScope.round('r').title([r]), 'One round · 22-10-2026 | 09:30am | Capri');
      expect(const ReportScope.round('zz').title([r]), 'One round');
      final bare = Round(id: 'b', createdAt: '', date: 'someday', startTime: '');
      expect(const ReportScope.round('b').title([bare]), 'One round · someday');
      expect(const ReportScope.latest(0).apply([r]), isEmpty);
    });

    test('a report of nothing is empty, not an error', () {
      final rep = AnalysisReport(rounds: const [], scheme: 2, breakModel: BreakDistanceModel());
      expect(rep.results.targets, 0);
      expect(rep.byDirection, isEmpty);
      expect(rep.topLost, isEmpty);
      expect(rep.findings, isEmpty);
      expect(rep.breaks, isNull);
      expect(rep.timing, isNull);
      expect(rep.timingByResult, isNull);
      expect(rep.overview.averageScoreText, '–');
      expect(rep.overview.bestScoreText, '–');
      expect(rep.trap.fit, isNull);
      expect(Analysis.dominantScheme(const []), isNull);
      expect(Analysis.fitGeometry(const []), isNull);
      expect(Analysis.angleLabel('0'), 'straight');
      expect(Analysis.angleLabel('45R'), '45R');
    });

    test('conditions appear when the rounds carry them; a full round fills the overview', () {
      final r = _full()
        ..sky = 'sun'
        ..wind = 'light'
        ..temperature = 12
        ..humidity = 65
        ..results[0] = TargetResult.lost
        ..results[1] = TargetResult.hitSecond;
      final warm = r.copy()
        ..id = 'w'
        ..temperature = 30
        ..humidity = 30
        ..sky = 'rain';
      final mild = r.copy()
        ..id = 'm'
        ..temperature = 20
        ..humidity = 50;
      final rep = AnalysisReport(rounds: [r, warm, mild], scheme: 2);
      expect([for (final g in rep.conditions) g.title], AnalysisReport.conditionTitles);
      final byTitle = {
        for (final g in rep.conditions) g.title: [for (final row in g.rows) row.label],
      };
      expect(byTitle['Sky'], ['Sun', 'Rain']);
      expect(byTitle['Temperature'], Analysis.temperatureBands);
      expect(byTitle['Humidity'], Analysis.humidityBands);
      expect(rep.overview.fullRounds, 3);
      expect(rep.overview.averageScoreText, '24.0');
      expect(rep.overview.bestScoreText, '24');
      expect(rep.topLost.single.lostRate, closeTo(3 / 6, 1e-12));
      const fit = GeometryFit(b0: 0.5, b1: 0.002, b2: 0.01, r2: 0.4);
      expect(fit.predicted(angle: 45, height: 2), closeTo(0.61, 1e-12));
    });
  });

  group('finals edges', () {
    test('JSON has the shape of the Swift Codable', () {
      final f = FinalsRound.create(now: DateTime(2026, 11, 13, 10))
        ..started = true
        ..field = 3
        ..temperature = 21.5;
      for (var k = 0; k < 10; k++) {
        f.record(hit: true);
      }
      f.eliminate();
      final json = jsonDecode(jsonEncode(f.toJson())) as Map<String, Object?>;
      expect(json['finish'], {
        'eliminated': {'after': 10},
      });
      expect(json.containsKey('humidity'), isFalse, reason: 'Swift leaves an optional that is nil out');
      expect((json['results']! as List<Object?>).length, 30);
      expect((json['results']! as List<Object?>)[10], isNull);
      expect(json['field'], 3);
      expect(json['started'], isTrue);
      expect(FinalsRound.fromJson(json), f);
      expect(FinalsRound.fromJson(json).hashCode, f.hashCode);
      for (final finish in [FinalsFinish.gold, FinalsFinish.silver]) {
        expect(FinalsFinish.fromJson(jsonDecode(jsonEncode(finish.toJson()))), finish);
      }
      expect(FinalsFinish.gold.toJson(), {'gold': <String, Object?>{}});
      expect(FinalsFinish.fromJson('gold'), isNull);
      expect(FinalsFinish.fromJson(const <String, Object?>{'eliminated': 3}), isNull);
      final sparse = FinalsRound.fromJson(const {
        'id': 'f',
        'results': [true, 'x'],
        'cleared': [10, 'x'],
      });
      expect(
        [sparse.id, sparse.shot, sparse.cleared, sparse.started],
        [
          'f',
          1,
          [10],
          false,
        ],
      );
    });

    test('positions, copies and the steps that are ignored', () {
      expect(const FinalsFinish.eliminated(after: 10).position, '7th–8th');
      expect(const FinalsFinish.eliminated(after: 20).position, '4th');
      expect(const FinalsFinish.eliminated(after: 25).position, 'Bronze');
      expect(FinalsFinish.silver.position, 'Silver');
      expect((FinalsRound.firstStartPosition, FinalsRound.lastStartPosition, FinalsRound.type), (1, 8, 'Finals'));
      final f = FinalsRound(id: 'f', createdAt: '', date: '2026-11-13', startTime: '10:00');
      f.record(hit: true);
      expect(f.shot, 0, reason: 'not started');
      expect(f.canUndo, isFalse);
      f.undo();
      f.started = true;
      f.continueFinal();
      f.finishFinal(gold: true);
      expect([f.cleared, f.finish], [<int>[], null], reason: 'no stage is waiting');
      for (var k = 0; k < 10; k++) {
        f.record(hit: k.isEven);
      }
      expect((f.hits, f.lost, f.hitsThrough(4)), (5, 5, 2));
      f.continueFinal();
      final copy = f.copy();
      expect(copy, f);
      f.undo();
      expect(f.cleared, isEmpty, reason: 'undo takes the Continue back first');
      expect(copy.cleared, [10], reason: 'the copy has its own lists');
      expect(copy == f, isFalse);
      expect(f.machine(0)?.label, Schemes.machine(scheme: 2, station: 1, direction: Direction.right)?.label);
      expect(f.isFinished, isFalse);
    });

    test('analysis of no final, and a final still running', () {
      final none = FinalsAnalysis(const []);
      expect((none.finals, none.shot, none.hitRate, none.hitText), (0, 0, 0, '–'));
      expect(none.findings, isEmpty);
      final f = FinalsRound(id: 'f', createdAt: '', date: '2026-11-13', startTime: '10:00')..started = true;
      for (var k = 0; k < 7; k++) {
        f.record(hit: k != 2 && k != 3);
      }
      final a = FinalsAnalysis([f]);
      expect([for (final x in a.finishes) (x.label, x.count)], [('In progress', 1)]);
      expect(a.hitRate, closeTo(5 / 7, 1e-12));
      expect(a.longestRun, 3);
      expect(a.byTrap.first.split.hitRate, 0, reason: 'worst trap first');
      expect(a.findings, [
        'Hit 5 of 7 (71.4%) over this final.',
        'Most trouble going straight: 1 of 1 lost.',
        'Most misses at station 3: 1 of 1.',
        'Longest run without a miss: 3.',
        'Lost targets: 3, 4.',
      ]);
      final two = FinalsAnalysis([f, f.copy()]);
      expect(two.findings.first, 'Hit 10 of 14 (71.4%) over 2 finals.');
    });
  });
}
