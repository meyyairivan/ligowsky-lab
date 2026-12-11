// Port of Packages/TrapCore/Sources/TrapCore/ResultTiming.swift.

import 'dart:math';

import 'direction.dart';
import 'round.dart';

/// A closed range of doubles, `lower...upper` (Swift's `ClosedRange<Double>`).
final class ClosedRange {
  /// The range from [lower] to [upper], both included.
  const ClosedRange(this.lower, this.upper);

  /// The smallest value.
  final double lower;

  /// The largest value.
  final double upper;

  @override
  bool operator ==(Object other) => other is ClosedRange && other.lower == lower && other.upper == upper;

  @override
  int get hashCode => Object.hash(lower, upper);

  @override
  String toString() => '$lower...$upper';
}

/// Average, fastest and slowest shot times of one result (1st barrel, 2nd barrel or lost), for the scorecard and
/// the analysis. Only targets with that result and a recorded time count.
final class ResultTiming {
  /// The timing of one result.
  const ResultTiming({
    required this.count,
    required this.firstShot,
    required this.secondShot,
    this.firstRange,
    this.secondRange,
    this.afterHitShots = 0,
    this.afterHit,
  });

  /// Average 1st and 2nd shot times of every target with [result] across [rounds] (all recorded times, no
  /// outlier filter, so the scorecard and the analysis agree). 2nd shots after a 1st-barrel hit are left out
  /// of the 2nd-shot average and reported as [afterHitShots]/[afterHit] instead.
  factory ResultTiming.of(List<Round> rounds, {required TargetResult result}) {
    var count = 0;
    final first = <double>[], second = <double>[], extra = <double>[];
    for (final r in rounds) {
      for (var i = 0; i < Round.targetCount; i++) {
        if (r.results[i] != result) continue;
        count += 1;
        final t = r.firstShot[i], t2 = r.countedSecondShot(i), t3 = r.afterHitSecondShot(i);
        if (t != null) first.add(t);
        if (t2 != null) second.add(t2);
        if (t3 != null) extra.add(t3);
      }
    }
    return ResultTiming(
      count: count,
      firstShot: mean(first),
      secondShot: mean(second),
      firstRange: range(first),
      secondRange: range(second),
      afterHitShots: extra.length,
      afterHit: mean(extra),
    );
  }

  /// Targets with this result.
  final int count;

  /// Mean call-to-first-shot time in seconds, null when none of these targets has one.
  final double? firstShot;

  /// Mean call-to-second-shot time in seconds, null when none of these targets has one.
  final double? secondShot;

  /// Fastest and slowest 1st shot, null when none of these targets has one.
  final ClosedRange? firstRange;

  /// Fastest and slowest 2nd shot, null when none of these targets has one.
  final ClosedRange? secondRange;

  /// 2nd shots fired after a 1st-barrel hit (only on the 1st-barrel row): kept out of [secondShot], counted here.
  final int afterHitShots;

  /// Mean of those 2nd shots after a hit, null when there are none.
  final double? afterHit;

  /// Mean of [v], null when empty.
  static double? mean(List<double> v) => v.isEmpty ? null : v.fold<double>(0, (a, b) => a + b) / v.length;

  /// Fastest and slowest of [v], null when empty.
  static ClosedRange? range(List<double> v) => v.isEmpty ? null : ClosedRange(v.reduce(min), v.reduce(max));

  @override
  bool operator ==(Object other) =>
      other is ResultTiming &&
      other.count == count &&
      other.firstShot == firstShot &&
      other.secondShot == secondShot &&
      other.firstRange == firstRange &&
      other.secondRange == secondRange &&
      other.afterHitShots == afterHitShots &&
      other.afterHit == afterHit;

  @override
  int get hashCode => Object.hash(count, firstShot, secondShot, firstRange, secondRange, afterHitShots, afterHit);
}

/// One result's average shot times, a row of the Analysis report's timing by result.
final class ResultTimingRow {
  /// A row.
  const ResultTimingRow({required this.result, required this.timing});

  /// The result the row is about.
  final TargetResult result;

  /// Its shot times.
  final ResultTiming timing;

  @override
  bool operator ==(Object other) => other is ResultTimingRow && other.result == result && other.timing == timing;

  @override
  int get hashCode => Object.hash(result, timing);
}

/// Shot times of a round as averages and splits count them.
extension RoundTiming on Round {
  /// The 2nd shot of target [i] as it counts in averages and splits: null after a 1st-barrel hit, where a 2nd
  /// shot is a habit (the target was already broken), not a second-barrel time.
  double? countedSecondShot(int i) => results[i] == TargetResult.hitFirst ? null : secondShot[i];

  /// A 2nd shot fired after a 1st-barrel hit, null otherwise.
  double? afterHitSecondShot(int i) => results[i] == TargetResult.hitFirst ? secondShot[i] : null;

  /// Average shot times of this round's targets with [result].
  ResultTiming timing(TargetResult result) => ResultTiming.of([this], result: result);
}
