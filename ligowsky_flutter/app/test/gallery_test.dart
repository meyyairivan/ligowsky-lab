// The gallery at the gate's sizes: light and dark at 360, 700 and 1200 dp wide, and at 200 % text. Every section is
// scrolled into view; a layout overflow anywhere fails the test.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/gallery_main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

Future<void> _loadFonts() async {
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

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(GalleryApp(themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light));
  await tester.pumpAndSettle();
}

/// Scrolls every list to its end in steps, so every lazily built section is laid out once.
Future<void> _scrollThrough(WidgetTester tester) async {
  final lists = find.byType(ListView).evaluate().length;
  for (var i = 0; i < lists; i++) {
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: find.byType(ListView).at(i), matching: find.byType(Scrollable)).first,
        )
        .position;
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo(math.min(position.pixels + 400, position.maxScrollExtent));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  }
}

void main() {
  setUpAll(_loadFonts);

  final expected = <double, (Breakpoint, String, int)>{
    360.0: (Breakpoint.phone, 'one column', 1),
    700.0: (Breakpoint.tabletSmall, 'one column', 1),
    1200.0: (Breakpoint.tabletLarge, 'master and detail', 2),
  };

  for (final brightness in Brightness.values) {
    for (final MapEntry(key: width, value: (breakpoint, split, lists)) in expected.entries) {
      testWidgets('${brightness.name} ${width.round()} dp: ${breakpoint.name}, $split, no overflow', (tester) async {
        await _pump(tester, width: width, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.byType(ListView), findsNWidgets(lists));
        expect(BW.of(tester.element(find.byType(ListView).first)).paper, BW.forBrightness(brightness).paper);
        await _scrollThrough(tester);
        expect(find.text(breakpoint.name), findsOneWidget);
        expect(find.text(split), findsOneWidget);
        expect(find.text('${width.round()} dp'), findsOneWidget);
      });
    }

    testWidgets('${brightness.name} 360 dp at 200 % text: no overflow', (tester) async {
      await _pump(tester, width: 360, brightness: brightness, textScale: 2);
      expect(tester.takeException(), isNull);
      await _scrollThrough(tester);
      expect(find.text('200 %'), findsOneWidget);
    });
  }

  testWidgets('1200 dp at 200 % text: no overflow in the split', (tester) async {
    await _pump(tester, width: 1200, textScale: 2);
    await _scrollThrough(tester);
  });

  testWidgets('every component of the design system is on the gallery', (tester) async {
    await _pump(tester, width: 700);
    final seen = <Type>{};
    void collect() => seen.addAll(tester.allWidgets.map((w) => w.runtimeType));
    collect();
    final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo(math.min(position.pixels + 400, position.maxScrollExtent));
      await tester.pump();
      collect();
    }
    expect(
      seen,
      containsAll(
        <Type>[
          BWInkPanel,
          BWSectionLabel,
          BWKPITile,
          BWPill,
          BWStatusDot,
          BWTableHeader,
          BWTableRow,
          BWTableCell,
          BWCard,
          BWCardTitle,
          BWField,
          BWLabel,
          BWDisplayText,
          BWFixedText,
          BWPrimaryButton,
          BWSecondaryButton,
          BWDestructiveButton,
          BWIconButton,
          BWBottomNav<Object>,
          BreakpointReader,
          AdaptiveSplit,
        ].where((t) => t != BWBottomNav<Object>),
      ),
    );
    expect(seen.any((t) => '$t'.startsWith('BWBottomNav')), isTrue);
  });

  testWidgets('phone: the bottom nav selects, More opens its menu, buttons count taps', (tester) async {
    await _pump(tester, width: 360);
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Schemes'));
    await tester.pumpAndSettle();
    expect(find.text('Schemes'), findsOneWidget);
    expect(find.text('More'), findsNothing);

    await tester.scrollUntilVisible(find.text('Share round'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share round'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Taps: 1'), 100, scrollable: find.byType(Scrollable).first);
    expect(find.text('Taps: 1'), findsOneWidget);
    await tester.pumpAndSettle();
  });
}
