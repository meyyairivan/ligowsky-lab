// The six Google Play screenshots, in the order of the store page (docs/android/play-store.md, section 6): Timer
// with a call-to-shot time, Record during a round, a finished round, Analysis, the scorecard, Home. Demo mode with
// sample data, light theme. The port of LIGOWSKYUITests/StoreScreenshotsUITests.swift.
//
// The test only brings each screen up, prints "STORE_SHOT <name>" and holds it; `tool/store_screenshots.sh` reads
// that line and takes the picture from the emulator, so the picture is the whole screen at its full size. Skipped
// unless the build defines STORE_SHOTS, so `flutter test integration_test` is unaffected. Run it with the script.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:trap_design/trap_design.dart';

const _on = bool.fromEnvironment('STORE_SHOTS');

/// How long each screen is held for the script to take its picture.
const _hold = Duration(seconds: 5);

Finder control(String id) => find.byKey(ValueKey(id));

Future<void> pumpFor(WidgetTester tester, Duration time) async {
  final end = DateTime.now().add(time);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pumpUntil(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 10)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for $finder');
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The demo app on [section], light theme.
Future<AppModel> launch(WidgetTester tester, AppSection section, {bool automatic = false}) async {
  final app = await DemoMode.makeApp(scripted: true, store: true);
  if (automatic) {
    app.settings.timing.arming = Arming.auto;
    app.record.apply(app.settings);
  }
  await app.defaults.set(AppState.sectionKey, section.rawValue);
  await tester.pumpWidget(TrapAppRoot(key: UniqueKey(), app: app, themeMode: ThemeMode.light));
  await pumpFor(tester, const Duration(seconds: 2));
  return app;
}

/// Opens a place from the bottom nav of a phone or the sidebar of a tablet.
Future<void> open(WidgetTester tester, AppSection section) async {
  final sidebar = control('nav.${section.rawValue}');
  await tester.tap(
    sidebar.evaluate().isNotEmpty
        ? sidebar
        : find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.text(section.title)),
  );
  await pumpFor(tester, const Duration(seconds: 1));
}

/// Tells the script the screen is ready and holds it.
Future<void> shot(WidgetTester tester, String name) async {
  await pumpFor(tester, const Duration(milliseconds: 600));
  // ignore: avoid_print, the line the script waits for
  print('STORE_SHOT $name');
  await pumpFor(tester, _hold);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('01 Timer with a call-to-shot time', skip: !_on, (tester) async {
    // automatic arming, as `-autoArm` on iOS: Start timer on Record arms, and the scripted timer answers with a
    // first shot (the Timer screen is gone; the file keeps its name)
    final app = await launch(tester, AppSection.record, automatic: true);
    await pumpUntil(tester, control('record.startTimer'));
    await tester.tap(control('record.startTimer'));
    final end = DateTime.now().add(const Duration(seconds: 8));
    while (app.record.readout?.first == null && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(app.record.readout?.first, isNotNull, reason: 'the timer showed no time');
    // on a short phone the line with the times is under the bottom nav: bring it into the picture
    final times = control('record.times');
    await pumpUntil(tester, times);
    if (tester.getBottomLeft(times).dy > tester.view.physicalSize.height / tester.view.devicePixelRatio * 0.8) {
      await Scrollable.ensureVisible(tester.element(times), alignment: 0.75);
    }
    await shot(tester, '01-timer');
  });

  testWidgets('02 Record during a round', skip: !_on, (tester) async {
    await launch(tester, AppSection.record);
    await shot(tester, '02-record');
  });

  testWidgets('05 the scorecard, then 03 the same round in Record', skip: !_on, (tester) async {
    await launch(tester, AppSection.home);
    await open(tester, AppSection.rounds);
    await pumpUntil(tester, control('rounds.row.demo13')); // the newest full round
    await tester.tap(control('rounds.row.demo13'));
    await pumpUntil(tester, control('rounds.scorecard'));
    await pumpFor(tester, const Duration(seconds: 1));
    await shot(tester, '05-scorecard');
    await tester.ensureVisible(control('rounds.openInRecord'));
    await tester.tap(control('rounds.openInRecord'));
    await pumpUntil(tester, find.text('ROUND COMPLETE'));
    await pumpFor(tester, const Duration(seconds: 1));
    await shot(tester, '03-finished-round');
  });

  testWidgets('04 Analysis by direction and station', skip: !_on, (tester) async {
    await launch(tester, AppSection.analysis);
    final card = control('analysis.section.direction');
    await tester.scrollUntilVisible(card, 200, scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(tester.element(card), alignment: 0.02);
    await shot(tester, '04-analysis');
  });

  testWidgets('06 Home', skip: !_on, (tester) async {
    await launch(tester, AppSection.home);
    await shot(tester, '06-home');
  });
}
