// Port of Packages/TrapCore/Sources/TrapCore/RoundRules.swift.

import 'dart:math';

import 'direction.dart';
import 'round.dart';
import 'shared.dart';

/// Per-direction counts for a station.
final class DirectionCounts {
  /// Counts, all 0 unless given.
  DirectionCounts({this.right = 0, this.straight = 0, this.left = 0});

  /// Targets to the right.
  int right;

  /// Straight targets.
  int straight;

  /// Targets to the left.
  int left;

  /// The count of direction [d].
  int operator [](Direction d) => switch (d) {
    Direction.right => right,
    Direction.straight => straight,
    Direction.left => left,
  };

  /// Sets the count of direction [d].
  void operator []=(Direction d, int value) {
    switch (d) {
      case Direction.right:
        right = value;
      case Direction.straight:
        straight = value;
      case Direction.left:
        left = value;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is DirectionCounts && other.right == right && other.straight == straight && other.left == left;

  @override
  int get hashCode => Object.hash(right, straight, left);
}

/// Hit/lost counts of a round.
final class ResultCounts {
  /// Counts, all 0 unless given.
  ResultCounts({this.hitFirst = 0, this.hitSecond = 0, this.lost = 0});

  /// Hits with the first shot.
  int hitFirst;

  /// Hits with the second shot.
  int hitSecond;

  /// Lost targets.
  int lost;

  /// Hits with either shot.
  int get hits => hitFirst + hitSecond;

  @override
  bool operator ==(Object other) =>
      other is ResultCounts && other.hitFirst == hitFirst && other.hitSecond == hitSecond && other.lost == lost;

  @override
  int get hashCode => Object.hash(hitFirst, hitSecond, lost);
}

/// Chance of each direction at a target.
final class DirectionOdds {
  /// Odds, all 0 unless given.
  DirectionOdds({this.right = 0, this.straight = 0, this.left = 0});

  /// Chance of a target to the right, 0...1.
  double right;

  /// Chance of a straight target, 0...1.
  double straight;

  /// Chance of a target to the left, 0...1.
  double left;

  /// The chance of direction [d].
  double operator [](Direction d) => switch (d) {
    Direction.right => right,
    Direction.straight => straight,
    Direction.left => left,
  };

  @override
  bool operator ==(Object other) =>
      other is DirectionOdds && other.right == right && other.straight == straight && other.left == left;

  @override
  int get hashCode => Object.hash(right, straight, left);
}

/// One target of a [Prediction].
final class PredictionItem {
  /// A predicted target.
  const PredictionItem({required this.index, required this.station, required this.odds, required this.exact});

  /// Target index, 0...24.
  final int index;

  /// Station number, 1...5.
  final int station;

  /// Chance of each direction.
  final DirectionOdds odds;

  /// Set when one direction is certain.
  final Direction? exact;
}

/// A predicted direction for an unrecorded target.
final class Prediction {
  /// A prediction.
  const Prediction({required this.recordedDirections, required this.ready, required this.items});

  /// Directions recorded so far.
  final int recordedDirections;

  /// False until [RoundRules.predictionFrom] directions are recorded.
  final bool ready;

  /// The open targets, in target order.
  final List<PredictionItem> items;
}

/// The station rule of Olympic Trap and everything derived from it.
/// Each station gets exactly 2 right, 1 straight and 2 left over the 25 targets.
extension RoundRules on Round {
  /// Predictions start after this many directions are recorded (Swift: `Round.predictionFrom`).
  static const predictionFrom = 15;

  /// Hits.
  int get score {
    var n = 0;
    for (final r in results) {
      if (r?.isHit ?? false) n += 1;
    }
    return n;
  }

  /// Hits with the first shot, hits with the second, and lost targets.
  ResultCounts get counts {
    final c = ResultCounts();
    for (final r in results) {
      switch (r) {
        case TargetResult.hitFirst:
          c.hitFirst += 1;
        case TargetResult.hitSecond:
          c.hitSecond += 1;
        case TargetResult.lost:
          c.lost += 1;
        case null:
          break;
      }
    }
    return c;
  }

  /// Targets with a result.
  int get recorded => results.where((r) => r != null).length;

  /// Targets with a direction.
  int get directionsRecorded => directions.where((d) => d != null).length;

  /// Anything entered at all (direction, result or a time).
  bool get hasData {
    for (var i = 0; i < Round.targetCount; i++) {
      if (directions[i] != null || results[i] != null || firstShot[i] != null || secondShot[i] != null) return true;
    }
    return false;
  }

  /// Nothing entered for any target, not even a NO TARGET: a round that was opened and left. Range data may be
  /// filled in.
  bool get isBlank => !hasData && noTarget.every((n) => n <= 0);

  /// True while target [i] lacks a direction or a result.
  bool isIncomplete(int i) => directions[i] == null || results[i] == null;

  /// The next incomplete target after [from], wrapping round; [from] itself when none is left.
  int nextIncomplete(int from) {
    for (var k = 1; k <= Round.targetCount; k++) {
      final j = (from + k) % Round.targetCount;
      if (isIncomplete(j)) return j;
    }
    return from;
  }

  /// The first incomplete target, 0 when the round is complete.
  int get firstIncomplete {
    for (var i = 0; i < Round.targetCount; i++) {
      if (isIncomplete(i)) return i;
    }
    return 0;
  }

  /// Directions already recorded at station index [s] (0...4), ignoring target [skipping].
  DirectionCounts stationCounts(int s, {int? skipping}) {
    final c = DirectionCounts();
    for (var i = 0; i < Round.targetCount; i++) {
      if (i == skipping || stationIndex(i) != s) continue;
      final d = directions[i];
      if (d != null) c[d] += 1;
    }
    return c;
  }

  /// True when station index [s] already has more of a direction than the rule allows.
  bool stationOver(int s) {
    final c = stationCounts(s);
    return c.right > Direction.right.quota || c.straight > Direction.straight.quota || c.left > Direction.left.quota;
  }

  /// True when recording [d] at target [i] would exceed the station's quota for that direction.
  bool isFull(int i, Direction d) => stationCounts(stationIndex(i), skipping: i)[d] >= d.quota;

  /// Chance of each direction at target [i]: what its station still owes, shared over the open slots.
  DirectionOdds directionOdds(int i) {
    final used = stationCounts(stationIndex(i), skipping: i);
    final rem = DirectionCounts();
    var sum = 0;
    for (final d in Direction.values) {
      rem[d] = max(0, d.quota - used[d]);
      sum += rem[d];
    }
    return DirectionOdds(
      right: sum > 0 ? rem.right / sum : 0,
      straight: sum > 0 ? rem.straight / sum : 0,
      left: sum > 0 ? rem.left / sum : 0,
    );
  }

  /// Predicted directions of the targets not yet recorded, once enough directions are known.
  Prediction prediction() {
    final have = directionsRecorded;
    if (have < predictionFrom) return Prediction(recordedDirections: have, ready: false, items: const []);
    final items = <PredictionItem>[];
    for (var s = 0; s < Round.stationCount; s++) {
      final used = stationCounts(s);
      final open = [
        for (var i = 0; i < Round.targetCount; i++)
          if (stationIndex(i) == s && directions[i] == null) i,
      ];
      if (open.isEmpty || stationOver(s)) continue;
      for (final i in open) {
        final p = DirectionOdds();
        Direction? exact;
        for (final d in Direction.displayOrder) {
          final v = (d.quota - used[d]) / open.length;
          switch (d) {
            case Direction.right:
              p.right = v;
            case Direction.straight:
              p.straight = v;
            case Direction.left:
              p.left = v;
          }
          if (v >= 0.999) exact = d;
        }
        items.add(PredictionItem(index: i, station: s + 1, odds: p, exact: exact));
      }
    }
    return Prediction(recordedDirections: have, ready: true, items: stableSorted(items, (a, b) => a.index < b.index));
  }
}

/// Colour grade of a probability: 0 none, 1 under 30 %, 2 under 50 %, 3 under 75 %, 4 otherwise.
abstract final class Grade {
  /// The grade of probability [p].
  static int of(double p) => p <= 0
      ? 0
      : p < 0.3
      ? 1
      : p < 0.5
      ? 2
      : p < 0.75
      ? 3
      : 4;
}
