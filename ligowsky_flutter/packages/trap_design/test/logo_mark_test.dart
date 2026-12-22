// The logo mark and the opening animation (ADR-029): the timeline, the painter, the overlay (skip, Reduce Motion,
// one haptic, one announcement, the caption on three lines when it does not fit).
//
//   LOGO_INTRO_DIR=<folder> flutter test test/logo_mark_test.dart     also writes frames of the animation as PNG

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

import 'support/fonts.dart';

const _child = Text('home underneath');

Widget _host({
  bool enabled = true,
  Brightness brightness = Brightness.light,
  bool launchDark = false,
  VoidCallback? onDone,
}) => MaterialApp(
  theme: bwThemeData(brightness),
  home: Scaffold(
    body: LogoIntro(
      enabled: enabled,
      name: 'LIGOWSKY LAB',
      launchDark: launchDark,
      onDone: onDone,
      child: const Center(child: _child),
    ),
  ),
);

Finder get _overlay => find.byKey(const ValueKey('logoIntro'));

void _setView(WidgetTester tester, {Size size = const Size(390, 844), double textScale = 1, bool reduce = false}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  if (reduce) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  }
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

List<String> _haptics(WidgetTester tester) {
  final calls = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments as String);
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return calls;
}

/// Lets [ms] of animation pass as a phone draws it, frame after frame: the overlay's clock moves at most 50 ms per
/// frame, so one long pump is a stalled frame, not time passing.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var left = ms; left > 0; left -= 25) {
    await tester.pump(Duration(milliseconds: left < 25 ? left : 25));
  }
}

