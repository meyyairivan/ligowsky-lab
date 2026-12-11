import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'bw_color.dart';
import 'bw_metrics.dart';

/// Width classes for phone, 8" tablet and 10"+ tablet, in dp of the window (not the screen: split-screen and
/// free-form windows change the window). Pure, so layouts are testable. The twin of `Breakpoint` in Swift.
enum Breakpoint implements Comparable<Breakpoint> {
  /// Under 600 dp.
  phone,

  /// 600 to 1099 dp.
  tabletSmall,

  /// 1100 dp and wider.
  tabletLarge;

  /// The class of a window [width].
  factory Breakpoint.forWidth(double width) =>
      width >= 1100 ? Breakpoint.tabletLarge : (width >= 600 ? Breakpoint.tabletSmall : Breakpoint.phone);

  /// Master-detail instead of a single column.
  bool get isSplit => this != Breakpoint.phone;

  /// Width share of the master column: 40 % on a small tablet, 35 % on a large one.
  double get masterFraction => this == Breakpoint.tabletLarge ? 0.35 : 0.40;

  /// Persistent sidebar width in wide layouts; 0 means use the bottom nav.
  double get sidebarWidth => switch (this) {
    Breakpoint.phone => 0,
    Breakpoint.tabletSmall => 180,
    Breakpoint.tabletLarge => 220,
  };

  /// The minimum tap target. Swift uses 44 pt on phones and 48 pt on tablets; Android asks for 48 dp everywhere.
  double get minTouchTarget => BWMetrics.minTapTarget;

  /// Columns for KPI tiles.
  int get tileColumns => switch (this) {
    Breakpoint.phone => 2,
    Breakpoint.tabletSmall => 3,
    Breakpoint.tabletLarge => 4,
  };

  @override
  int compareTo(Breakpoint other) => index.compareTo(other.index);

  /// The breakpoint published by the nearest [BreakpointReader]; [phone] without one.
  static Breakpoint of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BreakpointScope>()?.breakpoint ?? Breakpoint.phone;
}

class _BreakpointScope extends InheritedWidget {
  const _BreakpointScope({required this.breakpoint, required super.child});
  final Breakpoint breakpoint;

  @override
  bool updateShouldNotify(_BreakpointScope oldWidget) => breakpoint != oldWidget.breakpoint;
}

/// Measures the window and publishes [Breakpoint.of] to everything below. Apply once at the root.
class BreakpointReader extends StatelessWidget {
  /// Creates the reader.
  const BreakpointReader({super.key, required this.child});

  /// The app below.
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _BreakpointScope(breakpoint: Breakpoint.forWidth(constraints.maxWidth), child: child),
  );
}

class _SplitScope extends InheritedWidget {
  const _SplitScope({required this.active, required super.child});
  final bool active;

  @override
  bool updateShouldNotify(_SplitScope oldWidget) => active != oldWidget.active;
}

/// Master-detail on tablets, master only on phones (the caller pushes the detail with navigation there).
///
/// The breakpoint describes the window, but the split lives in whatever space it is given: beside a sidebar that is
/// the window minus the sidebar. It splits only when the master column would be at least as wide as the narrowest
/// phone layout; otherwise it shows the master alone, as on a phone. Children read [AdaptiveSplit.activeOf].
class AdaptiveSplit extends StatelessWidget {
  /// Creates the split.
  const AdaptiveSplit({super.key, required this.master, required this.detail});

  /// The list side.
  final Widget master;

  /// The detail side, shown only when the split is active.
  final Widget detail;

  /// The narrowest master column that still splits: every master screen is laid out for it.
  static const double minMasterWidth = 375;

  /// Whether a split of [width] dp shows master and detail side by side.
  static bool splits({required double width, required Breakpoint breakpoint}) =>
      breakpoint.isSplit && width * breakpoint.masterFraction >= minMasterWidth;

  /// True below an [AdaptiveSplit] that shows master and detail side by side; false when it shows the master alone
  /// and the detail has to be pushed with navigation.
  static bool activeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SplitScope>()?.active ?? false;

  @override
  Widget build(BuildContext context) {
    final breakpoint = Breakpoint.of(context);
    if (!breakpoint.isSplit) return master;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (!splits(width: width, breakpoint: breakpoint)) return _SplitScope(active: false, child: master);
        return _SplitScope(
          active: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: (width * breakpoint.masterFraction).roundToDouble(), child: master),
              ColoredBox(
                color: BW.of(context).border,
                child: const SizedBox(width: BWMetrics.hairline),
              ),
              Expanded(child: detail),
            ],
          ),
        );
      },
    );
  }
}

/// Hardware keyboard shortcuts (a Bluetooth keyboard at the range, and the desktop app later). The twin of `BWKeys`;
/// where Swift uses Command, these use Control.
abstract final class BWKeys {
  /// Start or stop the timer.
  static const SingleActivator start = SingleActivator(LogicalKeyboardKey.space);

  /// Direction left.
  static const SingleActivator left = SingleActivator(LogicalKeyboardKey.digit1);

  /// Direction straight.
  static const SingleActivator straight = SingleActivator(LogicalKeyboardKey.digit2);

  /// Direction right.
  static const SingleActivator right = SingleActivator(LogicalKeyboardKey.digit3);

  /// Hit with the first shot.
  static const SingleActivator hitFirst = SingleActivator(LogicalKeyboardKey.keyG);

  /// Hit with the second shot.
  static const SingleActivator hitSecond = SingleActivator(LogicalKeyboardKey.keyY);

  /// Lost.
  static const SingleActivator lost = SingleActivator(LogicalKeyboardKey.keyR);

  /// NO TARGET.
  static const SingleActivator noTarget = SingleActivator(LogicalKeyboardKey.keyN);

  /// Undo.
  static const SingleActivator undo = SingleActivator(LogicalKeyboardKey.keyZ, control: true);

  /// Previous target.
  static const SingleActivator previous = SingleActivator(LogicalKeyboardKey.arrowLeft);

  /// Next target.
  static const SingleActivator next = SingleActivator(LogicalKeyboardKey.arrowRight);

  /// Save.
  static const SingleActivator save = SingleActivator(LogicalKeyboardKey.keyS, control: true);

  /// Share.
  static const SingleActivator share = SingleActivator(LogicalKeyboardKey.keyE, control: true);
}
