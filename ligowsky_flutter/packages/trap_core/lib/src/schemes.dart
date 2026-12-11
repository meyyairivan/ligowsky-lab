// Port of Packages/TrapCore/Sources/TrapCore/Schemes.swift.

import 'direction.dart';

/// One trap machine of an ISSF Olympic Trap scheme.
final class TrapMachine {
  /// A machine of a scheme table.
  const TrapMachine({
    required this.number,
    required this.side,
    required this.angle,
    required this.signedAngle,
    required this.height,
    required this.label,
  });

  /// 1...15, machine number across the trench.
  final int number;

  /// "R", "L" or "C" (centre, angle 0).
  final String side;

  /// Unsigned horizontal angle in degrees.
  final int angle;

  /// Signed angle: right positive, left negative.
  final int signedAngle;

  /// Height at 10 m, metres.
  final double height;

  /// Scheme table label, e.g. "45R", "0", "10L".
  final String label;

  @override
  bool operator ==(Object other) =>
      other is TrapMachine &&
      other.number == number &&
      other.side == side &&
      other.angle == angle &&
      other.signedAngle == signedAngle &&
      other.height == height &&
      other.label == label;

  @override
  int get hashCode => Object.hash(number, side, angle, signedAngle, height, label);
}

/// The ten ISSF Olympic Trap schemes, exactly as the web app's SCHEME_SRC table.
abstract final class Schemes {
  /// First scheme number.
  static const first = 1;

  /// Last scheme number.
  static const last = 10;

  /// The scheme numbers, 1 to 10.
  static final List<int> numbers = [for (var n = first; n <= last; n++) n];

  /// The scheme a new round starts with.
  static const defaultScheme = 2;

  static const Map<int, String> _source = {
    1: '30R 2.5,10R 1.5,30L 3|40R 1.7,5L 2,45L 2|45R 2,10L 3,45L 2.8|45R 2.3,10R 1.8,40L 1.6|30R 2,5L 1.5,35L 3',
    2: '45R 2.3,10R 1.5,20L 2|45R 1.5,0 2,45L 2.8|25R 2,0 3,45L 1.5|35R 2.2,10R 2.4,40L 1.5|30R 2.8,10L 1.5,45L 2',
    3: '45R 2.5,0 1.6,20L 3|35R 2.9,5L 1.8,45L 2|35R 2.5,10L 3,40L 3|40R 2,5L 2.5,30L 3|30R 2,0 1.8,30L 2.2',
    4: '30R 1.5,0 3,20L 3|30R 2,10L 1.5,45L 2.2|25R 3,5L 1.5,15L 1.8|40R 2.8,5L 1.5,35L 2.2|15R 3,10R 3,40L 1.7',
    5: '20R 1.8,0 3,25L 2.6|35R 3,0 1.6,35L 3|35R 2.3,5L 1.8,35L 2.3|40R 3,0 2.3,40L 2|25R 1.8,5L 2.5,45L 1.6',
    6: '45R 1.9,0 2.8,30L 3|40R 1.5,0 1.6,40L 2|35R 2,0 3,45L 2|45R 2.3,5R 2,40L 3|25R 2.4,0 1.75,35L 1.8',
    7: '40R 3,0 1.5,35L 1.5|45R 2,5R 2.2,45L 3|40R 1.5,5R 1.9,25L 2.6|20R 1.8,0 3,30L 3|35R 2.5,0 3,40L 2.2',
    8: '40R 3,5L 3,15L 2.2|30R 2,5L 2,35L 1.8|40R 2,5R 1.5,35L 2.5|45R 1.5,5R 2,25L 3|15R 1.5,0 1.5,45L 1.6',
    9: '30R 1.6,0 1.5,15L 2|20R 2.4,5L 3,35L 2|45R 2,5L 1.5,35L 1.5|45R 1.6,0 2.8,45L 2|25R 3,5R 1.5,20L 3',
    10: '45R 2.25,0 1.75,25L 2|35R 1.8,0 3,40L 2.25|40R 3,5R 1.8,45L 3|45R 2,10L 2.5,35L 1.5|15R 1.8,10R 2,45L 1.5',
  };

  /// 15 machines per scheme, machine 1 first.
  static final Map<int, List<TrapMachine>> table = _buildTable();

  static Map<int, List<TrapMachine>> _buildTable() {
    final out = <int, List<TrapMachine>>{};
    for (final MapEntry(key: k, value: text) in _source.entries) {
      final list = <TrapMachine>[];
      for (final group in text.split('|')) {
        for (final item in group.split(',')) {
          final parts = item.trim().split(' ');
          final d = parts[0], h = double.tryParse(parts[1]) ?? 0;
          final n = list.length + 1;
          if (d == '0') {
            list.add(TrapMachine(number: n, side: 'C', angle: 0, signedAngle: 0, height: h, label: '0'));
          } else {
            final side = d.substring(d.length - 1), a = int.tryParse(d.substring(0, d.length - 1)) ?? 0;
            list.add(
              TrapMachine(number: n, side: side, angle: a, signedAngle: side == 'R' ? a : -a, height: h, label: d),
            );
          }
        }
      }
      out[k] = List.unmodifiable(list);
    }
    return Map.unmodifiable(out);
  }

  /// True when [scheme] is one of the ten.
  static bool isValid(int scheme) => table.containsKey(scheme);

  /// The machine that throws [direction] from [station] (1...5) in [scheme].
  static TrapMachine? machine({required int scheme, required int station, required Direction direction}) {
    final list = table[scheme];
    if (list == null || station < 1 || station > 5) return null;
    return list[3 * (station - 1) + direction.machineOffset];
  }
}