void main() {
  setUpAll(loadDesignFonts);

  group('timeline', () {
    LogoIntroFrame at(int ms, {bool reduce = false}) =>
        LogoIntroTimeline.at(Duration(milliseconds: ms), reduceMotion: reduce);

    test('the shot plays in order: loop, flight, lock, hit, words, then the overlay leaves', () {
      final start = at(0);
      expect([start.loop, start.flight, start.crosshair, start.burst], [0, 0, 0, 0]);
      expect(start.words, [0, 0, 0]);
      expect(start.opacity, 1);

      expect(at(250).loop, lessThan(0.6));
      expect(at(500).loop, 1);
      expect(at(300).flight, 0);
      expect(at(400).flight, greaterThan(0));
      expect(at(750).flight, 1);
      expect(at(600).crosshair, 0);
      expect(at(850).crosshair, closeTo(1, 1e-9));

      // Precision with the lock, Performance with the hit, Intelligence last
      expect(at(850).words[0], 1);
      expect(at(850).words[1], 0);
      expect(at(1100).words[1], 1);
      expect(at(1100).words[2], 0);
      expect(at(1400).words, [1, 1, 1]);

      expect(at(849).burst, 0);
      expect(at(1000).burst, greaterThan(0));
      expect(at(1150).burst, 0, reason: 'the chips are gone');

      expect(at(1900).opacity, 1);
      expect(at(0).mark, 1);
      expect(at(2200).opacity, 0);
      expect(at(2200).scale, lessThan(1));
      expect(LogoIntroTimeline.length(reduceMotion: false), const Duration(milliseconds: 2200));
      expect(LogoIntroTimeline.hit, const Duration(milliseconds: 850));
    });

    test('Reduce Motion: the whole mark and caption fade in, stay and fade out, nothing moves', () {
      expect(LogoIntroTimeline.length(reduceMotion: true), const Duration(milliseconds: 1600));
      for (final ms in [0, 149, 300, 800, 1300, 1450, 1600]) {
        final f = at(ms, reduce: true);
        expect([f.loop, f.flight, f.crosshair, f.scale], [1, 1, 1, 1], reason: '$ms ms');
        expect(f.burst, 0);
        expect(f.words, [1, 1, 1]);
      }
      // the background covers the app from the start; the mark and caption fade in on it
      expect(at(0, reduce: true).opacity, 1);
      expect(at(0, reduce: true).mark, 0);
      expect(at(300, reduce: true).mark, 1);
      expect(at(1300, reduce: true).opacity, 1);
      expect(at(1600, reduce: true).opacity, 0);
    });
  });

  group('painter', () {
    testWidgets('paints every moment of the shot, light and dark', (tester) async {
      for (final brightness in Brightness.values) {
        for (final ms in [0, 100, 300, 500, 700, 900, 1000, 1400, 2000, 2200]) {
          await tester.pumpWidget(
            Center(
              child: SizedBox(
                width: 390,
                height: 390 / LogoMarkPainter.aspectRatio,
                child: CustomPaint(
                  painter: LogoMarkPainter(
                    frame: LogoIntroTimeline.at(Duration(milliseconds: ms), reduceMotion: false),
                    dark: brightness == Brightness.dark,
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: '$brightness $ms ms');
        }
      }
    });
  });

  group('overlay', () {
    testWidgets('covers the screen while the shell is built under it, then leaves after 2.2 s', (tester) async {
      _setView(tester);
      _haptics(tester);
      var done = 0;
      await tester.pumpWidget(_host(onDone: () => done++));
      await tester.pump(); // the clock starts after the first frame
      expect(_overlay, findsOneWidget);
      expect(find.text('home underneath'), findsOneWidget, reason: 'the app is built from the first frame');
      expect(find.text('PRECISION'), findsOneWidget);

      await _run(tester, 2100);
      expect(_overlay, findsOneWidget);
      await _run(tester, 149);
      await tester.pump();
      expect(_overlay, findsNothing);
      expect(done, 1);
      expect(find.text('PRECISION'), findsNothing, reason: 'the caption shows only in the animation');
    });

    testWidgets('a slow first frame does not use up the animation', (tester) async {
      _setView(tester);
      _haptics(tester);
      await tester.pumpWidget(_host());
      // the first frame after the build takes 3 s, as a cold debug start or a slow phone can
      await tester.pump(const Duration(seconds: 3));
      expect(_overlay, findsOneWidget);
      await _run(tester, 1000);
      expect(_overlay, findsOneWidget, reason: 'the clock started when the first frame was shown');
      await _run(tester, 1300);
      await tester.pump();
      expect(_overlay, findsNothing);
    });

    testWidgets('a stalled frame pauses the shot instead of skipping it', (tester) async {
      _setView(tester);
      _haptics(tester);
      await tester.pumpWidget(_host());
      await tester.pump(); // the clock starts after the first frame
      // the app loads under the overlay: three frames, a second apart
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      final painter = tester.widget<CustomPaint>(
        find.descendant(of: _overlay, matching: find.byType(CustomPaint)).first,
      );
      final frame = (painter.painter! as LogoMarkPainter).frame;
      expect(frame.loop, lessThan(1), reason: 'the loop is still drawing in');
      expect(frame.flight, 0, reason: 'the clay has not left');
      await _run(tester, 2000);
      expect(_overlay, findsOneWidget, reason: 'three stalled frames used part of the shot time');
      await _run(tester, 100);
      await tester.pump();
      expect(_overlay, findsNothing);
    });

    testWidgets('the background starts on the launch grey and reaches the theme in 0.25 s', (tester) async {
      Color ground() =>
          tester.widget<ColoredBox>(find.descendant(of: _overlay, matching: find.byType(ColoredBox)).first).color;
      for (final reduce in [false, true]) {
        _setView(tester, reduce: reduce);
        _haptics(tester);
        await tester.pumpWidget(
          KeyedSubtree(
            key: UniqueKey(),
            child: _host(brightness: Brightness.dark),
          ),
        );
        await tester.pump(); // the clock starts after the first frame
        expect(ground(), LogoIntro.launchGround, reason: 'reduce $reduce');
        await _run(tester, 125);
        expect(ground(), isNot(LogoIntro.launchGround));
        expect(ground(), isNot(BW.forBrightness(Brightness.dark).surface), reason: 'fades, does not jump');
        await _run(tester, 149);
        expect(ground(), BW.forBrightness(Brightness.dark).surface);
        await _run(tester, 3000);
      }
      // a dark launch screen (Android 12 and later with the Dark theme on): the dark theme never changes colour
      _setView(tester);
      await tester.pumpWidget(
        KeyedSubtree(
          key: UniqueKey(),
          child: _host(brightness: Brightness.dark, launchDark: true),
        ),
      );
      await tester.pump();
      expect(LogoIntro.launchGroundDark, BW.forBrightness(Brightness.dark).surface);
      expect(ground(), LogoIntro.launchGroundDark);
      await _run(tester, 125);
      expect(ground(), LogoIntro.launchGroundDark);
      await _run(tester, 3000);
      // the light theme's background is the launch grey: nothing changes
      _setView(tester);
      await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: _host()));
      await tester.pump();
      expect(ground(), BW.forBrightness(Brightness.light).surface);
      await _run(tester, 3000);
    });

    testWidgets('the mark fills a phone and grows with a tablet, between 460 and 720', (tester) async {
      // the same numbers as the Swift test testMarkWidthFollowsTheScreen
      expect(LogoIntro.markWidth(const Size(390, 844)), 460);
      expect(LogoIntro.markWidth(const Size(744, 1133)), 460);
      expect(LogoIntro.markWidth(const Size(834, 1210)), closeTo(500.4, 0.01));
      expect(LogoIntro.markWidth(const Size(1032, 1376)), closeTo(619.2, 0.01));
      expect(LogoIntro.markWidth(const Size(1376, 1032)), closeTo(619.2, 0.01), reason: 'landscape alike');
      expect(LogoIntro.markWidth(const Size(1600, 2560)), 720);
      Future<double> drawn(Size size) async {
        _setView(tester, size: size);
        _haptics(tester);
        await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: _host()));
        await tester.pump(); // the clock starts after the first frame
        final width = tester.getSize(find.descendant(of: _overlay, matching: find.byType(CustomPaint)).first).width;
        await _run(tester, 3000);
        return width;
      }

      expect(await drawn(const Size(390, 844)), 390 - 2 * BWMetrics.gutter, reason: 'a phone: the whole width');
      expect(await drawn(const Size(1032, 1376)), closeTo(619.2, 0.01));
    });

    testWidgets('a tap skips it', (tester) async {
      _setView(tester);
      _haptics(tester);
      await tester.pumpWidget(_host());
      await tester.pump(); // the clock starts after the first frame
      await _run(tester, 300);
      await tester.tap(_overlay);
      await tester.pump();
      await tester.pump(BWMotion.standard.duration + const Duration(milliseconds: 20));
      await tester.pump();
      expect(_overlay, findsNothing);
      expect(find.text('home underneath'), findsOneWidget);
    });

    testWidgets('one light haptic at the hit; none with Reduce Motion', (tester) async {
      _setView(tester);
      final calls = _haptics(tester);
      await tester.pumpWidget(_host());
      await tester.pump(); // the clock starts after the first frame
      await _run(tester, 800);
      expect(calls, isEmpty);
      await _run(tester, 100);
      await _run(tester, 1500);
      expect(calls, ['HapticFeedbackType.lightImpact']);
    });

    testWidgets('Reduce Motion: 1.6 s and no haptic', (tester) async {
      _setView(tester, reduce: true);
      final calls = _haptics(tester);
      await tester.pumpWidget(_host());
      await tester.pump(); // the clock starts after the first frame
      await _run(tester, 1500);
      expect(_overlay, findsOneWidget);
      await _run(tester, 149);
      await tester.pump();
      expect(_overlay, findsNothing);
      expect(calls, isEmpty);
    });

    testWidgets('disabled: the child alone, at once', (tester) async {
      _setView(tester);
      await tester.pumpWidget(_host(enabled: false));
      await tester.pump(); // the clock starts after the first frame
      expect(_overlay, findsNothing);
      expect(find.text('home underneath'), findsOneWidget);
    });

    testWidgets('a screen reader hears the name and the caption once', (tester) async {
      _setView(tester);
      _haptics(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host());
      await tester.pump(); // the clock starts after the first frame
      expect(find.bySemanticsLabel('LIGOWSKY LAB. Precision, Performance, Intelligence.'), findsOneWidget);
      expect(LogoIntro.words, ['Precision', 'Performance', 'Intelligence']);
      await _run(tester, 3000);
      semantics.dispose();
    });

    testWidgets('the caption is one line on a phone and three at the largest text on a small one', (tester) async {
      Future<double> rows(Size size, double scale) async {
        _setView(tester, size: size, textScale: scale);
        _haptics(tester);
        await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: _host()));
        await tester.pump(); // the clock starts after the first frame
        await _run(tester, 1500);
        final ys = {
          for (final w in ['PRECISION', 'PERFORMANCE', 'INTELLIGENCE']) tester.getTopLeft(find.text(w)).dy.round(),
        };
        for (final w in ['PRECISION', 'PERFORMANCE', 'INTELLIGENCE']) {
          final box = tester.getRect(find.text(w));
          expect(box.left, greaterThanOrEqualTo(0), reason: '$w at $scale');
          expect(box.right, lessThanOrEqualTo(size.width), reason: '$w at $scale');
        }
        await _run(tester, 2000);
        return ys.length.toDouble();
      }

      expect(await rows(const Size(390, 844), 1), 1);
      expect(await rows(const Size(320, 640), 2), 3);
      expect(tester.takeException(), isNull);
    });
  });

  // Frames for a person to look at: LOGO_INTRO_DIR=<folder> flutter test test/logo_mark_test.dart
  final dir = Platform.environment['LOGO_INTRO_DIR'];
  group('frames', skip: dir == null ? 'set LOGO_INTRO_DIR to write the frames' : null, () {
    for (final brightness in Brightness.values) {
      testWidgets('writes the frames, ${brightness.name}', (tester) async {
        _setView(tester, size: const Size(390, 600));
        _haptics(tester);
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: _host(brightness: brightness),
          ),
        );
        await tester.pump(); // the clock starts after the first frame
        var last = 0;
        for (final ms in [0, 149, 300, 450, 600, 750, 850, 950, 1100, 1400, 2000, 2150]) {
          await _run(tester, ms - last);
          last = ms;
          await tester.runAsync(() async {
            final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image = await render.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$dir/intro-${brightness.name}-${ms.toString().padLeft(4, '0')}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(bytes!.buffer.asUint8List());
          });
        }
        await _run(tester, 1000);
      });
    }
  });
}
