// Port of Packages/TrapCore/Sources/TrapCore/Direction.swift.

/// Where the clay went: right, straight or left of the station.
/// Raw values match the web app's round document ("R", "S", "L"; "-" means not recorded).
enum Direction {
  /// To the right.
  right('R', 'Right', '↗', 0, 2),

  /// Straight ahead.
  straight('S', 'Straight', '↑', 1, 1),

  /// To the left.
  left('L', 'Left', '↖', 2, 2);

  const Direction(this.rawValue, this.displayName, this.arrow, this.machineOffset, this.quota);

  /// The code in the round document: "R", "S" or "L".
  final String rawValue;

  /// "Right", "Straight" or "Left".
  final String displayName;

  /// The arrow drawn for this direction.
  final String arrow;

  /// Machine offset inside a station's group of three: right 0, straight 1, left 2.
  final int machineOffset;

  /// Quota per station over 25 targets: 2 right, 1 straight, 2 left.
  final int quota;

  /// The direction with code [raw], or null ("-" and anything else).
  static Direction? fromRaw(String raw) => switch (raw) {
    'R' => right,
    'S' => straight,
    'L' => left,
    _ => null,
  };

  /// Entry order used by the web app for odds and prediction text: left, straight, right.
  static const List<Direction> displayOrder = [left, straight, right];
}

/// Result of a target. Raw values match the round document ("G", "Y", "R").
enum TargetResult {
  /// Hit with the first shot.
  hitFirst('G'),

  /// Hit with the second shot.
  hitSecond('Y'),

  /// Lost.
  lost('R');

  const TargetResult(this.rawValue);

  /// The code in the round document: "G", "Y" or "R".
  final String rawValue;

  /// True for a hit with either shot.
  bool get isHit => this != lost;

  /// The result with code [raw], or null ("-" and anything else).
  static TargetResult? fromRaw(String raw) => switch (raw) {
    'G' => hitFirst,
    'Y' => hitSecond,
    'R' => lost,
    _ => null,
  };
}
