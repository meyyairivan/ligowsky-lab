// Shared by the tests of this package: the assets read from the files, the fonts loaded into the test engine, the
// rounds of the Swift tests, and the folder a run may write previews into.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_reports/trap_reports.dart';

/// The font files of `trap_design`, from this package's folder (where `flutter test` runs).
const fontFolder = '../trap_design/fonts';

/// The assets as the app loads them, read from the files.
ReportAssets fileAssets({bool logo = true}) {
  Uint8List font(int i) => File('$fontFolder/${ReportAssets.fontFiles[i]}').readAsBytesSync();
  return ReportAssets(
    regular: font(0),
    medium: font(1),
    semibold: font(2),
    numeric: font(3),
    logoPng: logo ? File('assets/${ReportAssets.logoFile}').readAsBytesSync() : null,
  );
}

bool _fontsLoaded = false;

/// Loads Inter and Bebas Neue into the test engine, so the PNG is drawn with them and not with the test font.
Future<void> loadFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader('packages/trap_design/$name');
    for (final file in files) {
      loader.addFont(File('$fontFolder/$file').readAsBytes().then((bytes) => ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await family('Inter', ReportAssets.fontFiles.sublist(0, 3));
  await family('BebasNeue', ReportAssets.fontFiles.sublist(3));
}

/// Where previews go when `REPORT_PREVIEW_DIR` is set (the Swift tests use the same variable); null otherwise.
Directory? get previewFolder {
  final path = Platform.environment['REPORT_PREVIEW_DIR'];
  if (path == null || path.isEmpty) return null;
  return Directory(path)..createSync(recursive: true);
}

/// The round of the Swift tests: one target recorded.
Round sampleRound() {
  final r = Round(id: 'r1', createdAt: '2026-10-22T07:00:00.000Z', date: '2026-10-22', startTime: '09:30')
    ..sessionId = '20261022-0930-MT'
    ..place = 'Capri Range'
    ..sky = 'part'
    ..wind = 'light'
    ..temperature = 24
    ..humidity = 55;
  r.directions[0] = Direction.left;
  r.results[0] = TargetResult.hitFirst;
  r.firstShot[0] = 0.704;
  return r;
}

/// A full scheme-1 round with every direction, both barrels, losses and first-shot times (Swift: `fullRound`).
Round fullRound({required String id, required List<int> lostAt}) {
  final r = Round(id: id, createdAt: '2026-10-17T15:10:00.000Z', date: '2026-10-17', startTime: '15:10')
    ..sessionId = '20261017-1510-MT'
    ..scheme = 1
    ..sky = 'rain'
    ..wind = 'light'
    ..temperature = 31
    ..humidity = 63;
  const pattern = [Direction.right, Direction.right, Direction.straight, Direction.left, Direction.left];
  for (var i = 0; i < Round.targetCount; i++) {
    r.directions[i] = pattern[i ~/ 5];
    r.results[i] = lostAt.contains(i)
        ? TargetResult.lost
        : (i % 4 == 1 ? TargetResult.hitSecond : TargetResult.hitFirst);
    r.firstShot[i] = 0.72 + ((i * 7) % 13) * 0.01;
    if (r.results[i] != TargetResult.hitFirst) r.secondShot[i] = r.firstShot[i]! + 0.4;
  }
  return r;
}
