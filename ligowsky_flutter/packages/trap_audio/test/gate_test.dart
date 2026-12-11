// Phase A4, gate row 3, kept true by a test: every Swift test of ShotTimerTests has a Dart twin of the same name.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Swift test folder, relative to the package folder (where `flutter test` runs).
const swiftTests = '../../../Packages/ShotTimer/Tests/ShotTimerTests';

/// Swift test file to its Dart twin.
const twins = {
  'CallGateTests.swift': 'call_gate_test.dart',
  'DetectorRegressionTests.swift': 'detector_regression_test.dart',
  'ShotTimerTests.swift': 'shot_timer_test.dart',
};

void main() {
  test('every Swift test of ShotTimerTests has a Dart twin of the same name', () {
    final swiftFiles = [
      for (final f in Directory(swiftTests).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ]..sort();
    expect(swiftFiles, twins.keys.toList()..sort(), reason: 'a Swift test file was added or removed');
    var swiftCount = 0, dartCount = 0;
    final table = StringBuffer();
    for (final MapEntry(key: swift, value: dart) in twins.entries) {
      final swiftNames = [
        for (final m in RegExp(r'func (test\w+)\(').allMatches(File('$swiftTests/$swift').readAsStringSync()))
          m.group(1)!,
      ]..sort();
      final dartNames = [
        for (final m in RegExp(r"test\('(test\w+)'").allMatches(File('test/$dart').readAsStringSync())) m.group(1)!,
      ]..sort();
      expect(dartNames, swiftNames, reason: '$dart against $swift');
      swiftCount += swiftNames.length;
      dartCount += dartNames.length;
      table.writeln('$swift ${swiftNames.length} = $dart ${dartNames.length}');
    }
    expect(dartCount, swiftCount);
    // ignore: avoid_print
    print('${table}Swift tests $swiftCount, Dart twins $dartCount');
  });

  test('the pure files import no Flutter, so the regression runner runs under plain dart', () {
    const pure = [
      'audio_detector.dart',
      'call_gate.dart',
      'detector_fixture.dart',
      'engine_interfaces.dart',
      'file_analyzer.dart',
      'regression.dart',
      'timer_types.dart',
      'wav.dart',
    ];
    for (final name in pure) {
      final source = File('lib/src/$name').readAsStringSync();
      expect(source, isNot(contains('package:flutter')), reason: name);
      expect(source, isNot(contains("'dart:ui'")), reason: name);
      expect(source, isNot(contains("'dart:ffi'")), reason: name);
    }
    final detector = File('lib/src/audio_detector.dart').readAsStringSync();
    expect(RegExp(r"^import '([^']+)'", multiLine: true).allMatches(detector).map((m) => m[1]), [
      'dart:math',
      'dart:typed_data',
    ], reason: 'the detector is one Dart file with no dependency');
  });
}
