// Twin of Packages/ShotTimer/Tests/ShotTimerTests/DetectorRegressionTests.swift: same tests, same names.
//
// The detector regression set: every fixture in `Tools/detector-fixtures/` is fed through `FileAnalyzer` and must
// match its expected times within tolerance. The real-recording test is tagged `fixtures`: it FAILS while the
// folder holds no fixture (gate A4 row 1 is open), and `tool/ci.sh` leaves it out, and says so, until one is there.
// The synthetic tests always run and prove the file path through the detector works.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/src/regression.dart';
import 'package:trap_audio/src/wav.dart';
import 'package:trap_audio/trap_audio.dart';

import 'support/synth.dart';

/// `<repo>/ligowsky_flutter/build/wav`, where recordings that are not WAV are decoded once.
String wavFolder(String fixtures) => '${Directory(fixtures).absolute.parent.parent.path}/ligowsky_flutter/build/wav'
    .replaceAll('/', Platform.pathSeparator);

void main() {
  group('DetectorRegressionTests', () {
    // MARK: Real recordings

    test('testEveryFixtureMatchesWithinTolerance', tags: 'fixtures', () async {
      final folder = DetectorFixture.repositoryFolder();
      expect(folder, isNotNull, reason: 'not in a checkout; Tools/detector-fixtures not found');
      final fixtures = DetectorFixture.all(folder!);
      expect(
        fixtures,
        isNotEmpty,
        reason:
            'Gate A4 row 1 is OPEN: there is no fixture in $folder. Record them with /detector-fixtures '
            '(Tools/detector-fixtures/README.md).',
      );
      final failures = <String>[];
      for (final (:fixture, :audio) in fixtures) {
        if (!File(audio).existsSync()) {
          failures.add('${fixture.name}: audio ${fixture.audio} missing');
          continue;
        }
        final result = await FileAnalyzer.time(
          audio,
          settings: fixture.timerSettings,
          decoder: (path) async => Regression.toWav(path, wavFolder(folder)),
        );
        for (final m in fixture.mismatches(result.targets)) {
          failures.add('${fixture.name}: $m');
        }
        // ignore: avoid_print
        print(
          'fixture ${fixture.name}: ${result.targets.length} targets, ${result.rejects.length} rejects, '
          'first shots ${[for (final t in result.firstMs) t.toInt()]}',
        );
      }
      expect(failures, isEmpty, reason: 'detector regression:\n${failures.join('\n')}');
    });

    // MARK: Android gate A0 row 4 and gate A4 row 1

    /// The Swift test prints its times for the comparison and asserts nothing. Its Dart side is the regression
    /// runner, which prints the same lines' content as a table and does the comparing; here: that the runner
    /// reads exactly what the Swift test prints.
    test('testPrintTimesForAndroidComparison', () {
      final swift = Regression.parseSwift([
        "Test Case '-[ShotTimerTests.DetectorRegressionTests testPrintTimesForAndroidComparison]' started.",
        'A0 2026-10-18-ext-mic-s3.wav 1 612.479 1034.021',
        'A0 2026-10-18-ext-mic-s3.wav 2 587.500 none',
        'A4 2026-10-18-ext-mic-s3.wav targets 2 rejects 3',
        'A0-missing other.wav: run the Dart runner on the fixtures first, it writes the WAV',
      ]);
      expect(swift.keys, ['2026-10-18-ext-mic-s3.wav']);
      final s = swift['2026-10-18-ext-mic-s3.wav']!;
      expect(s.targets, [(612.479, 1034.021), (587.5, null)]);
      expect(s.targetCount, 2);
      expect(s.rejectCount, 3);
    });

    // MARK: Synthetic recordings (always run)

    /// A call (voice-band tone, 200 ms) followed by a shot (loud broadband burst) 600 ms later, then a 2nd shot
    /// 400 ms after the 1st, twice. The detector must report two targets near 600 / 1000 ms.
    test('testSyntheticCallAndShotsAreTimed', () async {
      final dir = Directory.systemTemp.createTempSync('ligowsky-synth');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/synthetic.wav';
      writeWav16(path, 48000, 1, synth([(0.600, 0.400), (0.750, null)]));
      final result = await FileAnalyzer.time(path);
      expect(result.targets.length, 2, reason: 'two targets in the file; got ${result.firstMs}');
      expect(result.targets[0].firstMs, closeTo(600, 25), reason: '1st target call to 1st shot');
      expect(result.targets[0].secondMs, isNotNull, reason: '1st target has a 2nd shot');
      expect(result.targets[0].secondMs, closeTo(1000, 25), reason: '1st target call to 2nd shot');
      expect(result.targets[1].firstMs, closeTo(750, 25), reason: '2nd target call to 1st shot');
      expect(result.targets[1].secondMs, isNull, reason: '2nd target has one shot');
      expect(result.sampleRate, 48000);
    });

    test('testFixtureComparison', () {
      const fixture = DetectorFixture(
        name: 't',
        audio: 't.m4a',
        targets: [FixtureTarget(600, 1000), FixtureTarget(750)],
      );
      final got = [
        const TimedTarget(firstMs: 604, secondMs: 1003, callDb: 90),
        const TimedTarget(firstMs: 761, callDb: 88),
      ];
      final m = fixture.mismatches(got);
      expect(m.length, 1);
      expect(m.first.target, 2);
      expect(m.first.kind, FixtureMismatchKind.first, reason: 'expected a 1st shot mismatch');
      expect(m.first.expected, 750);
      expect(m.first.got, 761);
      got.removeLast();
      expect([for (final x in fixture.mismatches(got)) x.description], ['target 2: expected but not detected']);
    });

    test('testFixtureDecodesWithDefaults', () {
      const json =
          '{"name":"n","audio":"a.m4a","targets":[{"firstMs":612,"secondMs":1034},{"firstMs":587,"secondMs":null}],'
          '"settings":{"shotDb":110}}';
      final f = DetectorFixture.fromJson(jsonDecode(json) as Map<String, Object?>);
      expect(f.targets.length, 2);
      expect(f.toleranceMs, isNull);
      expect(f.settings?.timerSettings.shotDb, 110);
      expect(f.settings?.timerSettings.callDb, 85, reason: "fields left out keep the app's defaults");
    });

    test('testUnreadableFileThrows', () async {
      final dir = Directory.systemTemp.createTempSync('ligowsky-bad');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/not-audio.m4a';
      File(path).writeAsStringSync('hello');
      // without a decoder, and with one that cannot read it (ffmpeg, or the phone's)
      for (final decoder in <AudioDecoder?>[null, (p) async => throw const FormatException('not audio')]) {
        await expectLater(
          FileAnalyzer.time(path, decoder: decoder),
          throwsA(const FileAnalyzerFailure(FileAnalyzerFailureKind.unreadable, 'not-audio.m4a')),
        );
      }
      // and a file named .wav that is not one
      final wav = '${dir.path}/not-audio.wav';
      File(wav).writeAsStringSync('hello');
      await expectLater(
        FileAnalyzer.time(wav),
        throwsA(const FileAnalyzerFailure(FileAnalyzerFailureKind.unreadable, 'not-audio.wav')),
      );
    });
  });
}
