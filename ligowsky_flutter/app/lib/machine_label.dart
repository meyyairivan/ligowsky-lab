// Port of Packages/TrapApp/Sources/TrapApp/MachineLabel.swift. Pure Dart.

import 'package:trap_core/trap_core.dart';

/// Angle and height of a trap machine as the Record screen's direction buttons show them.
///
/// Left and Right show the angle alone ("45° · 3.0 m"): the button already names the side. Straight names its side
/// because the middle machine is often a few degrees off centre ("5° R · 2.2 m"); a true centre machine is
/// "0° · 2.2 m". A Left or Right machine thrown to the other side (no ISSF scheme has one) would also name its side.
abstract final class MachineLabel {
  /// Second line of a direction button, e.g. "45° · 3.0 m", "5° R · 2.2 m", "0° · 1.75 m".
  static String button(TrapMachine m, {required Direction direction}) =>
      '${_angle(m, direction)} · ${height(m.height)} m';

  /// Screen reader text, e.g. "45 degrees, height 3.0 metres", "5 degrees right, height 2.2 metres".
  static String spoken(TrapMachine m, {required Direction direction}) {
    final side = _showsSide(m, direction) ? (m.side == 'R' ? ' right' : ' left') : '';
    return '${m.angle} degrees$side, height ${height(m.height)} metres';
  }

  static String _angle(TrapMachine m, Direction direction) =>
      _showsSide(m, direction) ? '${m.angle}° ${m.side}' : '${m.angle}°';

  static bool _showsSide(TrapMachine m, Direction direction) {
    if (m.side == 'C' || m.angle == 0) return false;
    return switch (direction) {
      Direction.straight => true,
      Direction.right => m.side != 'R',
      Direction.left => m.side != 'L',
    };
  }

  /// One decimal at least ("3.0", "2.2"); two when the scheme table has two ("1.75", "2.25").
  static String height(double h) {
    final tenths = (h * 10).roundToDouble();
    return (h * 10 - tenths).abs() < 0.001 ? h.toStringAsFixed(1) : h.toStringAsFixed(2);
  }
}
