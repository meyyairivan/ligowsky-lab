// The detector regression run (phase A4, build item 7, gate rows 1 and 2): every fixture of
// `Tools/detector-fixtures/` through the Dart detector, each time compared with the expected time (7 ms) and with
// the Swift detector's time for the same samples (1 ms), and the counts of targets and rejects with Swift's.
// Pure Dart; `tool/regress.dart` is its command line.
import 'dart:io';

import 'detector_fixture.dart';
import 'file_analyzer.dart';
import 'wav.dart';

/// What a run found.
class RegressionReport {
  /// Creates the report.
  const RegressionReport({
    required this.lines,
    required this.fixtures,
    required this.expectedOk,
    required this.swiftOk,
    required this.swiftRequired,
  });

  /// The table, line by line.
  final List<String> lines;

  /// Fixtures that were run.
  final int fixtures;

  /// Every time within the fixture's tolerance of the expected time, every target found, none extra.
  final bool expectedOk;

  /// Every time within the limit of Swift's and the same counts; null when there were no Swift times to compare.
  final bool? swiftOk;

  /// Whether missing Swift times fail the run.
  final bool swiftRequired;

  /// 0: everything that was compared agrees. 1: a difference, or Swift times required and missing.
  /// 2: no fixture, nothing was checked.
  int get exitCode {
    if (fixtures == 0) return 2;
    if (!expectedOk || swiftOk == false) return 1;
    if (swiftOk == null && swiftRequired) return 1;
    return 0;
  }
}

/// The Swift detector's answer for one WAV file.
class SwiftTimes {
  /// (first, second) per target, in order.
  final List<(double, double?)> targets = [];

  /// Target count Swift printed, when it printed one.
  int? targetCount;

  /// Reject count Swift printed, when it printed one.
  int? rejectCount;
}

/// The regression run.
abstract final class Regression {
  static String _f3(double? v) => v == null ? 'none' : v.toStringAsFixed(3);
  static String _base(String path) => path.split(RegExp(r'[\\/]')).last;

  /// Name of the file of Swift times beside the fixtures.
  static const swiftTimesName = 'swift-times.txt';

  /// Reads the lines the Swift test `testPrintTimesForAndroidComparison` prints (its whole log is fine):
  /// `A0 <wav> <target> <first ms> <second ms or none>` and `A4 <wav> targets <n> rejects <n>`.
  static Map<String, SwiftTimes> parseSwift(Iterable<String> log) {
    final out = <String, SwiftTimes>{};
    final time = RegExp(r'A0 (\S+) (\d+) ([\d.]+) ([\d.]+|none)\s*$');
    final count = RegExp(r'A4 (\S+) targets (\d+) rejects (\d+)\s*$');
    for (final l in log) {
      final t = time.firstMatch(l);
      if (t != null) {
        out.putIfAbsent(t[1]!, SwiftTimes.new).targets.add((
          double.parse(t[3]!),
          t[4] == 'none' ? null : double.parse(t[4]!),
        ));
        continue;
      }
      final c = count.firstMatch(l);
      if (c != null) {
        out.putIfAbsent(c[1]!, SwiftTimes.new)
          ..targetCount = int.parse(c[2]!)
          ..rejectCount = int.parse(c[3]!);
      }
    }
    return out;
  }

  /// The WAV both detectors read. Audio that is not WAV is decoded once with ffmpeg into [wavFolder] (float,
  /// rate and channels untouched); delete the file there to decode again. Two AAC decoders need not give the same
  /// samples, so the Swift side reads these files too, never the `.m4a`.
  static String toWav(String audioPath, String wavFolder) {
    if (audioPath.toLowerCase().endsWith('.wav')) return audioPath;
    final base = _base(audioPath);
    final dot = base.lastIndexOf('.');
    final out = '$wavFolder${Platform.pathSeparator}${dot <= 0 ? base : base.substring(0, dot)}.wav';
    if (File(out).existsSync()) return out;
    Directory(wavFolder).createSync(recursive: true);
    final ProcessResult r;
    try {
      r = Process.runSync('ffmpeg', ['-v', 'error', '-y', '-i', audioPath, '-c:a', 'pcm_f32le', out]);
    } on ProcessException {
      throw WavFormatException('unreadable: ffmpeg is not installed, and $base is not WAV');
    }
    if (r.exitCode != 0) throw WavFormatException('unreadable: ffmpeg could not decode $audioPath: ${r.stderr}');
    return out;
  }

