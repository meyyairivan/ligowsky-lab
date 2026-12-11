// Phase A7, kept true by a test: every Swift test of TrapPlatformTests has a Dart twin of the same name, every Swift
// source file of TrapPlatform has its Dart file, the package takes nothing from pub.dev, holds no network code, and
// its Android side declares exactly the permissions the owner agreed (20 Nov 2026). The Swift files are read in place.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const swiftTests = '../../../Packages/TrapPlatform/Tests/TrapPlatformTests';
const swiftSources = '../../../Packages/TrapPlatform/Sources/TrapPlatform';

/// Swift source file to the Dart files that port it.
const ports = {
  'AppLifecycle.swift': ['lifecycle.dart', 'phone.dart'],
  'Diagnostics.swift': ['diagnostics.dart'],
  'Keychain.swift': ['secrets.dart'],
  'LocalNotifications.swift': ['notifications.dart'],
  'NetworkMonitor.swift': ['network.dart'],
  'PowerMonitor.swift': ['power.dart'],
  'Storage.swift': ['storage.dart', 'defaults.dart'],
};

void main() {
  test('every Swift test of TrapPlatformTests has a Dart twin of the same name', () {
    final files = [
      for (final f in Directory(swiftTests).listSync().whereType<File>())
        if (f.path.endsWith('.swift')) f.uri.pathSegments.last,
    ];
    expect(files, ['TrapPlatformTests.swift'], reason: 'a Swift test file was added or removed');
    final swift = [
      for (final m in RegExp(
        r'func (test\w+)\(',
      ).allMatches(File('$swiftTests/TrapPlatformTests.swift').readAsStringSync()))
        m[1]!,
    ]..sort();
    final source = File('test/trap_platform_test.dart').readAsStringSync();
    final dart = [for (final m in RegExp(r"test\('(test\w+)'").allMatches(source)) m[1]!]..sort();
    expect(dart, swift);
    expect(swift, hasLength(5));
    expect(source, isNot(contains('skip:')), reason: 'no twin is skipped');
    // ignore: avoid_print
    print('TrapPlatformTests.swift ${swift.length} = trap_platform_test.dart ${dart.length}: ${swift.join(', ')}');
  });

  test('every Swift source file of TrapPlatform has its Dart file', () {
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

  test('nothing from pub.dev, no network code, no library in the Android build', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final dependencies = pubspec.substring(pubspec.indexOf('\ndependencies:'), pubspec.indexOf('\ndev_dependencies:'));
    expect(
      [for (final m in RegExp(r'^  (\w+):', multiLine: true).allMatches(dependencies)) m[1]!],
      // trap_io is this repository's own package (dart:io, or its web stand-in), not pub.dev
      ['flutter', 'trap_io', 'trap_core', 'trap_weather'],
    );
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final s = f.readAsStringSync();
      expect(RegExp(r'HttpClient|Socket\b|package:http').hasMatch(s), isFalse, reason: '${f.path}: no network');
    }
    final gradle = File('android/build.gradle.kts').readAsStringSync();
    final body = gradle.substring(gradle.indexOf('\nandroid {'));
    expect(body, isNot(contains('dependencies')), reason: 'no Gradle library is added');
    // Source files only: the notification icon PNGs (phase A8) are not text.
    final sources = Directory('android/src')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => RegExp(r'\.(kt|java|xml)$').hasMatch(f.path));
    expect(sources.where((f) => f.path.endsWith('.kt')), isNotEmpty);
    for (final f in sources) {
      final s = f.readAsStringSync();
      expect(
        RegExp(r'java\.net|HttpURLConnection|okhttp|\bURL\(').hasMatch(s),
        isFalse,
        reason: '${f.path}: no network',
      );
    }
  });

  test('the Android side declares exactly the agreed permissions, one receiver, no service', () {
    final manifest = File('android/src/main/AndroidManifest.xml').readAsStringSync();
    final permissions = [
      for (final m in RegExp(r'<uses-permission android:name="android\.permission\.(\w+)"').allMatches(manifest)) m[1]!,
    ]..sort();
    expect(permissions, ['ACCESS_COARSE_LOCATION', 'ACCESS_NETWORK_STATE', 'POST_NOTIFICATIONS']);
    expect(manifest, isNot(contains('<service')));
    expect(manifest, isNot(contains('FOREGROUND')));
    expect(manifest, isNot(contains('ACCESS_FINE_LOCATION')));
    expect(manifest, isNot(contains('ALARM')));
    expect(manifest, isNot(contains('BOOT_COMPLETED')));
    expect(RegExp('<receiver').allMatches(manifest), hasLength(1));
    expect(manifest, contains('android:exported="false"'));
  });
}
