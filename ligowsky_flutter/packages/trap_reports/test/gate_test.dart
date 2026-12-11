// Phase A6, kept true by a test: every Swift test of TrapReportsTests has a Dart twin of the same name, every Swift
// source file of TrapReports has its Dart file, and the package takes nothing from pub.dev that was not agreed.
// The Swift files are read in place.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const swiftTests = '../../../Packages/TrapReports/Tests/TrapReportsTests';
const swiftSources = '../../../Packages/TrapReports/Sources/TrapReports';

/// Swift source file to the Dart files that port it.
const ports = {
  'Exporter.swift': ['exporter.dart'],
  'ScorecardView.swift': ['scorecard.dart'],
  'ScorecardExporters.swift': ['scorecard.dart', 'pdf_render.dart', 'canvas_render.dart'],
  'AnalysisSections.swift': ['report_sections.dart', 'report_blocks.dart', 'report_style.dart', 'widgets.dart'],
  'AnalysisPDFExporter.swift': ['analysis_pdf.dart'],
  'FinalsAnalysisView.swift': ['finals_analysis.dart'],
  'FinalsScorecard.swift': ['finals_scorecard.dart', 'finals_analysis.dart'],
  'TwelveSecondsReport.swift': ['twelve_seconds_report.dart'],
};

void main() {
  test('every Swift test of TrapReportsTests has a Dart twin of the same name', () {
    final files = [
      for (final f in Directory(swiftTests).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ];
    expect(files, ['TrapReportsTests.swift'], reason: 'a Swift test file was added or removed');
    final swift = [
      for (final m in RegExp(
        r'func (test\w+)\(',
      ).allMatches(File('$swiftTests/TrapReportsTests.swift').readAsStringSync()))
        m.group(1)!,
    ]..sort();
    final source = File('test/trap_reports_test.dart').readAsStringSync();
    final dart = [for (final m in RegExp(r"test(?:Widgets)?\('(test\w+)'").allMatches(source)) m.group(1)!]..sort();
    expect(dart, swift);
    expect(swift, hasLength(10));
    expect(source, isNot(contains('skip:')), reason: 'no twin is skipped');
    // ignore: avoid_print
    print('TrapReportsTests.swift ${swift.length} = trap_reports_test.dart ${dart.length}: ${swift.join(', ')}');
  });

  test('every Swift source file of TrapReports has its Dart file', () {
    final swift = [
      for (final f in Directory(swiftSources).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ]..sort();
    expect(swift, ports.keys.toList()..sort(), reason: 'a Swift source file was added or removed');
    for (final MapEntry(key: file, value: dart) in ports.entries) {
      for (final name in dart) {
        expect(File('lib/src/$name').existsSync(), isTrue, reason: '$file → $name');
      }
    }
  });

  test('nothing from pub.dev but what packages.md lists: no PDF, chart, share or picker package', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final dependencies = pubspec.substring(pubspec.indexOf('\ndependencies:'), pubspec.indexOf('\ndev_dependencies:'));
    final names = [for (final m in RegExp(r'^  (\w+):', multiLine: true).allMatches(dependencies)) m.group(1)!];
    // trap_io is this repository's own package (dart:io, or its web stand-in), not pub.dev
    expect(names, ['flutter', 'material_ui', 'trap_io', 'trap_core', 'trap_data', 'trap_design']);
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final source = file.readAsStringSync();
      for (final m in RegExp(r"^import 'package:(\w+)/", multiLine: true).allMatches(source)) {
        expect(
          const ['flutter', 'trap_core', 'trap_data', 'trap_design', 'trap_io', 'trap_reports'],
          contains(m.group(1)),
          reason: file.path,
        );
      }
      expect(source, isNot(contains("'dart:html'")));
      expect(RegExp(r'HttpClient|Socket\b|package:http').hasMatch(source), isFalse, reason: '${file.path}: no network');
    }
  });

  test('the scratch file of the writing session is gone', () {
    expect(File('test/scratch_test.dart').existsSync(), isFalse);
  });
}
