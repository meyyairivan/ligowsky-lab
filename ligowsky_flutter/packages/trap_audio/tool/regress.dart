// The detector regression runner (phase A4, build item 7; gate rows 1 and 2).
//
//   cd ligowsky_flutter/packages/trap_audio
//   dart run tool/regress.dart                      every fixture of Tools/detector-fixtures
//   dart run tool/regress.dart --require-swift      the same, and missing Swift times fail the run
//   dart run tool/regress.dart --swift <log> --within 1 --fixtures <folder> --wav <folder>
//
// Each fixture is timed by the Dart detector and compared with its expected times (7 ms unless the fixture says
// otherwise) and, when `Tools/detector-fixtures/swift-times.txt` is there, with the Swift detector's times for
// the same samples (1 ms) and its counts of targets and rejects. Audio that is not WAV is decoded once with ffmpeg
// into `ligowsky_flutter/build/wav/`; the Swift test `testPrintTimesForAndroidComparison` reads those same files
// and prints the lines that go into swift-times.txt (docs/android/mac-notes.md, item 1).
//
// Exit code 0: everything compared agrees. 1: a difference. 2: no fixtures, nothing was checked.
import 'dart:io';

import 'package:trap_audio/src/detector_fixture.dart';
import 'package:trap_audio/src/regression.dart';

void main(List<String> argv) {
  final args = List<String>.of(argv);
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

  final requireSwift = args.remove('--require-swift');
  final swift = option('--swift');
  final within = double.parse(option('--within') ?? '1');
  final folder = option('--fixtures') ?? DetectorFixture.repositoryFolder();
  final wavOption = option('--wav');
  if (args.isNotEmpty || folder == null) {
    stderr.writeln(
      folder == null
          ? 'Tools/detector-fixtures not found from ${Directory.current.path}; pass --fixtures <folder>'
          : 'usage: dart run tool/regress.dart [--require-swift] [--swift <log>] [--within <ms>] '
                '[--fixtures <folder>] [--wav <folder>]',
    );
    exit(64);
  }
  final sep = Platform.pathSeparator;
  // <repo>/Tools/detector-fixtures → <repo>/ligowsky_flutter/build/wav
  final wav = wavOption ?? '${Directory(folder).absolute.parent.parent.path}${sep}ligowsky_flutter${sep}build${sep}wav';
  final report = Regression.run(
    folder: folder,
    wavFolder: wav,
    swiftTimes: swift,
    within: within,
    requireSwift: requireSwift,
  );
  report.lines.forEach(stdout.writeln);
  exit(report.exitCode);
}
