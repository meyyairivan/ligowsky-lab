// Phase A7, kept true by a test: every Swift test of TrapWeatherTests has a Dart twin of the same name, every Swift
// source file of TrapWeather has its Dart file, the package takes nothing from pub.dev, and the one host it names is
// Open-Meteo. The Swift files are read in place.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const swiftTests = '../../../Packages/TrapWeather/Tests/TrapWeatherTests';
const swiftSources = '../../../Packages/TrapWeather/Sources/TrapWeather';

/// Swift test file to its Dart twin.
const twins = {'TrapWeatherTests.swift': 'trap_weather_test.dart', 'HTTPClientTests.swift': 'http_client_test.dart'};

/// Swift source file to the Dart file that ports it (`LocationOnce.swift`: the interface here, the Android half in
/// trap_platform's `ChannelLocation`).
const ports = {
  'HTTPClient.swift': 'http_client.dart',
  'Weather.swift': 'weather.dart',
  'LocationOnce.swift': 'location.dart',
};

void main() {
  test('every Swift test of TrapWeatherTests has a Dart twin of the same name', () {
    final files = [
      for (final f in Directory(swiftTests).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ]..sort();
    expect(files, twins.keys.toList()..sort(), reason: 'a Swift test file was added or removed');
    var total = 0;
    for (final MapEntry(key: swift, value: dart) in twins.entries) {
      final names = [
        for (final m in RegExp(r'func (test\w+)\(').allMatches(File('$swiftTests/$swift').readAsStringSync())) m[1]!,
      ]..sort();
      final source = File('test/$dart').readAsStringSync();
      final twinsFound = [for (final m in RegExp(r"test\('(test\w+)'").allMatches(source)) m[1]!]..sort();
      expect(twinsFound, names, reason: '$dart against $swift');
      expect(source, isNot(contains('skip:')), reason: 'no twin is skipped');
      total += names.length;
      // ignore: avoid_print
      print('$swift ${names.length} = $dart ${twinsFound.length}: ${names.join(', ')}');
    }
    expect(total, 10);
  });

  test('every Swift source file of TrapWeather has its Dart file', () {
    final swift = [
      for (final f in Directory(swiftSources).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ]..sort();
    expect(swift, ports.keys.toList()..sort(), reason: 'a Swift source file was added or removed');
    for (final MapEntry(key: file, value: dart) in ports.entries) {
      expect(File('lib/src/$dart').existsSync(), isTrue, reason: '$file → $dart');
    }
  });

  test('nothing from pub.dev, no Flutter, and the only host named is api.open-meteo.com', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final dependencies = pubspec.substring(pubspec.indexOf('\ndependencies:'), pubspec.indexOf('\ndev_dependencies:'));
    // trap_io is this repository's own package (dart:io, or its web stand-in), not pub.dev
    expect(
      [for (final m in RegExp(r'^  (\w+):', multiLine: true).allMatches(dependencies)) m[1]!],
      ['trap_io', 'trap_core'],
    );
    final hosts = <String>{};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final source = file.readAsStringSync();
      for (final m in RegExp(r"^import '([^']+)'", multiLine: true).allMatches(source)) {
        expect(
          m[1],
          anyOf(
            startsWith('dart:'),
            startsWith('package:trap_core/'),
            startsWith('package:trap_io/'),
            isNot(contains(':')),
          ),
          reason: file.path,
        );
      }
      expect(source, isNot(contains('package:flutter')), reason: file.path);
      for (final m in RegExp(r'https?://([A-Za-z0-9.\-]+)').allMatches(source)) {
        hosts.add(m[1]!);
      }
      for (final m in RegExp(r"host = '([^']+)'").allMatches(source)) {
        hosts.add(m[1]!);
      }
    }
    expect(hosts.difference({r'$host'}), {'api.open-meteo.com'});
  });
}
