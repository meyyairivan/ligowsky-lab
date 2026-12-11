// Port of Packages/TrapCore/Sources/TrapCore/TwelveSeconds.swift.

import 'direction.dart';
import 'round.dart';
import 'shared.dart';

/// One target on the 0 to 12 s line.
final class TwelveSecondsPoint {
  /// A target that called [call] s and shot [shot] s after the tap.
  const TwelveSecondsPoint({required this.call, required this.shot, required this.result});

  /// The call, seconds after the tap.
  final double call;

  /// The 1st shot, seconds after the tap (call + call-to-shot).
  final double shot;

  /// Its result.
  final TargetResult result;

  @override
  bool operator ==(Object other) =>
      other is TwelveSecondsPoint && other.call == call && other.shot == shot && other.result == result;

  @override
  int get hashCode => Object.hash(call, shot, result);

  @override
  String toString() => 'TwelveSecondsPoint(call: $call, shot: $shot, result: $result)';
}

/// The targets whose call fell in one second of the window.
final class TwelveSecondsBand {
  /// An empty band starting at second [from].
  TwelveSecondsBand(this.from);

  /// The second it starts at: 0 for "0 to 1 s".
  final int from;

  /// Hits with the 1st shot.
  int hitFirst = 0;

  /// Hits with the 2nd shot.
  int hitSecond = 0;

  /// Lost targets.
  int lost = 0;

  /// All targets of the band.
  int get targets => hitFirst + hitSecond + lost;

  /// Hits of the band.
  int get hits => hitFirst + hitSecond;

  /// 0...1, null when the band is empty.
  double? get hitRate => targets > 0 ? hits / targets : null;

  /// "4 to 5 s".
  String get label => '$from to ${from + 1} s';
}

/// The report over a list of rounds.
final class TwelveSecondsReport {
  /// See [TwelveSeconds.report].
  const TwelveSecondsReport({required this.rounds, required this.points, required this.bands, required this.best});

  /// Rounds that have at least one such target.
  final int rounds;

  /// In round order, then target order.
  final List<TwelveSecondsPoint> points;

  /// Always [TwelveSeconds.bandCount] bands, by the second of the call.
  final List<TwelveSecondsBand> bands;

  /// Index into [bands] of the best second, null until one has [TwelveSeconds.minimumForBest] targets.
  final int? best;

  /// Targets in the report.
  int get targets => points.length;

  /// Hits among them.
  int get hits => points.where((p) => p.result.isHit).length;

  /// No target has a 12 Seconds time.
  bool get isEmpty => points.isEmpty;

  /// Mean call, seconds after the tap.
  double? get meanCall => TwelveSeconds.mean([for (final p in points) p.call]);

  /// Mean 1st shot, seconds after the tap.
  double? get meanShot => TwelveSeconds.mean([for (final p in points) p.shot]);

  /// Mean call of the hits.
  double? get meanCallOfHits => TwelveSeconds.mean([
    for (final p in points)
      if (p.result.isHit) p.call,
  ]);

  /// Mean call of the lost targets.
  double? get meanCallOfLost => TwelveSeconds.mean([
    for (final p in points)
      if (!p.result.isHit) p.call,
  ]);

  /// The largest band, for the height of the graph. At least 1.
  int get tallestBand {
    var m = 1;
    for (final b in bands) {
      if (b.targets > m) m = b.targets;
    }
    return m;
  }

  /// The lines under the graph, the same words in both apps and in the PDF.
  List<String> get summary {
    final call = meanCall, shot = meanShot;
    if (isEmpty || call == null || shot == null) {
      return const ['No 12 Seconds times yet. They are saved for every target armed with a tap on 12 Seconds.'];
    }
    final first =
        '$targets target${targets == 1 ? '' : 's'} from $rounds round${rounds == 1 ? '' : 's'}, '
        '$hits hit (${TwelveSeconds.percent(hits, targets)}).';
    final second =
        'On average the call comes ${TwelveSeconds.seconds(call)} after the tap and the 1st shot at '
        '${TwelveSeconds.seconds(shot)}.';
    final lines = [first, second];
    final b = best == null ? null : bands[best!];
    if (b != null) {
      lines.add(
        'Best: calls ${b.label} after the tap, ${TwelveSeconds.percent(b.hits, b.targets)} hit '
        '(${b.hits} of ${b.targets}).',
      );
    } else {
      lines.add('Best second: not yet. A second needs ${TwelveSeconds.minimumForBest} targets before it is compared.');
    }
    final h = meanCallOfHits, l = meanCallOfLost;
    if (h != null && l != null) {
      lines.add('Hits: call at ${TwelveSeconds.seconds(h)} on average. Lost: ${TwelveSeconds.seconds(l)}.');
    }
    return lines;
  }
}

/// One target of one round, for the per-round shot record.
final class TwelveSecondsLine {
  /// Target [index] of a round.
  const TwelveSecondsLine({
    required this.index,
    required this.station,
    required this.direction,
    required this.result,
    required this.call,
    required this.shot,
  });

  /// 0...24.
  final int index;

  /// Its station, 1...5.
  final int station;

  /// Its direction, when recorded.
  final Direction? direction;

  /// Its result, when recorded.
  final TargetResult? result;

  /// The call, seconds after the tap. Null when the target has no 12 Seconds time.
  final double? call;

