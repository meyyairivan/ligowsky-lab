// Command-line runner: feeds recordings through the Dart detector and prints the times.
//
//   dart run bin/time_wav.dart recording.wav [more.wav ...]
//   dart run bin/time_wav.dart ../../Tools/detector-fixtures/2026-10-18-ext-mic-s3.json
//   dart run bin/time_wav.dart ../../Tools/detector-fixtures          (every *.json in the folder)
//   dart run bin/time_wav.dart --compare swift-times.txt ../../Tools/detector-fixtures
//
// A fixture JSON is compared with its expected times (tolerance from the file, 7 ms by default).
//
// Same samples for both detectors: fixture audio that is not WAV is decoded once with ffmpeg to
// `build/wav/<audio name>.wav` (float, untouched rate and channels). The Swift test
// `DetectorRegressionTests.testPrintTimesForAndroidComparison` reads those same WAV files, because two AAC
// decoders need not produce the same samples. Both sides print one line per target:
//   A0 <wav name> <target> <first ms, 3 decimals> <second ms or none>
// `--compare <file>` takes the Swift lines (the whole test log is fine) and fails when a time differs by more
// than 1 ms (`--within <ms>` changes that), or a target is missing on either side.
// Exit code 1 when a file cannot be read, a fixture does not match, or the comparison fails.
import 'dart:io';

import 'package:ligowsky_spike/detector/file_analyzer.dart';
import 'package:ligowsky_spike/detector/timer_types.dart';
import 'package:ligowsky_spike/detector/wav.dart';

String f3(double? v) => v == null ? 'none' : v.toStringAsFixed(3);
final sep = Platform.pathSeparator;
String baseName(String path) => path.split(RegExp(r'[\\/]')).last;
String stem(String path) {
  final b = baseName(path);
  final dot = b.lastIndexOf('.');
  return dot <= 0 ? b : b.substring(0, dot);
}

/// The WAV both detectors read. Decoded once; delete build/wav to decode again.
String toWav(String audioPath) {
  if (audioPath.toLowerCase().endsWith('.wav')) return audioPath;
  final dir = Directory('build${sep}wav')..createSync(recursive: true);
  final out = '${dir.path}$sep${stem(audioPath)}.wav';
  if (File(out).existsSync()) return out;
  final r = Process.runSync('ffmpeg', ['-v', 'error', '-y', '-i', audioPath, '-c:a', 'pcm_f32le', out]);
  if (r.exitCode != 0) throw WavFormatException('unreadable: ffmpeg could not decode $audioPath: ${r.stderr}');
  return out;
}

/// "A0 name target first second" lines, keyed by "name target".
final dartTimes = <String, (double, double?)>{};

bool run(String path) {
  DetectorFixture? fixture;
  var audio = path;
  if (path.toLowerCase().endsWith('.json')) {
    fixture = DetectorFixture.load(path);
    audio = '${File(path).parent.path}$sep${fixture.audio}';
  }
  final AnalysisResult r;
  final String wav;
  try {
    wav = toWav(audio);
    r = FileAnalyzer.time(wav, settings: fixture?.timerSettings ?? TimerSettings());
  } on WavFormatException catch (e) {
    stdout.writeln('FAIL  $path: $e');
    return false;
  }
  stdout.writeln('file  $wav');
  stdout.writeln('      ${r.sampleRate.toInt()} Hz, ${r.channels} ch, ${r.seconds.toStringAsFixed(3)} s, '
      '${r.targets.length} targets, ${r.rejects.length} rejects ${r.rejects.map((e) => e.wire).toList()}');
  for (var i = 0; i < r.targets.length; i++) {
    final t = r.targets[i];
    final e = fixture != null && i < fixture.targets.length ? fixture.targets[i] : null;
    final expected = e == null ? '' : '   expected ${f3(e.firstMs)} / ${f3(e.secondMs)}   '
        'diff ${f3(t.firstMs - e.firstMs)}${t.secondMs != null && e.secondMs != null ? ' / ${f3(t.secondMs! - e.secondMs!)}' : ''}';
    stdout.writeln('      target ${i + 1}: first ${f3(t.firstMs)} ms  second ${f3(t.secondMs)} ms  call ${f3(t.callDb)} dB$expected');
  }
  for (var i = 0; i < r.targets.length; i++) {
    final t = r.targets[i];
    stdout.writeln('A0 ${baseName(wav)} ${i + 1} ${f3(t.firstMs)} ${f3(t.secondMs)}');
    dartTimes['${baseName(wav)} ${i + 1}'] = (t.firstMs, t.secondMs);
  }
  if (fixture == null) return true;
  final m = fixture.mismatches(r.targets);
  for (final line in m) {
    stdout.writeln('      MISMATCH ${fixture.name}: $line');
  }
  stdout.writeln(m.isEmpty ? 'PASS  ${fixture.name}' : 'FAIL  ${fixture.name}');
  return m.isEmpty;
}

