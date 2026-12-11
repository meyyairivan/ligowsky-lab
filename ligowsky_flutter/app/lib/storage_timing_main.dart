// Gate A3, row 5, on a phone: 2,000 rounds in the database, first page of summaries, search.
// Not the app: a second entry point, built only when it is named.
//
//   cd ligowsky_flutter/app
//   flutter run --release -t lib/storage_timing_main.dart
//
// The readings are shown on the screen and written to the log (`adb logcat -s flutter`), each line starting
// "A3 timing". Timing is only measured on a release build.

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:trap_data/tools/storage_timing.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_design/trap_design.dart';

/// Three runs, each with a new database file in the app's own storage.
Future<List<String>> _measure() async {
  final lines = <String>['A3 timing: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}'];
  for (var run = 1; run <= 3; run++) {
    final folder = await Directory.systemTemp.createTemp('a3-timing-');
    final file = TrapDatabase.fileIn(folder);
    final repo = DriftRoundRepository(TrapDatabase.open(file));
    try {
      final timing = await measureStorage(repo);
      lines
        ..addAll(timing.lines('A3 timing, run $run'))
        ..add(
          'A3 timing, run $run: database file ${file.path}, ${(await file.length() / 1048576).toStringAsFixed(1)} MB',
        );
    } finally {
      await repo.close();
      await folder.delete(recursive: true);
    }
  }
  return lines;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _TimingApp(lines: ['A3 timing: measuring, three runs of 2,000 rounds …']));
  List<String> lines;
  try {
    lines = await _measure();
  } on Object catch (e) {
    lines = ['A3 timing: FAILED: $e'];
  }
  lines.forEach(debugPrint);
  runApp(_TimingApp(lines: lines));
}

class _TimingApp extends StatelessWidget {
  const _TimingApp({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LIGOWSKY storage timing',
    debugShowCheckedModeBanner: false,
    theme: bwThemeData(Brightness.light),
    darkTheme: bwThemeData(Brightness.dark),
    home: Scaffold(
      body: SafeArea(
        child: ListView(children: [for (final line in lines) BWCard(child: BWLabel(line))]),
      ),
    ),
  );
}
