// Shared by the widget tests: the real fonts, the app at a given window size, and small finders.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:ligowsky/screens/auth_screens.dart' show AuthGate;
import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

/// The moment the demo rounds are built around, so every run shows the same Home.
final demoNow = DateTime(2026, 11, 20, 9, 30);

bool _fontsLoaded = false;

/// Loads Inter and Bebas Neue, so text is measured as on a phone and not with the test font.
Future<void> loadFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  const folder = '../packages/trap_design/fonts';
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader('packages/trap_design/$name');
    for (final file in files) {
      loader.addFont(File('$folder/$file').readAsBytes().then((bytes) => ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await family('Inter', ['Inter_400Regular.ttf', 'Inter_500Medium.ttf', 'Inter_600SemiBold.ttf']);
  await family('BebasNeue', ['BebasNeue_400Regular.ttf']);
}

/// Shows [app] in a window of [size] dp, opened on [section]. With [gate] the sign-in gate stands in front of the
/// shell, as it did under ADR-018: only the tests of the kept sign-in screens ask for it (ADR-021).
Future<void> pumpApp(
  WidgetTester tester,
  AppModel app, {
  Size size = const Size(360, 800),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  AppSection? section,
  bool reduceMotion = false,
  bool gate = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  }
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  if (section != null) await app.defaults.set(AppState.sectionKey, section.rawValue);
  await tester.pumpWidget(
    TrapAppRoot(
      key: UniqueKey(),
      app: app,
      themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      now: demoNow,
      gate: gate ? (shell) => AuthGate(child: shell) : null,
    ),
  );
  await tester.pumpAndSettle();
}

/// A control by its `screen.element.name` key.
Finder control(String id) => find.byKey(ValueKey(id));

/// Scrolls [id] into view and taps it.
Future<void> tapControl(WidgetTester tester, String id) async {
  final finder = control(id);
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

/// Opens a place from the phone's bottom nav or the tablet's sidebar.
Future<void> openSection(WidgetTester tester, AppSection section) async {
  final sidebar = control('nav.${section.rawValue}');
  if (sidebar.evaluate().isNotEmpty) {
    await tester.tap(sidebar);
  } else {
    await tester.tap(find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.text(section.title)));
  }
  await tester.pumpAndSettle();
}