/// Reads the Swift "A0 ..." lines and compares them with this run's. True when every time is within `within` ms.
bool compare(String swiftFile, double within) {
  final swift = <String, (double, double?)>{};
  final line = RegExp(r'A0 (\S+) (\d+) ([\d.]+) ([\d.]+|none)\s*$');
  for (final l in File(swiftFile).readAsLinesSync()) {
    final m = line.firstMatch(l);
    if (m == null) continue;
    swift['${m[1]} ${m[2]}'] = (double.parse(m[3]!), m[4] == 'none' ? null : double.parse(m[4]!));
  }
  stdout.writeln('--- Dart beside Swift (limit ${within.toStringAsFixed(3)} ms)');
  if (swift.isEmpty) {
    stdout.writeln('FAIL  no "A0 ..." lines in $swiftFile');
    return false;
  }
  var ok = true;
  var worst = 0.0;
  for (final key in {...dartTimes.keys, ...swift.keys}.toList()..sort()) {
    final d = dartTimes[key], s = swift[key];
    if (d == null || s == null) {
      ok = false;
      stdout.writeln('FAIL  $key: ${d == null ? 'Swift only' : 'Dart only'}');
      continue;
    }
    final d1 = (d.$1 - s.$1).abs();
    final secondsAgree = (d.$2 == null) == (s.$2 == null);
    final d2 = d.$2 != null && s.$2 != null ? (d.$2! - s.$2!).abs() : 0.0;
    final good = d1 <= within && d2 <= within && secondsAgree;
    if (d1 > worst) worst = d1;
    if (d2 > worst) worst = d2;
    ok = ok && good;
    stdout.writeln('${good ? 'ok  ' : 'FAIL'}  $key: Dart ${f3(d.$1)} / ${f3(d.$2)}   Swift ${f3(s.$1)} / ${f3(s.$2)}   '
        'diff ${f3(d1)}${d.$2 != null && s.$2 != null ? ' / ${f3(d2)}' : ''}');
  }
  stdout.writeln('${ok ? 'PASS' : 'FAIL'}  ${dartTimes.length} Dart targets, ${swift.length} Swift targets, largest difference ${f3(worst)} ms');
  return ok;
}

void main(List<String> argv) {
  final args = List<String>.of(argv);
  String? swiftFile;
  var within = 1.0;
  String? option(String name) {
    final i = args.indexOf(name);
    if (i < 0) return null;
    if (i + 1 >= args.length) {
      stderr.writeln('$name needs a value');
      exit(64);
    }
    final v = args[i + 1];
    args.removeRange(i, i + 2);
    return v;
  }

  swiftFile = option('--compare');
  final w = option('--within');
  if (w != null) within = double.parse(w);
  if (args.isEmpty) {
    stderr.writeln('usage: dart run bin/time_wav.dart [--compare swift-times.txt] [--within 1] <file.wav | fixture.json | folder> ...');
    exit(64);
  }
  var ok = true;
  for (final a in args) {
    if (FileSystemEntity.isDirectorySync(a)) {
      final files = Directory(a).listSync().whereType<File>().map((f) => f.path).where((p) => p.endsWith('.json')).toList()..sort();
      if (files.isEmpty) stdout.writeln('no fixtures in $a');
      for (final f in files) {
        ok = run(f) && ok;
      }
    } else {
      ok = run(a) && ok;
    }
  }
  if (swiftFile != null) ok = compare(swiftFile, within) && ok;
  exit(ok ? 0 : 1);
}
