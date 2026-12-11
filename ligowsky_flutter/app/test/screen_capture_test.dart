// Screenshots of every screen with the demo data, for review decks: the phone (390 × 844 dp at 3×) and the browser
// window of the web/desktop build (1440 × 900 dp at 2×), light and dark. Skipped unless SCREENS_OUT_DIR is set:
//
//   cd ligowsky_flutter/app
//   SCREENS_OUT_DIR=<folder> flutter test test/screen_capture_test.dart
//
// Writes <folder>/Mobile App/<Light|Dark>/NN name.png and <folder>/Web App/<Light|Dark>/NN name.png. Long screens
// are also written scrolled ("NN name (2).png", ...), as a phone shows them.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:ligowsky/screens/auth_screens.dart' show AuthGate;
import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_reports/trap_reports.dart';

import 'a6_screens_test.dart' show openRow, pick, tapInList;
import 'a7_screens_test.dart' show a7App;
import 'support/pump.dart';
import 'support/reports.dart';

final _out = Platform.environment['SCREENS_OUT_DIR'] ?? '';

final class _Target {
  const _Target(this.folder, this.size, this.ratio, this.maxPages);
  final String folder;
  final Size size;
  final double ratio;
  final int maxPages;
}

const _targets = [_Target('Mobile App', Size(390, 844), 3, 4), _Target('Web App', Size(1440, 900), 2, 3)];

const _boundary = ValueKey('capture.boundary');

