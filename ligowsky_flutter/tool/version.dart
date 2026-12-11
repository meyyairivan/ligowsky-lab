// The app's version, kept in ONE place: `version: <name>+<build>` in app/pubspec.yaml (phase A8). Flutter gives it to
// Gradle as versionName and versionCode; `AppInfo` in app/lib/app_settings.dart mirrors it for the rounds and the
// About row and is kept equal by app/test/gate_test.dart and by `bump` here.
//
//   dart run tool/version.dart            prints  name=1.0.0 build=1  (exit 1 if AppInfo differs from pubspec)
//   dart run tool/version.dart bump       raises the build number by one in pubspec and AppInfo, prints the new one
//
// Scripts/android-release.ps1 runs `bump` before it builds a release. Run from ligowsky_flutter/.

import 'dart:io';

/// `name` and `build` of a version line.
typedef AppVersion = ({String name, int build});

final _pubspecLine = RegExp(r'^version: (\d+\.\d+\.\d+)\+(\d+)[ \t]*$', multiLine: true);
final _appInfoName = RegExp(r"(static const version = ')([^']*)(';)");
final _appInfoBuild = RegExp(r"(static const build = ')([^']*)(';)");

/// The version of a pubspec's text; throws a [FormatException] when there is no `version: x.y.z+n` line.
AppVersion readPubspec(String pubspec) {
  final m = _pubspecLine.firstMatch(pubspec);
  if (m == null) throw const FormatException('app/pubspec.yaml has no "version: x.y.z+n" line');
  return (name: m[1]!, build: int.parse(m[2]!));
}

/// The version `AppInfo` holds in the text of app_settings.dart.
AppVersion readAppInfo(String source) {
  final n = _appInfoName.firstMatch(source), b = _appInfoBuild.firstMatch(source);
  if (n == null || b == null) throw const FormatException('app_settings.dart has no AppInfo.version / AppInfo.build');
  final build = int.tryParse(b[2]!);
  if (build == null) throw FormatException('AppInfo.build is not a number: ${b[2]}');
  return (name: n[2]!, build: build);
}

/// The two texts with the build number raised by one; [pubspec] and [appInfo] must agree first.
({String pubspec, String appInfo, AppVersion version}) bump(String pubspec, String appInfo) {
  final p = readPubspec(pubspec), a = readAppInfo(appInfo);
  if (p != a) throw FormatException('AppInfo ${a.name}+${a.build} differs from pubspec ${p.name}+${p.build}');
  final next = (name: p.name, build: p.build + 1);
  return (
    pubspec: pubspec.replaceFirst(_pubspecLine, 'version: ${next.name}+${next.build}'),
    appInfo: appInfo.replaceFirstMapped(_appInfoBuild, (m) => '${m[1]}${next.build}${m[3]}'),
    version: next,
  );
}

void main(List<String> args) {
  final pubspecFile = File('app/pubspec.yaml'), appInfoFile = File('app/lib/app_settings.dart');
  final pubspec = pubspecFile.readAsStringSync(), appInfo = appInfoFile.readAsStringSync();
  if (args.isEmpty) {
    final p = readPubspec(pubspec), a = readAppInfo(appInfo);
    stdout.writeln('name=${p.name} build=${p.build}');
    if (p != a) {
      stderr.writeln('AppInfo ${a.name}+${a.build} differs from pubspec ${p.name}+${p.build}');
      exitCode = 1;
    }
  } else if (args.single == 'bump') {
    final r = bump(pubspec, appInfo);
    pubspecFile.writeAsStringSync(r.pubspec);
    appInfoFile.writeAsStringSync(r.appInfo);
    stdout.writeln('name=${r.version.name} build=${r.version.build}');
  } else {
    stderr.writeln('usage: dart run tool/version.dart [bump]');
    exitCode = 64;
  }
}
