// Phase A8, versioning: one place (app/pubspec.yaml), the build number raised by the release script, AppInfo equal.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/version.dart';

const pubspec = 'name: ligowsky\npublish_to: none\nversion: 1.2.3+41\n\nenvironment:\n  sdk: ^3.14.0\n';
const appInfo =
    "abstract final class AppInfo {\n  static const version = '1.2.3';\n\n"
    "  static const build = '41';\n}\n";

void main() {
  test('reads the one version line and AppInfo', () {
    expect(readPubspec(pubspec), (name: '1.2.3', build: 41));
    expect(readAppInfo(appInfo), (name: '1.2.3', build: 41));
    expect(() => readPubspec('version: 1.2\n'), throwsFormatException);
    expect(() => readAppInfo('class AppInfo {}'), throwsFormatException);
  });

  test('bump raises the build number by one in both and changes nothing else', () {
    final r = bump(pubspec, appInfo);
    expect(r.version, (name: '1.2.3', build: 42));
    expect(r.pubspec, pubspec.replaceFirst('+41', '+42'));
    expect(r.appInfo, appInfo.replaceFirst("'41'", "'42'"));
    expect(readAppInfo(r.appInfo), readPubspec(r.pubspec));
  });

  test('bump refuses when AppInfo and pubspec already differ', () {
    expect(() => bump(pubspec, appInfo.replaceFirst("'41'", "'40'")), throwsFormatException);
  });

  test("the app's own files agree today", () {
    final p = readPubspec(File('app/pubspec.yaml').readAsStringSync());
    final a = readAppInfo(File('app/lib/app_settings.dart').readAsStringSync());
    expect(a, p);
    expect(p.build, greaterThan(0));
  });
}