  /// Runs every fixture of [folder].
  ///
  /// [swiftTimes] is the file of Swift lines; by default `swift-times.txt` in [folder], when it is there.
  /// [within] is the Dart-to-Swift limit in ms. With [requireSwift], a fixture without Swift times fails the run.
  static RegressionReport run({
    required String folder,
    required String wavFolder,
    String? swiftTimes,
    double within = 1.0,
    bool requireSwift = false,
  }) {
    final lines = <String>[];
    final fixtures = DetectorFixture.all(folder);
    if (fixtures.isEmpty) {
      lines.add('OPEN  no fixtures in $folder: nothing was checked (gate A4 rows 1 and 2 stay open)');
      return RegressionReport(lines: lines, fixtures: 0, expectedOk: false, swiftOk: null, swiftRequired: requireSwift);
    }
    final swiftFile = swiftTimes ?? '$folder${Platform.pathSeparator}$swiftTimesName';
    final swift = File(swiftFile).existsSync() ? parseSwift(File(swiftFile).readAsLinesSync()) : null;
    lines.add(
      swift == null
          ? 'Swift times: none ($swiftFile is not there); only the expected times are checked'
          : 'Swift times: $swiftFile, ${swift.length} recordings; limit ${within.toStringAsFixed(3)} ms',
    );

    var expectedOk = true;
    var swiftOk = true;
    var swiftSeen = 0;
    var worstExpected = 0.0, worstSwift = 0.0;
    for (final (:fixture, :audio) in fixtures) {
      final tolerance = fixture.toleranceMs ?? DetectorFixture.defaultToleranceMs;
      final AnalysisResult r;
      final String wav;
      try {
        wav = toWav(audio, wavFolder);
        r = FileAnalyzer.timeWavSync(wav, settings: fixture.timerSettings);
      } on WavFormatException catch (e) {
        lines.add('FAIL  ${fixture.name}: $e');
        expectedOk = false;
        continue;
      }
      final s = swift?[_base(wav)];
      lines
        ..add('file  ${_base(wav)}  (${fixture.name})')
        ..add(
          '      ${r.sampleRate.toInt()} Hz, ${r.channels} ch, ${r.seconds.toStringAsFixed(3)} s; '
          'Dart: ${r.targets.length} targets, ${r.rejects.length} rejects ${[for (final x in r.rejects) x.wire]}; '
          'expected: ${fixture.targets.length} targets; '
          'Swift: ${s == null ? 'no times' : '${s.targetCount ?? s.targets.length} targets, ${s.rejectCount ?? '?'} rejects'}',
        );
      final n = [r.targets.length, fixture.targets.length, s?.targets.length ?? 0].reduce((a, b) => a > b ? a : b);
      var fixtureSwiftOk = true;
      for (var i = 0; i < n; i++) {
        final d = i < r.targets.length ? r.targets[i] : null;
        final e = i < fixture.targets.length ? fixture.targets[i] : null;
        final w = s != null && i < s.targets.length ? s.targets[i] : null;
        final row = StringBuffer(
          '      target ${i + 1}: Dart ${_f3(d?.firstMs)} / ${_f3(d?.secondMs)}'
          '   expected ${_f3(e?.firstMs)} / ${_f3(e?.secondMs)}',
        );
        if (d != null && e != null) {
          final d1 = (d.firstMs - e.firstMs).abs();
          if (d1 > worstExpected) worstExpected = d1;
          row.write('   diff ${_f3(d1)}');
          if (d.secondMs != null && e.secondMs != null) {
            final d2 = (d.secondMs! - e.secondMs!).abs();
            if (d2 > worstExpected) worstExpected = d2;
            row.write(' / ${_f3(d2)}');
          }
        }
        if (s != null) {
          row.write('   Swift ${_f3(w?.$1)} / ${_f3(w?.$2)}');
          if (d == null || w == null) {
            fixtureSwiftOk = false;
            row.write('   ${d == null ? 'SWIFT ONLY' : 'DART ONLY'}');
          } else {
            final d1 = (d.firstMs - w.$1).abs();
            final d2 = d.secondMs != null && w.$2 != null ? (d.secondMs! - w.$2!).abs() : 0.0;
            if (d1 > worstSwift) worstSwift = d1;
            if (d2 > worstSwift) worstSwift = d2;
            final same = (d.secondMs == null) == (w.$2 == null);
            row.write('   diff ${_f3(d1)}${d.secondMs != null && w.$2 != null ? ' / ${_f3(d2)}' : ''}');
            if (d1 > within || d2 > within || !same) {
              fixtureSwiftOk = false;
              row.write('   OVER ${within.toStringAsFixed(3)} ms');
            }
          }
        }
        lines.add(row.toString());
      }
      final mismatches = fixture.mismatches(r.targets);
      for (final m in mismatches) {
        lines.add('      MISMATCH (tolerance $tolerance ms) ${fixture.name}: $m');
      }
      if (mismatches.isNotEmpty) expectedOk = false;
      var thisSwiftOk = true;
      if (swift != null && s == null) {
        lines.add('      NO SWIFT TIMES for ${_base(wav)}');
        thisSwiftOk = false;
      } else if (s != null) {
        swiftSeen += 1;
        final countsOk =
            (s.targetCount ?? s.targets.length) == r.targets.length &&
            (s.rejectCount == null || s.rejectCount == r.rejects.length);
        if (!countsOk) {
          lines.add(
            '      COUNTS DIFFER: Dart ${r.targets.length} targets, ${r.rejects.length} rejects; '
            'Swift ${s.targetCount ?? s.targets.length} targets, ${s.rejectCount ?? '?'} rejects',
          );
        }
        if (s.rejectCount == null) {
          lines.add('      Swift printed no reject count for ${_base(wav)} (no "A4 … rejects" line): not compared');
        }
        thisSwiftOk = fixtureSwiftOk && countsOk && s.rejectCount != null;
      }
      if (!thisSwiftOk) swiftOk = false;
      lines.add('${mismatches.isEmpty && thisSwiftOk ? 'PASS' : 'FAIL'}  ${fixture.name}');
    }
    final swiftResult = swift == null ? null : swiftOk;
    lines.add(
      '${expectedOk ? 'PASS' : 'FAIL'}  expected times: ${fixtures.length} fixtures, '
      'largest difference ${_f3(worstExpected)} ms',
    );
    lines.add(switch (swiftResult) {
      null =>
        '${requireSwift ? 'FAIL' : 'OPEN'}  Swift comparison not run: no Swift times '
            '(docs/android/mac-notes.md, item 1)',
      true => 'PASS  Dart beside Swift: $swiftSeen recordings, largest difference ${_f3(worstSwift)} ms',
      false => 'FAIL  Dart beside Swift: largest difference ${_f3(worstSwift)} ms',
    });
    return RegressionReport(
      lines: lines,
      fixtures: fixtures.length,
      expectedOk: expectedOk,
      swiftOk: swiftResult,
      swiftRequired: requireSwift,
    );
  }
}
