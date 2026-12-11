// The opening animation in the app (ADR-029): the shipped entry point plays it over the shell, the shell is built and
// loaded under it, it plays once per process and never in the tests or in demo mode unless asked for. The animation
// itself is tested in packages/trap_design/test/logo_mark_test.dart. Swift twin: docs/android/mac-notes.md item 28.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_platform/trap_platform.dart';

import 'a7_screens_test.dart' show a7App;
import 'support/pump.dart';
import 'support/reports.dart';

Finder get _overlay => find.byKey(const ValueKey('logoIntro'));

void main() {
  setUpAll(loadFonts);

  test('the shipped entry point plays it; demo mode only when asked', () {
    expect(File('lib/main.dart').readAsStringSync(), contains('intro: true'));
    expect(File('lib/demo_main.dart').readAsStringSync(), contains("intro: const bool.fromEnvironment('INTRO')"));
  });

  test("Android's launch screen is the app's surface, light or dark, so it flows into the animation", () {
    const res = 'android/app/src/main/res';
    final colours = File('$res/values/colors.xml').readAsStringSync();
    final hex = RegExp(r'<color name="launch_background">#([0-9A-Fa-f]{6})</color>').firstMatch(colours)!.group(1)!;
    final surface = LogoIntro.launchGround.toARGB32() & 0xFFFFFF;
    expect(int.parse(hex, radix: 16), surface);
    for (final file in ['drawable/launch_background.xml', 'drawable-v21/launch_background.xml']) {
      expect(File('$res/$file').readAsStringSync(), contains('@color/launch_background'), reason: file);
    }
    // Android 12 and later: the app's own night mode picks the ground, and that mode is the Dark theme setting
    final darkHex = RegExp(r'<color name="launch_background_dark">#([0-9A-Fa-f]{6})</color>')
        .firstMatch(colours)!
        .group(1)!;
    expect(int.parse(darkHex, radix: 16), LogoIntro.launchGroundDark.toARGB32() & 0xFFFFFF);
    for (final (folder, colour) in [
      ('values-v31', 'launch_background'),
      ('values-night-v31', 'launch_background_dark'),
    ]) {
      expect(
        File('$res/$folder/styles.xml').readAsStringSync(),
        contains('<item name="android:windowSplashScreenBackground">@color/$colour</item>'),
        reason: folder,
      );
    }
    // on black the icon's dark grey crosshair would be lost: the dark launch screen has its own icon
    expect(
      File('$res/values-night-v31/styles.xml').readAsStringSync(),
      contains('<item name="android:windowSplashScreenAnimatedIcon">@mipmap/ic_launch_dark</item>'),
    );
    final darkIcon = File('$res/mipmap-anydpi-v26/ic_launch_dark.xml').readAsStringSync();
    expect(darkIcon, contains('<background android:drawable="@color/launch_background_dark" />'));
    expect(darkIcon, contains('<foreground android:drawable="@mipmap/ic_launcher_foreground_dark" />'));
    // before Android 12 the phone's night mode would pick it: light there, always
    expect(File('$res/values-night/styles.xml').readAsStringSync(), isNot(contains('launch_background_dark')));
  });

  test('the launch screen follows the Dark theme setting, at launch and when it changes', () async {
    final launch = NoLaunchScreen(dark: true);
    final app = await AppModel.open(
      repository: InMemoryRoundRepository(),
      finalsStore: InMemoryFinalsStore(),
      timer: DemoTimer(),
      defaults: MemoryKeyValueStore(),
      screen: NoScreenAwake(),
      launchScreen: launch,
      haptics: NoHaptics(),
      sharing: RecordingFileSharing(),
      picker: ScriptedFilePicking(),
      reports: testReports(),
      authService: await DemoMode.inMemoryAuth(),
    );
    expect(app.launchWasDark, isTrue, reason: 'the animation opens on the ground the launch screen had');
    expect(launch.calls, [false], reason: 'the setting is off: the next launch screen is light');
    app.update((s) => s.darkTheme = true);
    app.update((s) => s.darkTheme = true); // nothing changed: no call
    expect(launch.calls, [false, true]);
    app.update((s) => s.darkTheme = false);
    expect(launch.calls, [false, true, false]);
  });

  testWidgets('off unless the root asks for it, so the other tests and screenshots are not covered', (tester) async {
    await pumpApp(tester, await a7App());
    expect(_overlay, findsNothing);
  });

  testWidgets('plays over Home, which is built under it, then leaves it; not again on return', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final app = await a7App();
    await tester.pumpWidget(TrapAppRoot(app: app, themeMode: ThemeMode.light, now: demoNow, intro: true));
    await tester.pump(); // the clock starts after the first frame
    expect(_overlay, findsOneWidget);
    expect(find.text('Home', skipOffstage: false), findsWidgets, reason: 'the shell is there from the first frame');
    for (final word in LogoIntro.words) {
      expect(find.descendant(of: _overlay, matching: find.text(word.toUpperCase())), findsOneWidget);
    }
    // above the pages there is no default text style: the caption must not get Flutter's yellow underline
    final caption = tester.widget<RichText>(
      find.descendant(of: find.byKey(const ValueKey('logoIntro')), matching: find.byType(RichText)).first,
    );
    expect(caption.text.style?.decoration, TextDecoration.none);

    // frame after frame: the overlay's clock moves at most 50 ms per frame (a long pump is a stalled frame)
    for (var ms = 0; ms < LogoIntroTimeline.full.inMilliseconds + 50; ms += 25) {
      await tester.pump(const Duration(milliseconds: 25));
    }
    await tester.pumpAndSettle();
    expect(_overlay, findsNothing);
    expect(find.text('PRECISION'), findsNothing, reason: 'the caption shows only in the animation');
    expect(find.text('INTELLIGENCE'), findsNothing);

    // to the background and back, in the order a phone reports it
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(_overlay, findsNothing);
  });
}
