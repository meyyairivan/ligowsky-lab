// Phase A2, gate rows 2 and 4, kept true by a test: every Swift test has a Dart twin of the same name, and the
// library imports nothing but the four allowed Dart libraries.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Swift test folder, relative to the package folder (where `flutter test` runs).
const swiftTests = '../../../Packages/TrapCore/Tests/TrapCoreTests';

/// Swift test file to its Dart twin.
const twins = {
  'AnalysisReportTests.swift': 'analysis_report_test.dart',
  'DocumentAndExportTests.swift': 'document_and_export_test.dart',
  'FinalsRoundTests.swift': 'finals_round_test.dart',
  'ReleaseTimeTests.swift': 'release_time_test.dart',
  'ResultTimingTests.swift': 'result_timing_test.dart',
  'RoundSessionTests.swift': 'round_session_test.dart',
  'SchemeAndRuleTests.swift': 'scheme_and_rule_test.dart',
  'TrapAnalysisTests.swift': 'trap_analysis_test.dart',
  'TwelveSecondsTests.swift': 'twelve_seconds_test.dart',
  'ValidationAndPerformanceTests.swift': 'validation_and_performance_test.dart',
};

/// Swift files of the test folder that hold no tests.
const helpers = {'Fixtures.swift'};

void main() {
  test('every Swift test of TrapCoreTests has a Dart twin of the same name', () {
    final swiftFiles = [
      for (final f in Directory(swiftTests).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ]..sort();
    expect(swiftFiles, [...twins.keys, ...helpers]..sort(), reason: 'a Swift test file was added or removed');
    var swiftCount = 0, dartCount = 0;
    final table = StringBuffer();
    for (final MapEntry(key: swift, value: dart) in twins.entries) {
      final swiftNames = [
        for (final m in RegExp(r'func (test\w+)\(').allMatches(File('$swiftTests/$swift').readAsStringSync()))
          m.group(1)!,
      ];
      final dartNames = [
        for (final m in RegExp(r"test\('(test\w+)'").allMatches(File('test/$dart').readAsStringSync())) m.group(1)!,
      ];
      expect(dartNames, swiftNames, reason: '$dart against $swift');
      swiftCount += swiftNames.length;
      dartCount += dartNames.length;
      table.writeln('$swift ${swiftNames.length} = $dart ${dartNames.length}');
    }
    expect(dartCount, swiftCount);
    // ignore: avoid_print
    print('${table}Swift tests $swiftCount, Dart twins $dartCount');
  });

  test('trap_core imports nothing but dart:core, dart:convert, dart:math and dart:typed_data', () {
    const allowed = {'dart:core', 'dart:convert', 'dart:math', 'dart:typed_data'};
    final files = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart')) f,
    ];
    expect(files.length, greaterThan(15));
    final outside = <String>[];
    final used = <String>{};
    for (final f in files) {
      for (final m in RegExp(
        r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
        multiLine: true,
      ).allMatches(f.readAsStringSync())) {
        final uri = m.group(1)!;
        if (uri.contains(':')) {
          used.add(uri);
          if (!allowed.contains(uri)) outside.add('${f.path}: $uri');
        } else if (uri.contains('..')) {
          outside.add('${f.path}: $uri leaves the package');
        }
      }
    }
    expect(outside, isEmpty);
    // ignore: avoid_print
    print('${files.length} files in lib; libraries imported: ${(used.toList()..sort()).join(', ')}');
  });
}
