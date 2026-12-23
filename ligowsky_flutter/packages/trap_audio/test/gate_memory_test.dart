// The gate from target 1 (`GateMemory`, the `seed` of `CallGate`) and the shot gate (`ShotGate`). Not in the Swift
// app yet, so these tests have no Swift twin.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/src/audio_detector.dart';
import 'package:trap_audio/trap_audio.dart';

import 'support/fakes.dart';
import 'support/synth.dart';

void main() {
  group('call gate from target 1', () {
    test('a remembered call level gates the first targets, 3 dB wider', () {
      final s = TimerSettings();
      expect(CallGate.value(s, callLevels: [], beep: false), isNull);
      expect(CallGate.value(s, callLevels: [], beep: false, seed: 104), 95); // 104 − 6 − 3
      expect(CallGate.value(s, callLevels: [101, 99], beep: false, seed: 104), 95);
      expect(
        CallGate.status(s, callLevels: [101], beep: false, seed: 104),
        'Call gate: 95 dB (from your last round, until 3 targets are timed).',
      );
      expect(CallGate.resolved(s, callLevels: [], beep: false, seed: 104).gateDb, 95);
    });

    test('the round takes over after three timed targets', () {
      final s = TimerSettings();
      expect(CallGate.value(s, callLevels: [101, 104, 99], beep: false, seed: 120), 95); // median 101 − 6
      expect(
        CallGate.status(s, callLevels: [101, 104, 99], beep: false, seed: 120),
        'Call gate: 95 dB (athlete call 101 dB).',
      );
    });

    test('fixed, off and beep ignore the remembered level', () {
      expect(CallGate.value(TimerSettings(), callLevels: [], beep: true, seed: 104), isNull);
      expect(
        CallGate.value(TimerSettings()..gateMode = CallGateMode.off, callLevels: [], beep: false, seed: 104),
        isNull,
      );
      final fixed = TimerSettings()
        ..gateMode = CallGateMode.fixed
        ..gateDb = 90;
      expect(CallGate.value(fixed, callLevels: [], beep: false, seed: 104), 90);
    });
  });

  group('shot gate', () {
    test('on by default with a 10 dB margin, and kept in the saved settings', () {
      final s = TimerSettings();
      expect(s.shotGate, isTrue);
      expect(s.shotGateMargin, 10);
      final back = TimerSettings.fromJson(
        jsonDecode(
          jsonEncode(
            (TimerSettings()
                  ..shotGate = false
                  ..shotGateMargin = 14)
                .toJson(),
          ),
        ) as Map<String, Object?>,
      );
      expect(back.shotGate, isFalse);
      expect(back.shotGateMargin, 14);
      expect(TimerSettings.fromJson(const {}).shotGate, isTrue, reason: 'settings saved before the shot gate');
    });

    test('waits for three shots, then follows the median of the last ten', () {
      final s = TimerSettings();
      expect(ShotGate.value(s, shotLevels: [118, 119], beep: false), isNull);
      expect(ShotGate.status(s, shotLevels: [118, 119], beep: false), 'Shot gate starts after 3 timed targets.');
      expect(ShotGate.value(s, shotLevels: [118, 119, 116], beep: false), 108); // median 118 − 10
      expect(ShotGate.status(s, shotLevels: [118, 119, 116], beep: false), 'Shot gate: 108 dB.');
      final many = [90.0, 90.0, ...List.filled(10, 118.0)];
      expect(ShotGate.value(s, shotLevels: many, beep: false), 108);
    });

    test('a remembered shot level gates the first targets, 3 dB wider', () {
      expect(ShotGate.value(TimerSettings(), shotLevels: [], beep: false, seed: 118), 105); // 118 − 10 − 3
    });

    test('off with the switch or a beep start', () {
      expect(ShotGate.value(TimerSettings()..shotGate = false, shotLevels: [118, 118, 118], beep: false), isNull);
      expect(ShotGate.value(TimerSettings(), shotLevels: [118, 118, 118], beep: true), isNull);
      expect(ShotGate.status(TimerSettings()..shotGate = false, shotLevels: [], beep: false), 'Shot gate off.');
    });

    test('rejects only a shot with a level below a gate', () {
      expect(ShotGate.rejects(100, 108), isTrue);
      expect(ShotGate.rejects(108, 108), isFalse);
      expect(ShotGate.rejects(null, 108), isFalse);
      expect(ShotGate.rejects(100, null), isFalse);
    });
  });

  group('GateMemory', () {
    test('learns a level once the round has three of it', () {
      expect(
        GateMemory.learned(before: null, mic: 'External microphone', callLevels: [101, null, 104], shotLevels: [118]),
        isNull,
      );
      final m = GateMemory.learned(
        before: null,
        mic: 'External microphone',
        callLevels: [101, 104, 99],
        shotLevels: [118, 117],
      );
      expect(m, const GateMemory(mic: 'External microphone', callDb: 101));
      final n = GateMemory.learned(
        before: m,
        mic: 'External microphone',
        callLevels: [101, 104],
        shotLevels: [118, 117, 119],
      );
      expect(
        n,
        const GateMemory(mic: 'External microphone', callDb: 101, shotDb: 118),
        reason: 'the call level is kept',
      );
    });

    test('another microphone starts again', () {
      const extMic = GateMemory(mic: 'External microphone', callDb: 101, shotDb: 118);
      expect(extMic.on('External microphone'), extMic);
      expect(extMic.on('Phone'), isNull);
      expect(GateMemory.learned(before: extMic, mic: 'Phone', callLevels: [90], shotLevels: []), extMic);
      expect(
        GateMemory.learned(before: extMic, mic: 'Phone', callLevels: [90, 91, 92], shotLevels: []),
        const GateMemory(mic: 'Phone', callDb: 91),
      );
      expect(GateMemory.learned(before: extMic, mic: '', callLevels: [90, 91, 92], shotLevels: []), extMic);
    });

    test('round trip, and nothing from a broken value', () {
      const m = GateMemory(mic: 'External microphone', callDb: 101.5, shotDb: 118);
      expect(GateMemory.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, Object?>), m);
      expect(GateMemory.fromJson(const {'mic': 'External microphone'}), isNull);
      expect(GateMemory.fromJson(const {'callDb': 101}), isNull);
      expect(GateMemory.fromJson(const {'mic': 3, 'callDb': 'x'}), isNull);
    });
  });

  group('shot level report', () {
    test('the detector gives the level of the 1st shot just before the first-shot time', () {
      final d = AudioDetector()..setup(48000);
      final order = <String>[];
      double? level;
      d.onShotLevel = (db) {
        level = db;
        order.add('level');
      };
      d.onFirstShot = (_) => order.add('first');
      d.onTarget = (_, _, _) => order.add('target');
      d.arm(beep: false, once: false);
      final audio = synth([(0.600, null)]);
      d.process(audio, audio.length, 1);
      expect(order, ['level', 'first', 'target']);
      // the synthetic shot is uniform noise at 0.9 of full scale: RMS 0.9 / √3, which is 114.3 dB at offset 120
      expect(level, closeTo(114.3, 1));
    });

    test('the session passes it on with the first shot', () async {
      final det = FakeDetector();
      final session = TimerSession(detector: det, recorder: FakeRecorder(), platform: FakePlatform());
      final events = <TimerEvent>[];
      session.onEvent = events.add;
      det.onShotLevel?.call(117.5);
      det.onFirstShot?.call(612.5);
      det.onFirstShot?.call(590); // no level reported for this one
      expect(events.whereType<TimerFirstShot>().toList(), const [
        TimerFirstShot(612.5, shotDb: 117.5),
        TimerFirstShot(590),
      ]);
    });
  });
}
