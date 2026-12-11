// Phase A3, gate row 1, kept true by a test: every Swift test of TrapDataTests has a Dart twin of the same name,
// and the twins that use a repository run against every implementation.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/stores.dart';

/// The Swift test folder, relative to the package folder (where `flutter test` runs).
const swiftTests = '../../../Packages/TrapData/Tests/TrapDataTests';

/// Swift test file to its Dart twin.
const twins = {'BackupFormatTests.swift': 'backup_format_test.dart', 'TrapDataTests.swift': 'trap_data_test.dart'};

/// The implementations the phase asks for; `stores` must hold exactly these.
const implementations = ['in memory', 'drift'];

void main() {
  test('every Swift test of TrapDataTests has a Dart twin of the same name', () {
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

  test('the twins run against the in-memory and the drift repository', () {
    expect([for (final s in stores) s.name], implementations);
    final source = File('test/trap_data_test.dart').readAsStringSync();
    expect(source, contains('for (final store in stores)'));
    // the tests inside that loop: everything before the group that uses no repository
    final inLoop = source.substring(0, source.indexOf("group('TrapDataTests, no repository'"));
    final perStore = RegExp(r"test\('(test\w+)'").allMatches(inLoop).length;
    // ignore: avoid_print
    print('$perStore twins run once for each of: ${implementations.join(', ')}');
    expect(perStore, 5);
  });
}
