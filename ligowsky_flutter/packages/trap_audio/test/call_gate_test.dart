// Twin of Packages/ShotTimer/Tests/ShotTimerTests/CallGateTests.swift: same tests, same names.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/trap_audio.dart';

void main() {
  /// The 7.0.7 automatic call gate (`gateValue` / `showGate` in the page), which keeps the next shooter's call out.
  group('CallGateTests', () {
    test('testAutoIsTheDefaultWithASixDbMargin', () {
      final s = TimerSettings();
      expect(s.gateMode, CallGateMode.auto);
      expect(s.gateMargin, 6);
      expect(s.detectorConfig.gateDb, isNull, reason: 'no gate until the round has call levels');
    });

    test('testAutoWaitsForThreeTimedTargets', () {
      final s = TimerSettings();
      expect(CallGate.value(s, callLevels: [null, 101, null, 104], beep: false), isNull);
      expect(CallGate.status(s, callLevels: [101, 104], beep: false), 'Call gate starts after 3 timed targets.');
      expect(CallGate.value(s, callLevels: [101, null, 104, 99], beep: false), 95); // median 101 − 6
      expect(
        CallGate.status(s, callLevels: [101, null, 104, 99], beep: false),
        'Call gate: 95 dB (athlete call 101 dB).',
      );
    });

    test('testAutoUsesTheMedianOfTheLastTenInTargetOrder', () {
      final s = TimerSettings()..gateMargin = 8;
      // twelve levels: the first two (60, 60) fall out of the window of ten
      final levels = <double?>[
        60, 60, 100, 102, 104, 106, 108, 110, 112, 114, 116, 118, //
        ...List<double?>.filled(13, null),
      ];
      expect(CallGate.value(s, callLevels: levels, beep: false), 109 - 8); // (108 + 110) / 2
      expect(CallGate.median([3, 1, 2]), 2);
      expect(CallGate.median([4, 1, 3, 2]), 2.5);
    });

    test('testFixedOffAndBeep', () {
      final s = TimerSettings()
        ..gateMode = CallGateMode.fixed
        ..gateDb = 97;
      final levels = <double?>[104, 105, 106];
      expect(CallGate.value(s, callLevels: [], beep: false), 97);
      expect(CallGate.status(s, callLevels: [], beep: false), 'Call gate: 97 dB (fixed).');
      expect(
        CallGate.value(s, callLevels: levels, beep: true),
        isNull,
        reason: 'Beep start: the beep is the start, no gate',
      );
      s.gateMode = CallGateMode.off;
      expect(CallGate.value(s, callLevels: levels, beep: false), isNull);
      expect(CallGate.status(s, callLevels: levels, beep: false), 'Call gate off.');
    });

    test('testResolvedSettingsCarryTheGateToTheDetector', () {
      final r = CallGate.resolved(TimerSettings(), callLevels: [100, 102, 104], beep: false);
      expect(r.gateDb, 96);
      expect(r.detectorConfig.gateDb, 96);
    });

    test('testOldSavedSettingsLoad', () {
      Map<String, Object?> json(String text) => jsonDecode(text) as Map<String, Object?>;
      final none = TimerSettings.fromJson(
        json('{"callDb":84,"shotDb":112,"echoMs":120,"offset":120,"minCallMs":80,"secondWinMs":1000}'),
      );
      expect(none.callDb, 84);
      expect(none.gateMode, CallGateMode.auto, reason: "the port's gate was off by default; 7.0.7's was Auto");
      final fixed = TimerSettings.fromJson(json('{"callDb":85,"gateDb":95}'));
      expect(fixed.gateMode, CallGateMode.fixed);
      expect(fixed.gateDb, 95);
      final s = TimerSettings()
        ..gateMode = CallGateMode.off
        ..gateMargin = 9;
      expect(TimerSettings.fromJson(json(jsonEncode(s.toJson()))), s);
    });
  });
}
