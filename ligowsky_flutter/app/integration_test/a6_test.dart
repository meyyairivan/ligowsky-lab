// Phase A6 on a device or an emulator, in demo mode, through the screens: the report assets read from the app's
// own bundle (the fonts of trap_design, the logo of trap_reports), the Rounds list and a round's scorecard, every
// export written to the device's storage and read back, Analysis, Schemes, and a final of 30 targets.
//
//   cd ligowsky_flutter/app
//   flutter test integration_test/a6_test.dart -d <device id>
//
// Demo mode never touches the microphone or the real store, and it keeps what is shared instead of opening the
// share sheet: the sheet itself and the file picker are gate A6 row 11, on a phone, by hand.

import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/library_actions.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:ligowsky/screens/finals_screen.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_reports/trap_reports.dart';

Finder control(String id) => find.byKey(ValueKey(id));

Future<void> pumpUntil(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 15)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for $finder');
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapControl(WidgetTester tester, String id) async {
  await pumpUntil(tester, control(id));
  await tester.ensureVisible(control(id));
  await tester.pumpAndSettle();
  await tester.tap(control(id));
  await tester.pumpAndSettle();
}

Future<void> open(WidgetTester tester, AppSection section) async {
  final sidebar = control('nav.${section.rawValue}');
  if (sidebar.evaluate().isNotEmpty) {
    await tester.tap(sidebar);
  } else if (AppSection.main.contains(section)) {
    await tester.tap(find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.text(section.title)));
  } else {
    // the last slot of the nav: "More", or the name of the place it has open
    await tester.tap(
      find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.byType(BWPressable)).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(section.title).last);
  }
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo mode: Rounds, exports, Analysis, Schemes and a final of 30 targets', (tester) async {
    // no `reports:` here: the fonts and the logo come from the bundle built into the APK
    final app = await DemoMode.makeApp();
    final sharing = app.sharing as RecordingFileSharing;
    expect(app.reports.logo, isNotNull, reason: 'the logo is in the bundle');
    expect(app.reports.font(Face.regular).glyph(0x41), isNot(0));
    await tester.pumpWidget(TrapAppRoot(app: app));
    await tester.pumpAndSettle();

    // Rounds: the list, a round's page with its scorecard
    await open(tester, AppSection.rounds);
    await pumpUntil(tester, control('rounds.row.demo13'));
    expect(find.text('15 rounds'), findsOneWidget);
    await tester.tap(find.descendant(of: control('rounds.row.demo13'), matching: find.byType(BWPressable)).first);
    await tester.pumpAndSettle();
    await pumpUntil(tester, control('rounds.scorecard'));

    // every export of a round, written on the device and read back
    final round = (await app.repository.fetch('demo13'))!;
    final sizes = <String, int>{};
    for (final format in ExporterFactory.formats(ExportContext.round)) {
      final result = (await LibraryActions.shareRound(app, round, format))!;
      final bytes = await result.file.readAsBytes();
      expect(bytes.length, result.bytes);
      sizes[result.filename] = bytes.length;
      switch (format) {
        case ExportFormat.png:
          expect(bytes.sublist(1, 4), 'PNG'.codeUnits);
        case ExportFormat.pdf:
          expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
        case ExportFormat.csv:
          expect(utf8.decode(bytes), startsWith('round_id,shooter_id,'));
        case ExportFormat.json:
          break;
      }
    }
    final backup = (await LibraryActions.shareLibrary(app, ExportFormat.json, title: 'Back up all rounds'))!;
    expect(await backup.file.readAsString(), contains('ligowsky-backup'));
    sizes[backup.filename] = backup.bytes;
    await tapControl(tester, 'rounds.back');

    // Analysis: every section drawn, the report as PDF
    await open(tester, AppSection.analysis);
    await pumpUntil(tester, control('analysis.section.overview'));
    for (final s in ReportSection.values) {
      expect(control('analysis.section.${s.name}'), findsOneWidget, reason: s.name);
    }
    await tapControl(tester, 'analysis.share');
    await pumpUntil(tester, find.byType(TrapAppRoot));
    final end = DateTime.now().add(const Duration(seconds: 20));
    while (!sharing.shared.last.file.path.contains('analysis') && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final report = sharing.shared.last;
    expect(report.mimeType, 'application/pdf');
    expect(latin1.decode((await report.file.readAsBytes()).sublist(0, 5)), '%PDF-');
    sizes[report.file.uri.pathSegments.last] = await report.file.length();
    await tapControl(tester, 'analysis.kind.AnalysisKind.finals');
    await pumpUntil(tester, find.byType(FinalsAnalysisView));

    // Schemes
    await open(tester, AppSection.schemes);
    await tapControl(tester, 'schemes.pick.7');
    expect(find.text('SCHEME 7'), findsOneWidget);
    expect(find.byType(BWTableRow), findsNWidgets(15));

    // a final: 30 targets, every stage, Gold, its scorecard as PDF
    await app.finals.begin(
      Round.create()
        ..place = 'Kongunadu (KRC)'
        ..field = 1,
    );
    await open(tester, AppSection.record);
    await pumpUntil(tester, find.byType(FinalsRecordView));
    await tapControl(tester, 'finals.start');
    for (var shot = 1; shot <= 30; shot++) {
      await tapControl(tester, shot == 13 ? 'finals.lost' : 'finals.hit');
      if (const [10, 15, 20, 25].contains(shot)) await tapControl(tester, 'finals.continue');
    }
    await tapControl(tester, 'finals.gold');
    await pumpUntil(tester, control('finals.done'));
    expect(app.finals.current.finish, FinalsFinish.gold);
    expect((app.finals.current.hits, app.finals.current.shot), (29, 30));
    final card = await LibraryActions.shareFinal(app, app.finals.current);
    expect(latin1.decode((await card.file.readAsBytes()).sublist(0, 5)), '%PDF-');
    sizes[card.filename] = card.bytes;
    expect(app.finals.list, hasLength(7));

    // ignore: avoid_print
    print('A6 on the device: exports written and read back: $sizes');
  });
}