  /// The 1st shot, seconds after the tap. Null without a call or a 1st shot time.
  final double? shot;

  /// Target, station, direction, call, 1st shot, result: the cells of its row, "–" for what is missing.
  List<String> get cells => [
    '${index + 1}',
    '$station',
    direction?.displayName ?? '–',
    call == null ? '–' : TwelveSeconds.exact(call!),
    shot == null ? '–' : TwelveSeconds.exact(shot!),
    result == null ? '–' : TwelveSeconds.resultName(result!),
  ];
}

/// The "12 Seconds" analysis (ADR-031): where in the 12 s after the tap the athlete calls and shoots, and in which
/// second the hit rate is best. A report of its own; the other analysis tables and reports do not use it.
///
/// It reads [Round.readyTime] (tap to call, seconds), which exists only for targets armed with a tap on
/// "12 Seconds". Targets without it, or without a result or a 1st shot time, are left out.
abstract final class TwelveSeconds {
  /// The listening window after the tap, seconds.
  static const double window = 12;

  /// One band per second of the window.
  static const int bandCount = 12;

  /// A second needs this many targets before it can be called the best.
  static const int minimumForBest = 5;

  /// The report over [rounds], in the order given.
  static TwelveSecondsReport report(List<Round> rounds) {
    final points = <TwelveSecondsPoint>[];
    final bands = [for (var i = 0; i < bandCount; i++) TwelveSecondsBand(i)];
    var used = 0;
    for (final r in rounds) {
      var any = false;
      for (var i = 0; i < Round.targetCount; i++) {
        final call = r.readyTime[i], first = r.firstShot[i], result = r.results[i];
        if (call == null || !call.isFinite || call < 0 || call > window) continue;
        if (first == null || !first.isFinite || first < 0 || result == null) continue;
        any = true;
        points.add(TwelveSecondsPoint(call: call, shot: call + first, result: result));
        final f = call.floor();
        final b = bands[f > bandCount - 1 ? bandCount - 1 : f];
        switch (result) {
          case TargetResult.hitFirst:
            b.hitFirst++;
          case TargetResult.hitSecond:
            b.hitSecond++;
          case TargetResult.lost:
            b.lost++;
        }
      }
      if (any) used++;
    }
    return TwelveSecondsReport(rounds: used, points: points, bands: bands, best: best(bands));
  }

  /// The column heads of [TwelveSecondsLine.cells].
  static const lineHeads = ['Target', 'Station', 'Direction', 'Call', '1st shot', 'Result'];

  /// All 25 targets of [r], in order.
  static List<TwelveSecondsLine> lines(Round r) => [
    for (var i = 0; i < Round.targetCount; i++)
      () {
        final t = r.readyTime[i], first = r.firstShot[i];
        final call = t != null && t.isFinite && t >= 0 && t <= window ? t : null;
        final shot = call != null && first != null && first.isFinite && first >= 0 ? call + first : null;
        return TwelveSecondsLine(
          index: i,
          station: r.station(i),
          direction: r.directions[i],
          result: r.results[i],
          call: call,
          shot: shot,
        );
      }(),
  ];

  /// [r] has at least one 12 Seconds time.
  static bool hasTimes(Round r) => lines(r).any((l) => l.call != null);

  /// "4.62 s".
  static String exact(double v) => '${JSText.fixed(v, 2)} s';

  /// "1st barrel", "2nd barrel", "Lost".
  static String resultName(TargetResult r) => switch (r) {
    TargetResult.hitFirst => '1st barrel',
    TargetResult.hitSecond => '2nd barrel',
    TargetResult.lost => 'Lost',
  };

  /// The band with the highest hit rate among those with [minimumForBest] targets; more targets, then the earlier
  /// second, break a tie.
  static int? best(List<TwelveSecondsBand> bands) {
    int? pick;
    for (var i = 0; i < bands.length; i++) {
      final b = bands[i];
      if (b.targets < minimumForBest) continue;
      if (pick == null) {
        pick = i;
        continue;
      }
      final a = bands[pick];
      // compare hits/targets as fractions, without floating point
      final lhs = b.hits * a.targets, rhs = a.hits * b.targets;
      if (lhs > rhs || (lhs == rhs && b.targets > a.targets)) pick = i;
    }
    return pick;
  }

  /// The mean of [v], null when empty.
  static double? mean(List<double> v) {
    if (v.isEmpty) return null;
    var sum = 0.0;
    for (final x in v) {
      sum += x;
    }
    return sum / v.length;
  }

  /// "4.6 s".
  static String seconds(double v) => '${JSText.fixed(v, 1)} s';

  /// "92 %", rounded half up as the rest of the app.
  static String percent(int part, int whole) => whole > 0 ? '${JSMath.round(part / whole * 100).toInt()} %' : '–';

  /// The value saved for a target: tap to call, seconds, to two decimals; null when it cannot lie in the window.
  /// [tapToShot] is the time from the tap to the 1st shot as the app saw it, [callToShot] the detector's time.
  static double? readyTime({required double tapToShot, required double callToShot}) {
    final t = tapToShot - callToShot;
    if (!t.isFinite || t > window) return null;
    return JSMath.round((t < 0 ? 0 : t) * 100) / 100;
  }
}
