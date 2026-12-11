// Twin of Packages/TrapCore/Tests/TrapCoreTests/ValidationAndPerformanceTests.swift (9 tests).

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

Round _clean() {
  final r = Round(id: 'r', createdAt: '2026-10-22T07:00:00.000Z', date: '2026-10-22', startTime: '09:30');
  r.directions[0] = Direction.left;
  r.results[0] = TargetResult.hitFirst;
  r.firstShot[0] = 0.7;
  return r;
}

String _two(int v) => v.toString().padLeft(2, '0');

List<Round> _manyRounds(int n) => [
  for (var k = 0; k < n; k++)
    () {
      final day = '2026-${_two(1 + k % 12)}-${_two(1 + k % 28)}';
      final r = Round(id: 'r$k', createdAt: '${day}T07:00:00.000Z', date: day, startTime: '09:00');
      r.scheme = 1 + k % 10;
      r.startStation = 1 + k % 5;
      for (var i = 0; i < 25; i++) {
        r.directions[i] = Direction.values[(i + k) % 3];
        r.results[i] = TargetResult.values[(i * 7 + k) % 3];
        r.firstShot[i] = 0.6 + ((i * 13 + k) % 30) / 100;
        if (i % 3 == 0) r.secondShot[i] = r.firstShot[i]! + 0.3;
      }
      return r;
    }(),
];

/// Swift's `measure` runs the block ten times and reports the average, without a pass mark. The twin does the
/// same and prints the average; the budget itself is checked on a phone (docs/performance.md).
void _measure(String what, void Function() block) {
  const runs = 10;
  final watch = Stopwatch()..start();
  for (var k = 0; k < runs; k++) {
    block();
  }
  watch.stop();
  // ignore: avoid_print
  print('$what: ${(watch.elapsedMicroseconds / runs / 1000).toStringAsFixed(1)} ms average of $runs runs');
}

void main() {
  group('ValidationAndPerformanceTests', () {
    test('testCleanRoundHasNoIssues', () {
      expect(Validation.issues(_clean()), isEmpty);
    });

    test('testIssuesAreFound', () {
      final r = _clean();
      r.date = '22/10/2026';
      r.startTime = '9:30';
      r.startStation = 7;
      r.scheme = 11;
      r.session = 0;
      r.notes = 'x' * 2001;
      r.temperature = 80;
      r.humidity = -1;
      r.firstShot[1] = 9;
      r.firstShot[2] = 0.8;
      r.secondShot[2] = 0.5;
      // with start station 7 these are station 2: three rights
      r.directions[0] = Direction.right;
      r.directions[5] = Direction.right;
      r.directions[10] = Direction.right;
      final issues = Validation.issues(r);
      expect(issues, contains(const ValidationIssue.badDate('22/10/2026')));
      expect(issues, contains(const ValidationIssue.badStartTime('9:30')));
      expect(issues, contains(const ValidationIssue.badStartStation(7)));
      expect(issues, contains(const ValidationIssue.badScheme(11)));
      expect(issues, contains(const ValidationIssue.badSession(0)));
      expect(issues, contains(const ValidationIssue.textTooLong(field: 'Notes', limit: 2000)));
      expect(issues, contains(const ValidationIssue.temperatureOutOfRange(80)));
      expect(issues, contains(const ValidationIssue.humidityOutOfRange(-1)));
      expect(issues, contains(const ValidationIssue.shotTimeOutOfRange(target: 1, seconds: 9)));
      expect(issues, contains(const ValidationIssue.secondBeforeFirst(target: 2)));
      expect(issues, contains(const ValidationIssue.stationOverQuota(station: 2)));
      expect(issues[0].message, isNotEmpty);
    });

    test('testSanitizedFixesWhatItCan', () {
      final r = _clean();
      r.place = '  Capri Range \n';
      r.notes = 'n' * 2500;
      r.temperature = 99;
      r.humidity = double.nan;
      r.firstShot[1] = 9;
      r.firstShot[2] = 0.8;
      r.secondShot[2] = 0.5;
      r.session = 0;
      r.field = 0;
      r.noTarget[3] = -4;
      final s = Validation.sanitized(r);
      expect(s.place, 'Capri Range');
      expect(s.notes.length, 2000);
      expect(s.temperature, 60);
      expect(s.humidity, isNull);
      expect(s.firstShot[1], isNull);
      expect(s.firstShot[2], 0.8);
      expect(s.secondShot[2], isNull);
      expect(s.session, 1);
      expect(s.field, isNull);
      expect(s.noTarget[3], 0);
      expect(Validation.issues(s).where((i) => i.kind == ValidationIssueKind.textTooLong), isEmpty);
    });

    test('testCSVFormulaInjectionIsNeutralised', () {
      expect(
        CSVExport.cell('=HYPERLINK("x")'),
        '"\'=HYPERLINK(""x"")"',
        reason: 'prefixed, then quoted because of the quotes',
      );
      expect(CSVExport.cell('+1'), "'+1");
      expect(CSVExport.cell('-note'), "'-note");
      expect(CSVExport.cell('@me'), "'@me");
      expect(CSVExport.cell(-20), '-20', reason: 'numbers are untouched');
      expect(CSVExport.cell(-0.5), '-0.5');
      expect(CSVExport.cell('plain'), 'plain');
    });

    test('testSafeIntegersAndSharedEnums', () {
      expect(JSMath.safeInt(3.9), 3);
      expect(JSMath.safeInt(double.nan), isNull);
      expect(JSMath.safeInt(1e300), isNull);
      final r = RoundDocument.round('x', {
        'date': '2026-10-01',
        'createdAt': '2026-10-01T05:00:00.000Z',
        'session': 1e300,
        'field': double.infinity,
        'nt': [1e300, 2],
      });
      expect(r.session, 1);
      expect(r.field, isNull);
      expect(r.noTarget.take(2), [0, 2]);
      expect(JSText.number(1e19), '1e+19');
      expect(CSVExport.cell(1e19), '1e+19', reason: 'no Int64 overflow');
      expect(Sky.fromRaw('part')?.displayName, 'Part cloud');
      expect(Wind.fromRaw('strong')?.displayName, 'Strong');
      expect(Sky.names, ['Sun', 'Part cloud', 'Overcast', 'Rain']);
    });

    test('testDisplayError', () {
      expect(
        DisplayError.any(const ValidationIssue.badScheme(0)).message,
        'Scheme 0 does not exist; schemes run 1 to 10.',
      );
      expect(DisplayError.any(StateError('x')).message, 'Something went wrong.');
      expect(const DisplayError('A', recovery: 'B').text, 'A B');
    });

    // performance budgets (see docs/performance.md)

    test('testAnalysisOfAThousandRoundsIsFast', () {
      final rounds = _manyRounds(1000);
      // budget: well under 0.5 s on a phone
      _measure('analysis of 1000 rounds', () {
        Analysis.tables(rounds);
        Analysis.trapAnalysis(rounds, scheme: 2);
        Analysis.overview(rounds);
      });
    });

    test('testCSVOfAThousandRoundsIsFast', () {
      final rounds = _manyRounds(1000), model = BreakDistanceModel();
      late String csv;
      _measure('CSV of 1000 rounds', () => csv = CSVExport.csv(rounds: rounds, breakModel: model));
      expect(csv.split('\n').length, 25001, reason: '25,000 rows and the header');
    });

    test('testDocumentRoundTripIsFast', () {
      final rounds = _manyRounds(200);
      _measure('document round trip of 200 rounds', () {
        for (final r in rounds) {
          RoundDocument.roundFromJson(r.id, RoundDocument.json(r));
        }
      });
    });
  });
}
