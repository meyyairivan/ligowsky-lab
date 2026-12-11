// Ports of Packages/ShotTimer/Tests/ShotTimerTests/DetectorRegressionTests.swift and CallGateTests.swift.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ligowsky_spike/detector/audio_detector.dart';
import 'package:ligowsky_spike/detector/file_analyzer.dart';
import 'package:ligowsky_spike/detector/synth.dart';
import 'package:ligowsky_spike/detector/timer_types.dart';
import 'package:ligowsky_spike/detector/wav.dart';
import 'package:flutter_test/flutter_test.dart';

void expectTwoTargets(AnalysisResult result) {
  expect(result.targets.length, 2, reason: 'two targets in the file; got ${result.firstMs}');
  expect(result.targets[0].firstMs, closeTo(600, 25), reason: '1st target call to 1st shot');
  expect(result.targets[0].secondMs, isNotNull, reason: '1st target has a 2nd shot');
  expect(result.targets[0].secondMs, closeTo(1000, 25), reason: '1st target call to 2nd shot');
  expect(result.targets[1].firstMs, closeTo(750, 25), reason: '2nd target call to 1st shot');
  expect(result.targets[1].secondMs, isNull, reason: '2nd target has one shot');
}

void main() {
  group('DetectorRegressionTests', () {
    test('every fixture matches within tolerance', () {
      final folder = Directory('../../Tools/detector-fixtures');
      final files = folder.existsSync()
          ? (folder.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()..sort((a, b) => a.path.compareTo(b.path)))
          : <File>[];
      if (files.isEmpty) {
        markTestSkipped('no fixtures in Tools/detector-fixtures yet (Tools/detector-fixtures/README.md)');
        return;
      }
      final failures = <String>[];
      for (final f in files) {
        final fixture = DetectorFixture.load(f.path);
        final audio = '${f.parent.path}/${fixture.audio}';
        if (!audio.toLowerCase().endsWith('.wav')) {
          failures.add('${fixture.name}: ${fixture.audio} is not WAV; run bin/time_wav.dart, which decodes with ffmpeg');
          continue;
        }
        final result = FileAnalyzer.time(audio, settings: fixture.timerSettings);
        failures.addAll(fixture.mismatches(result.targets).map((m) => '${fixture.name}: $m'));
      }
      expect(failures, isEmpty);
    });

    test('synthetic call and shots are timed (through a 16-bit WAV file)', () {
      final path = '${Directory.systemTemp.createTempSync('ligowsky-synth').path}/synthetic.wav';
      writeWav16(path, 48000, 1, synth([(0.600, 0.400), (0.750, null)]));
      final result = FileAnalyzer.time(path);
      File(path).deleteSync();
      expectTwoTargets(result);
      expect(result.sampleRate, 48000);
    });

    test('synthetic times land within 7 ms of where the signal was built', () {
      final result = FileAnalyzer.timeSamples(synth([(0.600, 0.400), (0.750, null)]), 48000, 1);
      expect(result.targets.length, 2);
      expect(result.targets[0].firstMs, closeTo(600, 7));
      expect(result.targets[0].secondMs, closeTo(1000, 7));
      expect(result.targets[1].firstMs, closeTo(750, 7));
    });

    test('buffer size does not change the times (sample-counted)', () {
      final samples = synth([(0.600, 0.400), (0.750, null)]);
      final whole = FileAnalyzer.timeSamples(samples, 48000, 1);
      final d = AudioDetector()..setup(48000);
      final got = <double>[];
      d.onTarget = (t1, t2, _) => got.addAll([t1, t2 ?? -1]);
      d.arm(beep: false, once: false);
      final rng = math.Random(1);
      var p = 0;
      while (p < samples.length) {
        final n = math.min(samples.length - p, 1 + rng.nextInt(700)); // odd sizes, as a capture callback gives
        d.process(Float32List.sublistView(samples, p, p + n), n, 1);
        p += n;
      }
      d.process(Float32List(60000), 60000, 1);
      expect(got, [whole.targets[0].firstMs, whole.targets[0].secondMs, whole.targets[1].firstMs, -1]);
    });

    test('two channels with the transmitter on the second: the live channel is followed', () {
      final stereo = synth([(0.600, 0.400), (0.750, null)], channels: 2, liveChannel: 1);
      final mono = FileAnalyzer.timeSamples(synth([(0.600, 0.400), (0.750, null)]), 48000, 1);
      final result = FileAnalyzer.timeSamples(stereo, 48000, 2);
      expect(result.firstMs, mono.firstMs);
    });

    test('tap mode disarms after one target', () {
      final d = AudioDetector()..setup(48000);
      final rejects = <Reject>[];
      var targets = 0;
      d.onReject = rejects.add;
      d.onTarget = (_, _, _) => targets++;
      d.arm(beep: false, once: true);
      final s = synth([(0.600, null), (0.750, null)]);
      d.process(s, s.length, 1);
      d.process(Float32List(60000), 60000, 1);
      expect(targets, 1, reason: 'once: the second target arrives disarmed');
      expect(d.isArmed, isFalse);
    });

    test('fixture comparison', () {
      final fixture = DetectorFixture(name: 't', audio: 't.m4a', targets: const [FixtureTarget(600, 1000), FixtureTarget(750)]);
      final got = [
        const TimedTarget(firstMs: 604, secondMs: 1003, callDb: 90),
        const TimedTarget(firstMs: 761, callDb: 88),
      ];
      final m = fixture.mismatches(got);
      expect(m, ['target 2: 1st shot expected 750.0 ms, got 761.0 ms']);
      got.removeLast();
      expect(fixture.mismatches(got), ['target 2: expected but not detected']);
    });

    test('fixture decodes with defaults', () {
      final f = DetectorFixture.fromJson(jsonDecode(
              '{"name":"n","audio":"a.m4a","targets":[{"firstMs":612,"secondMs":1034},{"firstMs":587,"secondMs":null}],"settings":{"shotDb":110}}')
          as Map<String, dynamic>);
      expect(f.targets.length, 2);
      expect(f.toleranceMs, isNull);
      expect(f.timerSettings.shotDb, 110);
      expect(f.timerSettings.callDb, 85, reason: 'fields left out keep the app\'s defaults');
    });

    test('unreadable file throws', () {
      final path = '${Directory.systemTemp.createTempSync('ligowsky-bad').path}/not-audio.wav';
      File(path).writeAsStringSync('hello');
      expect(() => FileAnalyzer.time(path), throwsA(isA<WavFormatException>()));
    });
  });

  group('CallGateTests', () {
    test('auto is the default with a six dB margin', () {
      final s = TimerSettings();
      expect(s.gateMode, CallGateMode.auto);
      expect(s.gateMargin, 6);
      expect(s.detectorConfig.gateDb, isNull, reason: 'no gate until the round has call levels');
    });

    test('auto waits for three timed targets', () {
      final s = TimerSettings();
      expect(CallGate.value(s, callLevels: [null, 101, null, 104], beep: false), isNull);
      expect(CallGate.status(s, callLevels: [101, 104], beep: false), 'Call gate starts after 3 timed targets.');
      expect(CallGate.value(s, callLevels: [101, null, 104, 99], beep: false), 95); // median 101 − 6
      expect(CallGate.status(s, callLevels: [101, null, 104, 99], beep: false), 'Call gate: 95 dB (athlete call 101 dB).');
    });

    test('auto uses the median of the last ten in target order', () {
      final s = TimerSettings()..gateMargin = 8;
      final levels = <double?>[60, 60, 100, 102, 104, 106, 108, 110, 112, 114, 116, 118, ...List<double?>.filled(13, null)];
      expect(CallGate.value(s, callLevels: levels, beep: false), 109 - 8); // (108 + 110) / 2
      expect(CallGate.median([3, 1, 2]), 2);
      expect(CallGate.median([4, 1, 3, 2]), 2.5);
    });

    test('fixed, off and beep', () {
      final s = TimerSettings()
        ..gateMode = CallGateMode.fixed
        ..gateDb = 97;
      final levels = <double?>[104, 105, 106];
      expect(CallGate.value(s, callLevels: [], beep: false), 97);
      expect(CallGate.status(s, callLevels: [], beep: false), 'Call gate: 97 dB (fixed).');
      expect(CallGate.value(s, callLevels: levels, beep: true), isNull, reason: 'Beep start: the beep is the start, no gate');
      s.gateMode = CallGateMode.off;
      expect(CallGate.value(s, callLevels: levels, beep: false), isNull);
      expect(CallGate.status(s, callLevels: levels, beep: false), 'Call gate off.');
    });

    test('resolved settings carry the gate to the detector', () {
      final r = TimerSettings().resolved(callLevels: [100, 102, 104], beep: false);
      expect(r.gateDb, 96);
      expect(r.detectorConfig.gateDb, 96);
    });

    test('old saved settings load', () {
      final none = TimerSettings.fromJson(
          jsonDecode('{"callDb":84,"shotDb":112,"echoMs":120,"offset":120,"minCallMs":80,"secondWinMs":1000}') as Map<String, dynamic>);
      expect(none.callDb, 84);
      expect(none.gateMode, CallGateMode.auto);
      final fixed = TimerSettings.fromJson(jsonDecode('{"callDb":85,"gateDb":95}') as Map<String, dynamic>);
      expect(fixed.gateMode, CallGateMode.fixed);
      expect(fixed.gateDb, 95);
      final s = TimerSettings()
        ..gateMode = CallGateMode.off
        ..gateMargin = 9;
      expect(jsonEncode(TimerSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>).toJson()), jsonEncode(s.toJson()));
    });
  });
}
