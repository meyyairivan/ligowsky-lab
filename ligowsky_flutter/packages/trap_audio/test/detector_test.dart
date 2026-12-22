// Dart-only tests of the detector and the files round it: what the A0 spike tested beyond the Swift tests, the
// recorder's names, the device rule, and the regression runner.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/src/audio_detector.dart';
import 'package:trap_audio/src/regression.dart';
import 'package:trap_audio/src/wav.dart';
import 'package:trap_audio/trap_audio.dart';

import 'support/fakes.dart';
import 'support/synth.dart';

void main() {
  group('detector', () {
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

    test('two channels with the transmitter on the second: the live channel is followed, and tapped', () {
      final stereo = synth([(0.600, 0.400), (0.750, null)], channels: 2, liveChannel: 1);
      final mono = FileAnalyzer.timeSamples(synth([(0.600, 0.400), (0.750, null)]), 48000, 1);
      final result = FileAnalyzer.timeSamples(stereo, 48000, 2);
      expect(result.firstMs, mono.firstMs);

      final d = AudioDetector()..setup(48000);
      final used = <int>{};
      d.tap = (data, frames, channels, channel) => used.add(channel);
      d.process(stereo, stereo.length ~/ 2, 2);
      d.tap = (data, frames, channels, channel) => used.add(channel + 10);
      d.process(Float32List(2048), 1024, 2);
      expect(used, {
        1,
        11,
      }, reason: 'the tap is told which channel the detector hears: the second, from the first buffer');
    });

    test('tap mode disarms after one target', () {
      final d = AudioDetector()..setup(48000);
      var targets = 0;
      d.onTarget = (_, _, _) => targets++;
      d.arm(beep: false, once: true);
      final s = synth([(0.600, null), (0.750, null)]);
      d.process(s, s.length, 1);
      d.process(Float32List(60000), 60000, 1);
      expect(targets, 1, reason: 'once: the second target arrives disarmed');
      expect(d.isArmed, isFalse);
    });

    test('beep start: disarmed until the beep, then the earliest sound after it is the start', () {
      final d = AudioDetector()..setup(48000);
      final got = <double>[];
      d.onTarget = (t1, _, _) => got.add(t1);
      final token = d.arm(beep: true, once: false);
      expect(d.isArmed, isFalse);
      final first = synth([(0.600, null)]);
      d.process(first, first.length, 1);
      expect(got, isEmpty, reason: 'nothing is timed before the beep');
      expect(d.beepFired(token - 1), isFalse, reason: 'a stale beep does nothing');
      expect(d.beepFired(token), isTrue);
      expect(d.isArmed, isTrue);
      final second = synth([(0.750, null)]);
      d.process(second, second.length, 1);
      d.process(Float32List(60000), 60000, 1);
      expect(got.length, 1);
      expect(got.single, closeTo(750, 25));
      expect(d.isArmed, isFalse, reason: 'beep mode times one target');
    });

    test('the constants are the Swift constants', () {
      final c = DetectorConfig();
      expect(
        [c.callDb, c.shotDb, c.echoMs, c.offset, c.minCallMs, c.secondWinMs, c.minRtMs, c.maxRtMs, c.clickRatio],
        [85, 112, 120, 120, 80, 1000, 150, 2000, 0.2],
      );
      expect(c.gateDb, isNull);
      // and the numbers inside AudioDetector.swift's process(), read out of both sources
      final swift = File('../../../Packages/ShotTimer/Sources/ShotTimer/AudioDetector.swift')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), '');
      final dart = File('lib/src/audio_detector.dart').readAsStringSync().replaceAll(RegExp(r'\s+'), '');
      const both = [
        '2*0.6', // band-pass Q
        '550/', // band-pass centre
        '2*0.7071', // high-pass Q
        '0.45', // high-pass limit
        '0.005*', // shot confirmation, 5 ms
        '0.02*', // call may dip for 20 ms
        '1.5*', // longest call
        '0.6*', // echo tail
        '0.2*', // shortest split
        '14.0/20', // rise over the tail
        '0.05*', // background, fast
        '0.5*', // settle
        '0.25*', // call lock after a shot
        '*0.25', // low level
        '*0.05', // high-band share and channel smoothing
        '*0.01', // back-track floor
        '0.995', // full-scale limit
      ];
      for (final piece in both) {
        expect(swift, contains(piece), reason: 'Swift: $piece');
        expect(dart, contains(piece), reason: 'Dart: $piece');
      }
    });
  });

  group('input rule and recorder files', () {
    test('the detector opens the preferred device, else the first external, else the system default', () {
      expect(LiveDetector.resolveDeviceId('27', [phone, lark, extMic]), 27);
      expect(LiveDetector.resolveDeviceId('', [phone, lark, extMic]), 21, reason: 'the first external input');
      expect(LiveDetector.resolveDeviceId('', [phone]), 0, reason: 'the system default');
      expect(LiveDetector.resolveDeviceId('27', [phone]), 0, reason: 'a pick that is gone: back to the phone mic');
      expect(LiveDetector.resolveDeviceId('27', [phone, lark]), 21);
      expect(LiveDetector.resolveDeviceId('', <AudioInput>[]), 0);
    });

    test('recording names are the Swift names; a taken name gets a number', () {
      final now = DateTime(2026, 11, 20, 9, 5, 7);
      String path(String name, [Set<String> taken = const {}]) =>
          RecordingFiles.path(folder: '/r', name: name, now: now, exists: taken.contains);
      expect(path('20261120-0930-MT'), '/r/LIGOWSKY-LAB-20261120-0930-MT-090507.m4a');
      expect(path('Kongunadu (KRC) / 3'), '/r/LIGOWSKY-LAB-Kongunadu-KRC-3-090507.m4a');
      expect(path(''), '/r/LIGOWSKY-LAB-round-090507.m4a');
      expect(path('../../etc'), '/r/LIGOWSKY-LAB--etc-090507.m4a', reason: 'no path can be made from a name');
      expect(
        path('a', {'/r/LIGOWSKY-LAB-a-090507.m4a', '/r/LIGOWSKY-LAB-a-090507-2.m4a'}),
        '/r/LIGOWSKY-LAB-a-090507-3.m4a',
      );
      expect(RecordingFiles.jsonPath('/r/LIGOWSKY-LAB-a-090507.m4a'), '/r/LIGOWSKY-LAB-a-090507.json');
    });

    test('the settings file beside a recording', () {
      final text = RecordingFiles.metaJson(
        {
          'app': 'LIGOWSKY-LAB',
          'timer': {'callDb': 85.0, 'gateDb': null},
        },
        sampleRate: 48000,
        now: DateTime.utc(2026, 11, 20, 4, 5, 6, 789),
      );
      expect(jsonDecode(text), {
        'app': 'LIGOWSKY-LAB',
        'timer': {'callDb': 85.0, 'gateDb': null},
        'sampleRate': 48000.0,
        'started': '2026-11-20T04:05:06Z',
      });
      expect(text, contains('\n  "app"'), reason: 'pretty printed, as Swift writes it');
    });
  });

  group('gate A4 rows 1 and 2: the regression runner', () {
    late Directory dir;
    late String fixtures, wavs;

    void fixture(String name, List<(double, double?)> expected, {Map<String, Object?> extra = const {}}) {
      writeWav16('$fixtures/$name.wav', 48000, 1, synth([(0.600, 0.400), (0.750, null)]));
      File('$fixtures/$name.json').writeAsStringSync(
        jsonEncode({
          'name': name,
          'audio': '$name.wav',
          'targets': [
            for (final t in expected) {'firstMs': t.$1, 'secondMs': t.$2},
          ],
          ...extra,
        }),
      );
    }

    /// What the Dart detector gives for the synthetic recording: the stand-in for the Swift times in these tests.
    late List<(double, double?)> dartTimes;
    late int dartRejects;

    void swiftLog(String name, {double shift = 0, int rejectsOff = 0, bool counts = true, int? targets}) {
      File('$fixtures/swift-times.txt').writeAsStringSync(
        [
          for (var i = 0; i < dartTimes.length; i++)
            [
              'A0 $name.wav ${i + 1}',
              (dartTimes[i].$1 + (i == 1 ? shift : 0)).toStringAsFixed(3),
              dartTimes[i].$2?.toStringAsFixed(3) ?? 'none',
            ].join(' '),
          if (counts) 'A4 $name.wav targets ${targets ?? dartTimes.length} rejects ${dartRejects + rejectsOff}',
        ].join('\n'),
      );
    }

    RegressionReport run({bool requireSwift = false}) =>
        Regression.run(folder: fixtures, wavFolder: wavs, requireSwift: requireSwift);

    setUp(() {
      dir = Directory.systemTemp.createTempSync('ligowsky-regress');
      fixtures = '${dir.path}/fixtures';
      wavs = '${dir.path}/wav';
      Directory(fixtures).createSync();
      final r = FileAnalyzer.timeSamples(synth([(0.600, 0.400), (0.750, null)]), 48000, 1);
      dartTimes = [for (final t in r.targets) (t.firstMs, t.secondMs)];
      dartRejects = r.rejects.length;
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('no fixtures: nothing was checked, exit code 2', () {
      final r = run();
      expect(r.exitCode, 2);
      expect(r.lines.single, startsWith('OPEN  no fixtures'));
    });

    test('expected times within 7 ms pass; without Swift times that half is reported open', () {
      fixture('a', [(600, 1000), (750, null)]);
      final r = run();
      expect(r.expectedOk, isTrue);
      expect(r.swiftOk, isNull);
      expect(r.exitCode, 0);
      expect(r.lines.last, startsWith('OPEN  Swift comparison not run'));
      expect(run(requireSwift: true).exitCode, 1, reason: 'with --require-swift missing Swift times fail the run');
    });

    test('an expected time 8 ms off fails the run', () {
      fixture('a', [(600, 1000), (758, null)]);
      final r = run();
      expect(r.exitCode, 1);
      expect(r.lines.join('\n'), contains('MISMATCH (tolerance 7.0 ms) a: target 2: 1st shot expected 758.0 ms'));
    });

    test('a missing target, an extra target and a missing 2nd shot each fail the run', () {
      fixture('a', [(600, 1000), (750, null), (640, null)]);
      expect(run().lines.join('\n'), contains('target 3: expected but not detected'));
      fixture('a', [(600, 1000)]);
      expect(run().lines.join('\n'), contains('target 2: detected but not expected'));
      fixture('a', [(600, null), (750, null)]);
      final r = run();
      expect(r.lines.join('\n'), contains('target 1: 2nd shot expected none'));
      expect(r.exitCode, 1);
    });

    test('Swift times within 1 ms and the same counts pass', () {
      fixture('a', [(600, 1000), (750, null)]);
      swiftLog('a', shift: 0.9);
      final r = run(requireSwift: true);
      expect(r.swiftOk, isTrue, reason: r.lines.join('\n'));
      expect(r.exitCode, 0);
      expect(r.lines.last, startsWith('PASS  Dart beside Swift: 1 recordings, largest difference 0.9'));
    });

    test('a Swift time 1.1 ms away fails the run', () {
      fixture('a', [(600, 1000), (750, null)]);
      swiftLog('a', shift: 1.1);
      final r = run();
      expect(r.expectedOk, isTrue);
      expect(r.swiftOk, isFalse);
      expect(r.exitCode, 1);
      expect(r.lines.join('\n'), contains('OVER 1.000 ms'));
    });

    test('another count of rejects or targets than Swift fails the run', () {
      fixture('a', [(600, 1000), (750, null)]);
      swiftLog('a', rejectsOff: 2);
      expect(run().exitCode, 1);
      expect(
        run().lines.join('\n'),
        contains('COUNTS DIFFER: Dart 2 targets, $dartRejects rejects; Swift 2 targets, ${dartRejects + 2} rejects'),
      );
      swiftLog('a', targets: 3);
      expect(run().exitCode, 1);
    });

    test('Swift times without the reject count, or without this recording, fail the run', () {
      fixture('a', [(600, 1000), (750, null)]);
      swiftLog('a', counts: false);
      expect(run().swiftOk, isFalse);
      swiftLog('b');
      final r = run();
      expect(r.swiftOk, isFalse);
      expect(r.lines.join('\n'), contains('NO SWIFT TIMES for a.wav'));
    });

    test("the fixture's own settings and tolerance are used", () {
      fixture('a', [(600, 1000), (753, null)], extra: {'toleranceMs': 2});
      expect(run().exitCode, 1);
      fixture(
        'a',
        [(600, 1000), (750, null)],
        extra: {
          'settings': {'shotDb': 125},
        },
      );
      expect(run().lines.join('\n'), contains('target 1: expected but not detected'), reason: 'no shot reaches 125 dB');
    });
  });
}
