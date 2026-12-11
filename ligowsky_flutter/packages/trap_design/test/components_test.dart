import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

import 'support/fonts.dart';

Widget _host(Widget child, {Brightness brightness = Brightness.light, double width = 360}) => MaterialApp(
  theme: bwThemeData(brightness),
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

void main() {
  setUpAll(loadDesignFonts);

  group('theme', () {
    testWidgets('bwThemeData carries the palette of its brightness', (tester) async {
      for (final brightness in Brightness.values) {
        late BW bw;
        late ThemeData theme;
        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) {
                bw = BW.of(context);
                theme = Theme.of(context);
                return const SizedBox();
              },
            ),
            brightness: brightness,
          ),
        );
        await tester.pumpAndSettle(); // the theme change animates
        expect(bw.paper, BW.forBrightness(brightness).paper);
        expect(bw.success.foreground, BW.forBrightness(brightness).success.foreground);
        expect(theme.scaffoldBackgroundColor, bw.surface);
        expect(theme.brightness, brightness);
      }
    });

    testWidgets('without the extension BW.of follows the theme brightness', (tester) async {
      late BW bw;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: Builder(
            builder: (context) {
              bw = BW.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(bw, same(BW.dark));
    });

    test('lerp ends at the two palettes', () {
      expect(BW.light.lerp(BW.dark, 0).paper, BW.light.paper);
      expect(BW.light.lerp(BW.dark, 1).paper, BW.dark.paper);
      expect(BW.light.lerp(BW.dark, 1).success.foreground, BW.dark.success.foreground);
      expect(BW.light.lerp(null, 0.5), same(BW.light));
    });

    test('shadows double the Swift radius for Flutter and tint it', () {
      final shadow = BWShadow.card.boxShadows.single;
      expect(shadow.blurRadius, 16); // CSS `0 8px 16px`
      expect(shadow.offset, const Offset(0, 8));
      expect(shadow.color, BWMetrics.shadowTint.withValues(alpha: 0.20));
      expect(BWShadow.none.boxShadows, isEmpty);
    });

    test('weights above 600 fall back to SemiBold, below 500 to Regular', () {
      expect(BWFont.inter(BWTextSize.body, FontWeight.w900).fontWeight, FontWeight.w600);
      expect(BWFont.inter(BWTextSize.body, FontWeight.w300).fontWeight, FontWeight.w400);
      expect(BWFont.display().fontSize, 25); // title2 20 × 1.25
      expect(BWFont.readout().fontSize, 80); // 64 × 1.25
    });
  });

  group('buttons', () {
    testWidgets('every button has a 48 dp tap target; the drawn sizes are the tokens', (tester) async {
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BWPrimaryButton(label: 'Start shot timer', onPressed: () {}),
              BWSecondaryButton(label: 'Share round', onPressed: () {}),
              BWDestructiveButton(label: 'NO TARGET', onPressed: () {}),
              BWIconButton(icon: Icons.chevron_left, semanticLabel: 'Previous target', onPressed: () {}),
            ],
          ),
        ),
      );
      for (final element in find.byType(BWPressable).evaluate()) {
        final size = element.size!;
        expect(size.height, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '${element.widget}');
        expect(size.width, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '${element.widget}');
      }
      Size drawn(Type button) =>
          tester.getSize(find.descendant(of: find.byType(button), matching: find.byType(AnimatedContainer)));
      expect(drawn(BWPrimaryButton).height, BWMetrics.controlHeight);
      expect(drawn(BWPrimaryButton).width, 360);
      expect(drawn(BWSecondaryButton).height, BWMetrics.actionHeight);
      expect(drawn(BWDestructiveButton).height, BWMetrics.actionHeight);
      expect(drawn(BWIconButton), const Size.square(BWMetrics.iconButton));
    });

    testWidgets('tap, Enter and Space call onPressed; a disabled button does nothing', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BWPrimaryButton(label: 'Go', onPressed: () => taps++),
              const BWPrimaryButton(label: 'Off', onPressed: null),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Go'));
      expect(taps, 1);
      await tester.tap(find.text('Off'));
      expect(taps, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(taps, 3);
      await tester.pumpAndSettle();
    });

    testWidgets('semantics: a button with its label, enabled or not', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BWSecondaryButton(label: 'Share round', onPressed: () {}),
              const BWDestructiveButton(label: 'Delete', onPressed: null),
              BWIconButton(icon: Icons.chevron_left, semanticLabel: 'Previous target', onPressed: () {}),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Share round')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Delete')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Previous target')),
        isSemantics(isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    for (final reduced in [false, true]) {
      testWidgets('pressed: ${reduced ? 'no shrink under reduced motion' : 'shrinks to 0.98'}, fades to 0.9', (
        tester,
      ) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: _host(BWPrimaryButton(label: 'Go', onPressed: () {})),
          ),
        );
        final gesture = await tester.startGesture(tester.getCenter(find.text('Go')));
        await tester.pump();
        expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, reduced ? 1 : BWMotion.pressedScale);
        expect(tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, BWMotion.pressedOpacity);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
      });
    }
  });

  group('text scale', () {
    testWidgets('at 200 % buttons, chips, tiles, fields and the table lay out without overflow', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: _host(
            SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: BWMetrics.s2,
                children: [
                  BWPrimaryButton(label: 'Start shot timer', icon: Icons.play_arrow, onPressed: () {}),
                  BWSecondaryButton(label: 'Share this round with the coach', onPressed: () {}),
                  BWDestructiveButton(label: 'NO TARGET', onPressed: () {}),
                  const BWSectionLabel('Round 20261022-0930-MT', trailing: BWPill('Training', uppercase: true)),
                  const BWKPITile('1st shot', value: '0.684', unit: 's', sub: 'average of the round'),
                  const BWCard(child: BWField('Session id', value: '20261022-0930-MT', mono: true)),
                  const BWTableHeader(['#', 'Stn', 'Dir', 'Result', '1st s', '2nd s', 'Break']),
                  BWTableRow(
                    index: 0,
                    cells: [
                      for (final cell in ['25', '5', 'L', 'G', '0.684', '1.020', '32.4 m'])
                        BWTableCell(child: Text(cell)),
                    ],
                  ),
                ],
              ),
            ),
            width: 328, // a 360 dp phone minus the gutters
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // the button grows with its label instead of clipping it
      expect(tester.getSize(find.byType(BWPrimaryButton)).height, greaterThan(BWMetrics.controlHeight));
    });

    testWidgets('fixed text ignores the text scale', (tester) async {
      Future<double> height(double scale) async {
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: _host(BWFixedText('0.000', style: BWFont.readout())),
          ),
        );
        return tester.getSize(find.text('0.000')).height;
      }

      expect(await height(2), await height(1));
    });
  });

  group('section label', () {
    Future<void> pump(WidgetTester tester, {required double width, bool centered = true}) => tester.pumpWidget(
      _host(
        BWSectionLabel('Conditions', centered: centered, trailing: const BWPill('Weather')),
        width: width,
      ),
    );

    testWidgets('title on the centre line with the control on the right edge while both fit', (tester) async {
      await pump(tester, width: 320);
      final label = tester.getRect(find.text('CONDITIONS'));
      final control = tester.getRect(find.byType(BWPill));
      final whole = tester.getRect(find.byType(BWSectionLabel));
      expect(label.center.dx, closeTo(whole.center.dx, 0.5));
      expect(control.right, whole.right);
      expect(control.center.dy, closeTo(label.center.dy, 0.5));
    });

    testWidgets('left-aligned when asked', (tester) async {
      await pump(tester, width: 320, centered: false);
      expect(tester.getRect(find.text('CONDITIONS')).left, tester.getRect(find.byType(BWSectionLabel)).left);
    });

    testWidgets('the control drops below the title when they do not fit', (tester) async {
      await pump(tester, width: 150);
      expect(tester.getRect(find.byType(BWPill)).top, greaterThan(tester.getRect(find.text('CONDITIONS')).bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('it is a header for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, width: 320);
      expect(tester.getSemantics(find.text('CONDITIONS')), isSemantics(isHeader: true));
      handle.dispose();
    });
  });

  group('bottom nav', () {
    const items = [
      BWNavItem('home', title: 'Home', icon: Icons.home),
      BWNavItem('record', title: 'Record', icon: Icons.edit_note),
      BWNavItem('timer', title: 'Timer', icon: Icons.timer),
      BWNavItem('rounds', title: 'Rounds', icon: Icons.list_alt),
    ];
    const more = [
      BWNavItem('analysis', title: 'Analysis', icon: Icons.bar_chart),
      BWNavItem('settings', title: 'Settings', icon: Icons.settings),
    ];

    Widget nav(ValueNotifier<String> selection) => _host(
      ValueListenableBuilder(
        valueListenable: selection,
        builder: (context, value, _) =>
            BWBottomNav<String>(items: items, more: more, selection: value, onSelect: (id) => selection.value = id),
      ),
    );

    testWidgets('tapping an item selects it; the selected one is marked for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      final selection = ValueNotifier('home');
      await tester.pumpWidget(nav(selection));
      expect(tester.getSemantics(find.bySemanticsLabel('Home')), isSemantics(isButton: true, isSelected: true));
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect(selection.value, 'record');
      expect(tester.getSemantics(find.bySemanticsLabel('Record')), isSemantics(isButton: true, isSelected: true));
      expect(find.bySemanticsIdentifier('nav.record'), findsOneWidget);
      expect(find.bySemanticsIdentifier('nav.more'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('More opens a menu; the slot takes the open item\'s title', (tester) async {
      final selection = ValueNotifier('home');
      await tester.pumpWidget(nav(selection));
      expect(find.text('Analysis'), findsNothing);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Analysis'));
      await tester.pumpAndSettle();
      expect(selection.value, 'analysis');
      expect(find.text('More'), findsNothing);
      expect(find.text('Analysis'), findsOneWidget);
    });

    testWidgets('every slot is at least 48 dp; labels stop growing at 130 % text', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: nav(ValueNotifier('home')),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final element in find.byType(BWPressable).evaluate()) {
        expect(element.size!.height, greaterThanOrEqualTo(BWBottomNav.itemHeight));
        expect(element.size!.width, greaterThanOrEqualTo(BWMetrics.minTapTarget));
      }
      final scaler = MediaQuery.textScalerOf(tester.element(find.text('Home')));
      expect(scaler.scale(10), BWBottomNav.maxTextScale * 10);
    });
  });

  group('ink panel and table', () {
    testWidgets('the panel is black with white text in both themes', (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(_host(const BWInkPanel(child: Text('0.000')), brightness: brightness));
        final style = DefaultTextStyle.of(tester.element(find.text('0.000'))).style;
        expect(style.color, BW.onPanel);
      }
    });

    testWidgets('rows are zebra; fixed-width columns keep their width', (tester) async {
      await tester.pumpWidget(
        _host(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BWTableHeader(['#', 'Result'], maxWidths: [40]),
              BWTableRow(
                index: 0,
                cells: [
                  BWTableCell(maxWidth: 40, child: Text('1')),
                  BWTableCell(child: Text('G')),
                ],
              ),
              BWTableRow(
                index: 1,
                cells: [
                  BWTableCell(maxWidth: 40, child: Text('2')),
                  BWTableCell(child: Text('R')),
                ],
              ),
            ],
          ),
        ),
      );
      Color? fill(int row) =>
          (tester
                      .widget<Container>(
                        find.descendant(of: find.byType(BWTableRow).at(row), matching: find.byType(Container)),
                      )
                      .decoration!
                  as BoxDecoration)
              .color;
      expect(fill(0), BW.light.paper);
      expect(fill(1), BW.light.surfaceAlt);
      expect(tester.getTopLeft(find.text('G')).dx, tester.getTopLeft(find.text('RESULT')).dx);
    });
  });
}
