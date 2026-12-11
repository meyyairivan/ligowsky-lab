import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_design/trap_design.dart';

void main() {
  test('width classes: phone under 600, small tablet 600 to 1099, large tablet from 1100', () {
    expect(Breakpoint.forWidth(0), Breakpoint.phone);
    expect(Breakpoint.forWidth(360), Breakpoint.phone);
    expect(Breakpoint.forWidth(599.9), Breakpoint.phone);
    expect(Breakpoint.forWidth(600), Breakpoint.tabletSmall);
    expect(Breakpoint.forWidth(700), Breakpoint.tabletSmall);
    expect(Breakpoint.forWidth(1099.9), Breakpoint.tabletSmall);
    expect(Breakpoint.forWidth(1100), Breakpoint.tabletLarge);
    expect(Breakpoint.forWidth(1200), Breakpoint.tabletLarge);
    expect(Breakpoint.phone.compareTo(Breakpoint.tabletLarge), lessThan(0));
  });

  test('layout values per class', () {
    expect([for (final b in Breakpoint.values) b.isSplit], [false, true, true]);
    expect([for (final b in Breakpoint.values) b.masterFraction], [0.40, 0.40, 0.35]);
    expect([for (final b in Breakpoint.values) b.sidebarWidth], [0, 180, 220]);
    expect([for (final b in Breakpoint.values) b.tileColumns], [2, 3, 4]);
    // Android: 48 dp everywhere (Swift: 44 pt on phones, 48 pt on tablets)
    expect([for (final b in Breakpoint.values) b.minTouchTarget], [48, 48, 48]);
  });

  // Port of TrapAppTests.testAdaptiveSplitNeedsAPhoneWidthMasterColumn. Widths are the detail column: window minus
  // sidebar (180 below 1100, 220 above).
  test('AdaptiveSplit needs a phone-width master column', () {
    bool splits(double width, double window) =>
        AdaptiveSplit.splits(width: width, breakpoint: Breakpoint.forWidth(window));
    expect(splits(744 - 180, 744), isFalse, reason: 'small tablet portrait');
    expect(splits(1032 - 180, 1032), isFalse, reason: '13-inch portrait');
    expect(splits(1376 - 220, 1376), isTrue, reason: '13-inch landscape');
    expect(splits(393, 393), isFalse, reason: 'phone');
  });

  Future<bool?> pumpSplit(WidgetTester tester, double width) async {
    bool? active;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: BreakpointReader(
          child: AdaptiveSplit(
            master: Builder(
              builder: (context) {
                active = AdaptiveSplit.activeOf(context);
                return const Text('master');
              },
            ),
            detail: const Text('detail'),
          ),
        ),
      ),
    );
    return active;
  }

  testWidgets('phone shows the master alone', (tester) async {
    expect(await pumpSplit(tester, 360), isFalse);
    expect(find.text('detail'), findsNothing);
  });

  testWidgets('a 700 dp window is a small tablet but too narrow to split', (tester) async {
    expect(await pumpSplit(tester, 700), isFalse);
    expect(find.text('detail'), findsNothing);
  });

  testWidgets('a 1200 dp window splits 35 / 65', (tester) async {
    expect(await pumpSplit(tester, 1200), isTrue);
    expect(find.text('detail'), findsOneWidget);
    expect(tester.getTopLeft(find.text('detail')).dx, 420 + BWMetrics.hairline);
  });
}
