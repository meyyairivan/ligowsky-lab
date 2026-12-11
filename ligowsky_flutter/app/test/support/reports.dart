// Shared by the tests: the report assets read from the package folders (the app reads the same files from its
// bundle), and the golden fixtures read in place.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:trap_reports/trap_reports.dart';

ReportAssets? _assets;

/// The four font files of `trap_design` and the logo of `trap_reports`, from the app folder (where `flutter test`
/// runs).
ReportAssets testReports() {
  Uint8List font(int i) => File('../packages/trap_design/fonts/${ReportAssets.fontFiles[i]}').readAsBytesSync();
  return _assets ??= ReportAssets(
    regular: font(0),
    medium: font(1),
    semibold: font(2),
    numeric: font(3),
    logoPng: File('../packages/trap_reports/assets/${ReportAssets.logoFile}').readAsBytesSync(),
  );
}

/// The golden fixtures of the Swift package, never copied (fixed decision 8).
const fixtureFolder = '../../Packages/TrapCore/Tests/TrapCoreTests/Fixtures';

/// The fixture file [name] as text.
String fixtureText(String name) => File('$fixtureFolder/$name').readAsStringSync();

/// The fixture file [name] as parsed JSON.
Object? fixtureJson(String name) => jsonDecode(fixtureText(name));
