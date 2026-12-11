// Twins of Packages/TrapApp/Tests/TrapAppTests/WhatsNewTests.swift: the test names are the Swift ones
// (gate_test.dart), the sentence above each says what it shows.
//
// Phase P2 (ADR-022): "What's new". The text is built into the app; the page opens once after a version change and
// never on a fresh install; Settings → About opens it at any time; Erase all data does not bring it back; nothing is
// asked and nothing reaches the network.
//
// The "Get news by email" row is not built: the address of the signup form is not decided (ADR-022). The last test
// keeps that true until the row arrives with its own tests.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/screens/whats_new_screen.dart';
import 'package:ligowsky/whats_new.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_platform/trap_platform.dart';

import 'a7_screens_test.dart' show CountingWeather, a7App, checkTargetsAndLabels;
import 'library_test.dart' show manyRounds;
import 'support/pump.dart';

/// The store of an install that last ran an earlier version.
MemoryKeyValueStore _updated() => MemoryKeyValueStore({AppState.whatsNewSeenKey: '0.9.0'});

void main() {
  setUpAll(loadFonts);

  group('the text', () {
    // The newest entry is the running version, so a version cannot ship without its text.
    test('testNewestEntryIsTheRunningVersion', () {
      expect(WhatsNew.entries.first.version, AppInfo.version);
    });

    // Every version is there once, newest first, each with a few short changes.
    test('testEveryVersionOnceNewestFirst', () {
      final versions = [for (final e in WhatsNew.entries) e.version];
      expect(versions.toSet(), hasLength(versions.length));
      List<int> parts(String v) => [for (final p in v.split('.')) int.parse(p)];
      int compare(String a, String b) {
        final x = parts(a), y = parts(b);
        for (var i = 0; i < 3; i++) {
          if (x[i] != y[i]) return x[i].compareTo(y[i]);
        }
        return 0;
      }

      for (var i = 1; i < versions.length; i++) {
        expect(compare(versions[i - 1], versions[i]), greaterThan(0), reason: 'newest first');
      }
      for (final e in WhatsNew.entries) {
        expect(RegExp(r'^\d+\.\d+\.\d+$').hasMatch(e.version), isTrue, reason: e.version);
        expect(e.changes, isNotEmpty, reason: e.version);
        expect(e.changes.length, lessThanOrEqualTo(8), reason: 'a short list');
        for (final c in e.changes) {
          expect(c.trim(), c);
          expect(c.length, inInclusiveRange(10, 120), reason: c);
          expect(c, isNot(contains('http')), reason: 'the text names no address');
        }
      }
    });

    // The rule: a fresh install keeps the version, the same version does nothing, another one shows.
    test('testLaunchRule', () {
      expect(WhatsNew.atLaunch(seen: null, current: '1.0.0'), WhatsNewLaunch.keepVersion);
      expect(WhatsNew.atLaunch(seen: '1.0.0', current: '1.0.0'), WhatsNewLaunch.nothing);
      expect(WhatsNew.atLaunch(seen: '0.9.0', current: '1.0.0'), WhatsNewLaunch.show);
      expect(
        WhatsNew.atLaunch(seen: '1.1.0', current: '1.0.0'),
        WhatsNewLaunch.show,
        reason: 'a downgrade too',
      );
    });
  });

  group('a fresh install', () {
    for (final MapEntry(key: name, value: size) in const {
      'phone 360 x 800': Size(360, 800),
      'tablet 1100 x 800': Size(1100, 800),
    }.entries) {
      group(name, () {
        // Opens on Home without the page; the version is kept silently.
        testWidgets('testFreshInstallShowsNothing', (tester) async {
          final defaults = MemoryKeyValueStore();
          final app = await a7App(defaults: defaults);
          expect(app.whatsNewPending, isFalse);
          expect(defaults.string(AppState.whatsNewSeenKey), AppInfo.version);
          await pumpApp(tester, app, size: size);
          expect(find.byType(WhatsNewScreen), findsNothing);
          expect(find.byType(AlertDialog), findsNothing, reason: 'nothing is asked');
          expect(find.text('HOME'), findsWidgets);
          expect(control('home.start'), findsOneWidget);
        });
      });
    }

    // The next launch of the same version shows nothing either.
    test('testSameVersionShowsNothing', () async {
      final defaults = MemoryKeyValueStore();
      await a7App(defaults: defaults);
      final again = await a7App(defaults: defaults);
      expect(again.whatsNewPending, isFalse);
    });

    // An install with rounds and settings but no kept version is not told anything.
    test('testInstallWithoutKeptVersionIsNotTold', () async {
      final defaults = MemoryKeyValueStore();
      await (AppSettings()..profile.name = 'Sm Yugan').save(defaults);
      final app = await a7App(defaults: defaults, rounds: manyRounds(3));
      expect(app.whatsNewPending, isFalse);
      expect(defaults.string(AppState.whatsNewSeenKey), AppInfo.version);
    });
  });

  group('after a version change', () {
    // The page opens over Home once, the version is kept, and it does not open again.
    testWidgets('testShownOnceAfterUpdate', (tester) async {
      final defaults = _updated();
      final weather = CountingWeather();
      final app = await a7App(defaults: defaults, weather: weather, rounds: manyRounds(2));
      expect(app.whatsNewPending, isTrue);
      expect(defaults.string(AppState.whatsNewSeenKey), '0.9.0', reason: 'kept when the page is shown, not before');

      await pumpApp(tester, app);
      expect(find.byType(WhatsNewScreen), findsOneWidget);
      expect(find.text("WHAT'S NEW"), findsOneWidget);
      expect(find.text('VERSION ${AppInfo.version}'), findsOneWidget);
      for (final change in WhatsNew.entries.first.changes) {
        expect(find.text(change), findsOneWidget, reason: change);
      }
      expect(find.byType(AlertDialog), findsNothing, reason: 'nothing is asked');
      expect(weather.calls, 0, reason: 'no network call');
      expect(defaults.string(AppState.whatsNewSeenKey), AppInfo.version);
      expect(app.whatsNewPending, isFalse);

      await tapControl(tester, 'whatsNew.done');
      await tester.pumpAndSettle();
      expect(find.byType(WhatsNewScreen), findsNothing);
      expect(find.text('HOME'), findsWidgets);
      expect(control('home.start'), findsOneWidget);

      // the same model drawn again, and the next launch on the same store
      await pumpApp(tester, app);
      expect(find.byType(WhatsNewScreen), findsNothing);
      final next = await a7App(defaults: defaults);
      expect(next.whatsNewPending, isFalse);
      await pumpApp(tester, next);
      expect(find.byType(WhatsNewScreen), findsNothing);
      expect(weather.calls, 0);
    });

    // The system back button closes it; the app closed while it shows does not bring it back.
    testWidgets('testClosedWhileShownDoesNotReturn', (tester) async {
      final defaults = _updated();
      final app = await a7App(defaults: defaults);
      await pumpApp(tester, app);
      expect(find.byType(WhatsNewScreen), findsOneWidget);
      // closed here without Continue: the next launch reads the store
      expect((await a7App(defaults: defaults)).whatsNewPending, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(WhatsNewScreen), findsNothing);
      expect(find.text('HOME'), findsWidgets);
    });

    // It opens over the place the shooter left, which is there when it closes.
    testWidgets('testOpensOverThePlaceLeft', (tester) async {
      final app = await a7App(defaults: _updated());
      await pumpApp(tester, app, section: AppSection.rounds);
      expect(find.byType(WhatsNewScreen), findsOneWidget);
      await tapControl(tester, 'whatsNew.done');
      await tester.pumpAndSettle();
      expect(find.text('ROUNDS'), findsWidgets);
    });
  });

  group('Settings → About → What\'s new', () {
    // Opens the page at any time and comes back to Settings; the kept version does not change.
    testWidgets('testSettingsOpensTheText', (tester) async {
      final defaults = MemoryKeyValueStore();
      final app = await a7App(defaults: defaults);
      await pumpApp(tester, app, size: const Size(390, 6000), section: AppSection.settings);
      expect(find.byType(WhatsNewScreen), findsNothing);
      for (var i = 0; i < 2; i++) {
        await tapControl(tester, 'settings.whatsNew');
        await tester.pumpAndSettle();
        expect(find.byType(WhatsNewScreen), findsOneWidget);
        expect(find.text('VERSION ${AppInfo.version}'), findsOneWidget);
        await tapControl(tester, 'whatsNew.done');
        await tester.pumpAndSettle();
        expect(find.byType(WhatsNewScreen), findsNothing);
        expect(find.text('SETTINGS'), findsWidgets);
      }
      expect(defaults.string(AppState.whatsNewSeenKey), AppInfo.version);
    });

    // Several versions are drawn newest first, each in its card.
    testWidgets('testVersionsDrawnNewestFirst', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: bwThemeData(Brightness.light),
          builder: (context, child) => BreakpointReader(child: child!),
          home: const WhatsNewScreen(
            entries: [
              WhatsNewEntry('1.1.0', ['A change of the later version.']),
              WhatsNewEntry('1.0.0', ['A change of the first version.']),
            ],
          ),
        ),
      );
      final later = tester.getTopLeft(control('whatsNew.version.1.1.0')).dy;
      final first = tester.getTopLeft(control('whatsNew.version.1.0.0')).dy;
      expect(later, lessThan(first));
      expect(tester.takeException(), isNull);
    });
  });

  group('layout: the page at phone and tablet sizes, light and dark, 100 and 200 %', () {
    const sizes = {
      'phone 360 x 800': Size(360, 800),
      'phone 320 x 568': Size(320, 568),
      'phone landscape 800 x 360': Size(800, 360),
      'tablet 600 x 960': Size(600, 960),
      'tablet 1100 x 800': Size(1100, 800),
    };
    for (final MapEntry(key: name, value: size) in sizes.entries) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 2.0]) {
          group('$name, ${dark ? 'dark' : 'light'}, ${(scale * 100).round()} %', () {
            // No overflow, labels, targets.
            testWidgets('testLayoutAtEverySize', (tester) async {
              final handle = tester.ensureSemantics();
              final app = await a7App(defaults: _updated());
              await pumpApp(
                tester,
                app,
                size: size,
                brightness: dark ? Brightness.dark : Brightness.light,
                textScale: scale,
                reduceMotion: true,
              );
              expect(find.byType(WhatsNewScreen), findsOneWidget);
              expect(tester.takeException(), isNull, reason: 'no overflow');
              checkTargetsAndLabels(tester, "$name What's new");
              // the heading is a header for the screen reader, and Continue is a button with its label
              expect(tester.getSemantics(find.text("WHAT'S NEW")).getSemanticsData().flagsCollection.isHeader, isTrue);
              expect(find.bySemanticsLabel('Continue'), findsOneWidget);
              final done = tester.getSize(control('whatsNew.done'));
              expect(done.height, greaterThanOrEqualTo(48));
              // every line of the text can be reached by scrolling
              await tester.ensureVisible(control('whatsNew.done'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              await tapControl(tester, 'whatsNew.done');
              await tester.pumpAndSettle();
              expect(find.byType(WhatsNewScreen), findsNothing);
              handle.dispose();
            });
          });
        }
      }
    }
  });

  group('Erase all data', () {
    // Does not bring the page back: the kept version is not data.
    testWidgets('testEraseDoesNotBringItBack', (tester) async {
      final shareFolder = Directory.systemTemp.createTempSync('p2-share-');
      addTearDown(() => shareFolder.deleteSync(recursive: true));
      final defaults = _updated();
      final app = await a7App(
        defaults: defaults,
        rounds: manyRounds(3),
        sharing: RecordingFileSharing(shareFolder),
        settings: AppSettings()..profile.name = 'Sm Yugan',
      );
      await pumpApp(tester, app, size: const Size(390, 6000), section: AppSection.settings);
      await tapControl(tester, 'whatsNew.done');
      await tester.pumpAndSettle();

      await tapControl(tester, 'settings.erase');
      await tester.pumpAndSettle();
      await tester.tap(control('settings.confirm.Erase all data'));
      await tester.pumpAndSettle();
      expect(await app.repository.count(), 0);
      expect(app.shooterName, '');
      expect(find.text('HOME'), findsWidgets);
      expect(find.byType(WhatsNewScreen), findsNothing);
      expect(app.whatsNewPending, isFalse);
      expect(defaults.string(AppState.whatsNewSeenKey), AppInfo.version);

      // the launch after the erase
      final next = await a7App(defaults: defaults);
      expect(next.whatsNewPending, isFalse);
      await pumpApp(tester, next);
      expect(find.byType(WhatsNewScreen), findsNothing);
    });

    // On a fresh install too.
    test('testEraseOnAFreshInstall', () async {
      final defaults = MemoryKeyValueStore();
      final app = await a7App(defaults: defaults);
      expect(await app.eraseAllData(), isNull);
      expect(defaults.string(AppState.whatsNewSeenKey), AppInfo.version);
      expect((await a7App(defaults: defaults)).whatsNewPending, isFalse);
    });
  });

  group('"Get news by email" is not built (ADR-022: the address of the form is not decided)', () {
    // Settings → About has no such row, and the app opens no web address.
    testWidgets('testNoNewsLink', (tester) async {
      final app = await a7App();
      await pumpApp(tester, app, size: const Size(390, 6000), section: AppSection.settings);
      expect(find.textContaining('news by email'), findsNothing);
      expect(control('settings.news'), findsNothing);
      final platform = File('lib/platform.dart');
      final sources = [
        File('lib/screens/settings_screen.dart'),
        File('lib/screens/whats_new_screen.dart'),
        File('lib/whats_new.dart'),
        if (platform.existsSync()) platform,
        File('android/app/src/main/kotlin/com/arthagnanam/ligowsky/MainActivity.kt'),
      ];
      for (final f in sources) {
        final code = f.readAsStringSync();
        expect(code, isNot(contains('ACTION_VIEW')), reason: f.path);
        expect(code, isNot(contains('openUrl')), reason: f.path);
      }
    });
  });
}