Future<void> _loadIconFont() async {
  final flutterRoot = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
  final candidates = [
    '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  ];
  for (final path in candidates) {
    final f = File(path);
    if (f.existsSync()) {
      final loader = FontLoader('MaterialIcons')..addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      await loader.load();
      return;
    }
  }
}

Future<void> _show(
  WidgetTester tester,
  AppModel app,
  _Target t,
  Brightness b, {
  AppSection? section,
  bool gate = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = t.size;
  addTearDown(tester.view.reset);
  if (section != null) await app.defaults.set(AppState.sectionKey, section.rawValue);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _boundary,
      child: TrapAppRoot(
        key: UniqueKey(),
        app: app,
        themeMode: b == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        now: demoNow,
        // the kept sign-in screens are drawn behind the gate only (ADR-021)
        gate: gate ? (shell) => AuthGate(child: shell) : null,
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
  // images (the logo, the profile photo) decode outside the fake clock
  for (final element in find.byType(Image).evaluate()) {
    final provider = (element.widget as Image).image;
    await tester.runAsync(() => precacheImage(provider, element));
  }
  await tester.pumpAndSettle();
}

/// The main vertical scrollable on screen: the one that can scroll furthest.
ScrollPosition? _mainScroll(WidgetTester tester) {
  ScrollPosition? best;
  for (final s in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    final p = s.position;
    if (p.axis != Axis.vertical || !p.hasContentDimensions) continue;
    if (best == null || p.maxScrollExtent > best.maxScrollExtent) best = p;
  }
  return best;
}

Future<void> _write(WidgetTester tester, String path, double ratio) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

/// Writes the screen, then the rest of a long screen one window at a time.
Future<void> _capture(WidgetTester tester, _Target t, Brightness b, String name, {bool scroll = true}) async {
  await _settle(tester);
  final dir = '$_out/${t.folder}/${b == Brightness.dark ? 'Dark' : 'Light'}';
  final pos = scroll ? _mainScroll(tester) : null;
  if (pos != null) pos.jumpTo(0);
  await tester.pumpAndSettle();
  await _write(tester, '$dir/$name.png', t.ratio);
  if (pos == null) return;
  for (var page = 2; page <= t.maxPages && pos.pixels < pos.maxScrollExtent - 1; page++) {
    pos.jumpTo(math.min(pos.pixels + pos.viewportDimension * 0.85, pos.maxScrollExtent));
    await tester.pumpAndSettle();
    await _write(tester, '$dir/$name ($page).png', t.ratio);
  }
  pos.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<AppModel> _demo({bool profileFirst = false, bool coachRequest = false}) =>
    DemoMode.makeApp(now: demoNow, reports: testReports(), profileFirst: profileFirst, coachRequest: coachRequest);

Future<void> _tap(WidgetTester tester, String id) async {
  await tester.ensureVisible(control(id));
  await tester.pumpAndSettle();
  await tester.tap(control(id));
  await _settle(tester);
}

Future<void> _back(WidgetTester tester) async {
  if (control('rounds.back').evaluate().isNotEmpty) {
    await _tap(tester, 'rounds.back');
  }
}

void main() {
  final skip = _out.isEmpty ? 'set SCREENS_OUT_DIR to write the screenshots' : null;
  setUpAll(() async {
    await loadFonts();
    await _loadIconFont();
  });

  testWidgets('scorecard PDF and PNG of every demo round', skip: skip != null, (tester) async {
    final app = await _demo();
    final rounds = await app.repository.fetchAll();
    final dir = Directory('$_out/PDF Reports/Scorecards')..createSync(recursive: true);
    final pdf = ScorecardPDFExporter(
      breakModel: BreakDistanceModel(),
      appVersion: AppInfo.version,
      assets: app.reports,
    );
    final png = ScorecardImageExporter(
      breakModel: BreakDistanceModel(),
      appVersion: AppInfo.version,
      assets: app.reports,
    );
    var n = 0;
    for (final r in rounds) {
      n += 1;
      final name =
          '${n.toString().padLeft(2, '0')} Scorecard - ${r.date} - ${r.place} - ${r.type} - ${r.results.where((x) => x == TargetResult.hitFirst || x == TargetResult.hitSecond).length} of 25';
      final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
      File('${dir.path}/$safe.pdf').writeAsBytesSync(pdf.data(r));
      await tester.runAsync(() async {
        File('${dir.path}/$safe.png').writeAsBytesSync(await png.data(r));
      });
    }
    expect(n, greaterThan(0));
  });

  for (final t in _targets) {
    for (final b in Brightness.values) {
      final tag = '${t.folder} ${b.name}';

      testWidgets('$tag: sign in, create account, forgot password', skip: skip != null, (tester) async {
        final app = await a7App();
        await _show(tester, app, t, b, gate: true);
        await _capture(tester, t, b, '01 Sign in');
        await _tap(tester, 'signin.forgot');
        await _capture(tester, t, b, '02 Forgot password', scroll: false);
        await _show(tester, await a7App(), t, b, gate: true);
        await _tap(tester, 'signin.create');
        await _capture(tester, t, b, '03 Create account');
      });

      testWidgets('$tag: profile after sign-in', skip: skip != null, (tester) async {
        await _show(tester, await _demo(profileFirst: true), t, b, gate: true);
        await _capture(tester, t, b, '04 Profile');
      });

      testWidgets('$tag: home', skip: skip != null, (tester) async {
        await _show(tester, await _demo(), t, b, section: AppSection.home);
        await _capture(tester, t, b, '05 Home');
        final more = find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.text('More'));
        if (more.evaluate().isNotEmpty) {
          await tester.tap(more);
          await _settle(tester);
          await _capture(tester, t, b, '06 More menu', scroll: false);
        }
      });

      testWidgets('$tag: home with a coach request', skip: skip != null, (tester) async {
        await _show(tester, await _demo(coachRequest: true), t, b, section: AppSection.home, gate: true);
        await _capture(tester, t, b, '07 Home - coach request', scroll: false);
      });

      testWidgets('$tag: record', skip: skip != null, (tester) async {
        final app = await _demo();
        await _show(tester, app, t, b, section: AppSection.record);
        await _capture(tester, t, b, '08 Record - completed round');

        // a new round: the range data form
        await app.record.newRound();
        await _settle(tester);
        await _capture(tester, t, b, '09 Record - new round setup');

        // range data filled, recording, part way through the round
        await app.record.updateSetup(
          (r) => r
            ..place = DemoMode.ranges.first
            ..field = 2,
        );
        await app.record.start();
        await _settle(tester);
        await _capture(tester, t, b, '10 Record - target 1');
        final results = [
          TargetResult.hitFirst,
          TargetResult.hitFirst,
          TargetResult.hitSecond,
          TargetResult.hitFirst,
          TargetResult.lost,
          TargetResult.hitFirst,
          TargetResult.hitFirst,
          TargetResult.hitFirst,
          TargetResult.hitSecond,
          TargetResult.hitFirst,
          TargetResult.hitFirst,
        ];
        const dirs = [Direction.right, Direction.straight, Direction.left];
        for (var i = 0; i < results.length; i++) {
          await app.record.record(direction: dirs[i % 3], result: results[i]);
          await tester.pump();
        }
        await _settle(tester);
        await _capture(tester, t, b, '11 Record - mid round');
      });

      testWidgets('$tag: record finals', skip: skip != null, (tester) async {
        final app = await _demo();
        await app.finals.begin(Round.create(now: demoNow), now: demoNow);
        await _show(tester, app, t, b, section: AppSection.record);
        await app.finals.update(
          (f) => f
            ..place = 'Kongunadu Rifle Club, Coimbatore'
            ..field = 2,
        );
        await app.finals.start();
        for (var i = 0; i < 8; i++) {
          await app.finals.record(hit: i != 4);
        }
        await _settle(tester);
        await _capture(tester, t, b, '12 Record - final');
      });

      testWidgets('$tag: timer', skip: skip != null, (tester) async {
        await _show(tester, await _demo(), t, b, section: AppSection.timer);
        await _capture(tester, t, b, '13 Timer');
      });

      testWidgets('$tag: rounds, a round, sharing', skip: skip != null, (tester) async {
        await _show(tester, await _demo(), t, b, section: AppSection.rounds);
        await _capture(tester, t, b, '14 Rounds');
        await openRow(tester, 'demo13');
        await _settle(tester);
        await _capture(tester, t, b, '15 Round - scorecard');
        if (control('share.round').evaluate().isNotEmpty) {
          await _tap(tester, 'share.round');
          await _capture(tester, t, b, '16 Round - share', scroll: false);
        }
      });

      testWidgets('$tag: finals in rounds', skip: skip != null, (tester) async {
        await _show(tester, await _demo(), t, b, section: AppSection.rounds);
        await pick(tester, 'rounds.filter.type', 'Finals');
        await _settle(tester);
        await _capture(tester, t, b, '17 Rounds - finals');
        await tapInList(tester, 'rounds.final.demo-final-5');
        await _settle(tester);
        await _capture(tester, t, b, '18 Final - detail');
        await _back(tester);
      });

      testWidgets('$tag: analysis', skip: skip != null, (tester) async {
        await _show(tester, await _demo(), t, b, section: AppSection.analysis);
        await _capture(tester, t, b, '19 Analysis');
        await _tap(tester, 'analysis.tables');
        await _capture(tester, t, b, '20 Analysis - tables');
        await _tap(tester, 'analysis.kind.AnalysisKind.finals');
        await _capture(tester, t, b, '21 Analysis - finals');
      });

      testWidgets('$tag: schemes', skip: skip != null, (tester) async {
        await _show(tester, await _demo(), t, b, section: AppSection.schemes);
        await _capture(tester, t, b, '22 Schemes');
      });

      testWidgets('$tag: settings', skip: skip != null, (tester) async {
        await _show(tester, await _demo(), t, b, section: AppSection.settings);
        await _capture(tester, t, b, '23 Settings');
      });
    }
  }
}
