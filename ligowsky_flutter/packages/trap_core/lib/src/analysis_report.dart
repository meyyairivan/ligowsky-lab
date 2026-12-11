// Port of Packages/TrapCore/Sources/TrapCore/AnalysisReport.swift.

import 'dart:math';

import 'analysis.dart';
import 'break_distance.dart';
import 'direction.dart';
import 'release_time.dart';
import 'result_timing.dart';
import 'round.dart';
import 'round_rules.dart';
import 'session_id.dart';
import 'shared.dart';
import 'trap_analysis.dart';

/// Targets split by result: broken with the 1st barrel, the 2nd barrel, or lost.
final class ResultSplit {
  /// A split, all 0 unless given.
  ResultSplit({this.first = 0, this.second = 0, this.lost = 0});

  /// Broken with the 1st barrel.
  int first;

  /// Broken with the 2nd barrel.
  int second;

  /// Lost.
  int lost;

  /// All targets.
  int get targets => first + second + lost;

  /// Hits with either barrel.
  int get hits => first + second;

  /// 0...1, 0 when empty.
  double get hitRate => targets > 0 ? hits / targets : 0;

  /// "92%" (whole percent, the report's bar labels).
  String get hitText => targets > 0 ? '${JSMath.round(hitRate * 100).toInt()}%' : '–';

  /// Counts one more target with result [r].
  void add(TargetResult r) {
    switch (r) {
      case TargetResult.hitFirst:
        first += 1;
      case TargetResult.hitSecond:
        second += 1;
      case TargetResult.lost:
        lost += 1;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ResultSplit && other.first == first && other.second == second && other.lost == lost;

  @override
  int get hashCode => Object.hash(first, second, lost);

  @override
  String toString() => 'ResultSplit(first: $first, second: $second, lost: $lost)';
}

/// One labelled bar of the report: "Left · 10 targets".
final class SplitRow {
  /// A bar.
  const SplitRow({required this.label, required this.split});

  /// The bar's label.
  final String label;

  /// Its targets by result.
  final ResultSplit split;

  @override
  bool operator ==(Object other) => other is SplitRow && other.label == label && other.split == split;

  @override
  int get hashCode => Object.hash(label, split);
}

/// A titled group of bars (angle, height, sky ...).
final class SplitGroup {
  /// A group.
  const SplitGroup({required this.title, required this.rows});

  /// The group's title.
  final String title;

  /// Its bars.
  final List<SplitRow> rows;
}

/// A trap shape (same angle and height in any scheme) and how often it was lost.
final class LostTrap {
  /// A trap shape.
  const LostTrap({
    required this.label,
    required this.direction,
    required this.height,
    required this.shots,
    required this.lost,
  });

  /// Scheme table label, e.g. "45R".
  final String label;

  /// The direction it was recorded as.
  final Direction direction;

  /// Height at 10 m, metres.
  final double height;

  /// Targets with a result.
  final int shots;

  /// Lost among them.
  final int lost;

  /// Lost over shots, 0 when there are none.
  double get lostRate => shots > 0 ? lost / shots : 0;
}

/// Mean and spread of a set of times or distances.
final class Spread {
  /// A spread.
  const Spread({required this.label, required this.count, required this.mean, required this.sd});

  /// What the values are: "All", a direction, a station.
  final String label;

  /// How many values.
  final int count;

  /// Their mean.
  final double mean;

  /// Sample standard deviation; 0 for a single value.
  final double sd;

  /// The spread of [v], null when it is empty.
  static Spread? of(String label, List<double> v) {
    if (v.isEmpty) return null;
    final m = v.fold<double>(0, (a, b) => a + b) / v.length;
    final sd = v.length > 1 ? sqrt(v.fold<double>(0, (a, b) => a + (b - m) * (b - m)) / (v.length - 1)) : 0.0;
    return Spread(label: label, count: v.length, mean: m, sd: sd);
  }
}

/// One bar of a histogram with two stacked parts (hit/lost, or 1st/2nd barrel).
final class HistogramBin {
  /// An empty bin starting at [start].
  HistogramBin({required this.start});

  /// Lower edge of the bin.
  final double start;

  /// The lower part of the bar.
  int a = 0;

  /// The upper part of the bar.
  int b = 0;

  /// Both parts.
  int get total => a + b;
}

/// A hit with a computed break.
final class BreakSample {
  /// A sample.
  const BreakSample({required this.barrel, required this.direction, required this.point});

  /// 1 or 2.
  final int barrel;

  /// The target's direction.
  final Direction direction;

  /// Where the clay broke.
  final BreakPoint point;
}

/// Average breaks of one direction.
final class DirectionBreaks {
  /// The breaks of a direction.
  const DirectionBreaks({
    required this.direction,
    required this.breaks,
    required this.averageFirst,
    required this.averageSecond,
  });

  /// The direction.
  final Direction direction;

  /// Hits with a computed break.
  final int breaks;

  /// Mean 1st-barrel break distance, metres.
  final double? averageFirst;

  /// Mean 2nd-barrel break distance, metres.
  final double? averageSecond;
}

/// Where and how far the clays broke.
final class BreakSummary {
  /// A summary.
  const BreakSummary({
    required this.samples,
    required this.averageFirst,
    required this.averageSecond,
    required this.nearest,
    required this.farthest,
    required this.histogram,
    required this.byDirection,
  });

  /// Every hit with a computed break, in round and target order.
  final List<BreakSample> samples;

  /// Mean 1st-barrel break distance, metres.
  final double? averageFirst;

  /// Mean 2nd-barrel break distance, metres.
  final double? averageSecond;

  /// Shortest break distance, metres.
  final double nearest;

  /// Longest break distance, metres.
  final double farthest;

  /// 2 m bins; `a` 1st barrel, `b` 2nd barrel.
  final List<HistogramBin> histogram;

  /// Left, straight, right, where there are breaks.
  final List<DirectionBreaks> byDirection;
}

/// Call-to-shot timing of the 1st barrel.
final class TimingSummary {
  /// A summary.
  const TimingSummary({
    required this.timed,
    required this.average,
    required this.sd,
    required this.fastest,
    required this.slowest,
    required this.averageSplit,
    required this.histogram,
    required this.byDirection,
    required this.byStation,
  });

  /// First shots used (outliers left out as in the trap analysis).
  final int timed;

  /// Mean first-shot time, seconds.
  final double average;

  /// Its sample standard deviation.
  final double sd;

  /// Fastest first shot, seconds.
  final double fastest;

  /// Slowest first shot, seconds.
  final double slowest;

  /// 1st to 2nd shot, seconds, over 2nd-barrel hits and lost targets with both times (never a 2nd shot after a
  /// 1st-barrel hit).
  final double? averageSplit;

  /// 0.05 s bins; `a` hit, `b` lost.
  final List<HistogramBin> histogram;

  /// Left, straight, right.
  final List<Spread> byDirection;

  /// Stations 1 to 5.
  final List<Spread> byStation;
}

/// The cases of [ReportScope].
enum ReportScopeKind {
  /// Every round.
  all,

  /// The latest rounds.
  latest,

  /// One round.
  round,
}

/// Which rounds a report covers.
final class ReportScope {
  const ReportScope._(this.kind, {this.count, this.id});

  /// The latest [n] rounds with data.
  const ReportScope.latest(int n) : this._(.latest, count: n);

  /// One round by id.
  const ReportScope.round(String id) : this._(.round, id: id);

  /// Every round with data.
  static const all = ReportScope._(.all);

  /// Which case this is.
  final ReportScopeKind kind;

  /// How many rounds, for [ReportScopeKind.latest].
  final int? count;

  /// The round's id, for [ReportScopeKind.round].
  final String? id;

  /// Rounds with data in this scope, oldest first.
  List<Round> apply(List<Round> list) {
    final withData = stableSorted<Round>(
      list.where((r) => r.recorded > 0),
      (a, b) => a.createdAt.compareTo(b.createdAt) < 0,
    );
    switch (kind) {
      case .all:
        return withData;
      case .latest:
        return withData.sublist(max(0, withData.length - max(0, count!)));
      case .round:
        return [
          for (final r in withData)
            if (r.id == id) r,
        ];
    }
  }

  /// The scope in words: "All rounds", "Latest 5 rounds", "One round · 13-11-2026 | 09:30am | KRC".
  String title(List<Round> list) {
    switch (kind) {
      case .all:
        return 'All rounds';
      case .latest:
        return 'Latest $count rounds';
      case .round:
        for (final r in list) {
          if (r.id == id) return 'One round · ${r.displayTitle.isEmpty ? r.date : r.displayTitle}';
        }
        return 'One round';
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ReportScope && other.kind == kind && other.count == count && other.id == id;

  @override
  int get hashCode => Object.hash(kind, count, id);
}

/// Everything the Analysis screen and the Analysis PDF show, worked out once from a list of rounds.
final class AnalysisReport {
  /// The report of [rounds]; the trap analysis is of [scheme]; no breaks without a [breakModel]. Shot times in the
  /// trap analysis and the timing sections are counted from clay release, [releaseDelayMs] after the call
  /// (ADR-026); break distances still come from the call-to-shot times.
  factory AnalysisReport({
    required List<Round> rounds,
    required int scheme,
    BreakDistanceModel? breakModel,
    double releaseDelayMs = 0,
  }) {
    final list = rounds;
    final timed = [for (final r in list) r.fromRelease(delayMs: releaseDelayMs)];
    final tables = Analysis.tables(list);
    List<SplitRow> rows(String title, {String Function(String key)? rename}) {
      for (final t in tables) {
        if (t.title != title) continue;
        return [
          for (final r in t.rows)
            SplitRow(
              label: rename == null ? r.key : rename(r.key),
              split: ResultSplit(first: r.firstShotHits, second: r.hits - r.firstShotHits, lost: r.targets - r.hits),
            ),
        ];
      }
      return [];
    }

    final all = ResultSplit();
    for (final r in list) {
      for (final res in r.results) {
        if (res != null) all.add(res);
      }
    }
    final trap = Analysis.trapAnalysis(timed, scheme: scheme);
    final byResult = [
      for (final result in const [TargetResult.hitFirst, TargetResult.hitSecond, TargetResult.lost])
        ResultTimingRow(
          result: result,
          timing: ResultTiming.of(timed, result: result),
        ),
    ];
    return AnalysisReport._(
      overview: Analysis.overview(list),
      results: all,
      byDirection: rows('Direction'),
      byStation: rows('Station', rename: (k) => 'St $k'),
      throughRound: rows(
        'Position in round',
        rename: (k) {
          final i = Analysis.blocks.indexOf(k);
          return i < 0 ? k : blockLabels[i];
        },
      ),
      conditions: [
        for (final t in conditionTitles)
          if (rows(t).isNotEmpty) SplitGroup(title: t, rows: rows(t)),
      ],
      topLost: lostTraps(list),
      trap: trap,
      findings: Analysis.findings(trap),
      breaks: breakModel == null ? null : breaksOf(list, model: breakModel),
      timing: timingOf(timed),
      timingByResult: byResult.any((r) => r.timing.firstShot != null || r.timing.secondShot != null) ? byResult : null,
    );
  }

  const AnalysisReport._({
    required this.overview,
    required this.results,
    required this.byDirection,
    required this.byStation,
    required this.throughRound,
    required this.conditions,
    required this.topLost,
    required this.trap,
    required this.findings,
    required this.breaks,
    required this.timing,
    required this.timingByResult,
  });

  /// The overview tiles.
  final Overview overview;

  /// All targets by result.
  final ResultSplit results;

  /// Left, straight, right.
  final List<SplitRow> byDirection;

  /// Stations 1 to 5.
  final List<SplitRow> byStation;

  /// Targets 1 to 5, 6 to 10 ... of each round.
  final List<SplitRow> throughRound;

  /// Angle, height at 10 m, sky, wind, temperature, humidity.
  final List<SplitGroup> conditions;

  /// Trap shapes lost most, worst first, at most five.
  final List<LostTrap> topLost;

  /// The trap analysis of the report's scheme.
  final TrapAnalysis trap;

  /// Its findings in plain words.
  final List<String> findings;

  /// Where the clays broke; null without a break model or without a timed hit.
  final BreakSummary? breaks;

  /// First-shot timing; null when no target has a time.
  final TimingSummary? timing;

  /// Average 1st and 2nd shot times of 1st-barrel hits, 2nd-barrel hits and lost targets, in that order;
  /// null when no target in the report has a shot time.
  final List<ResultTimingRow>? timingByResult;

  /// The analysis tables shown under "conditions", in order.
  static const conditionTitles = ['Angle', 'Height at 10 m', 'Sky', 'Wind', 'Temperature', 'Humidity'];

  /// Short labels of the five blocks of a round.
  static const blockLabels = ['1–5', '6–10', '11–15', '16–20', '21–25'];

  // traps lost most

  /// Trap shapes lost at least once, worst first, at most [limit].
  static List<LostTrap> lostTraps(List<Round> list, {int limit = 5}) {
    final acc = <String, ({String label, Direction direction, double height, int shots, int lost})>{};
    for (final r in list) {
      for (var i = 0; i < Round.targetCount; i++) {
        final res = r.results[i], d = r.directions[i], m = r.machine(i);
        if (res == null || d == null || m == null) continue;
        final key = '${m.signedAngle}|${m.height}';
        final a = acc[key] ?? (label: m.label, direction: d, height: m.height, shots: 0, lost: 0);
        acc[key] = (
          label: a.label,
          direction: a.direction,
          height: a.height,
          shots: a.shots + 1,
          lost: a.lost + (res == TargetResult.lost ? 1 : 0),
        );
      }
    }
    final lost = [
      for (final a in acc.values)
        if (a.lost > 0)
          LostTrap(label: a.label, direction: a.direction, height: a.height, shots: a.shots, lost: a.lost),
    ];
    return stableSorted<LostTrap>(lost, (x, y) {
      if (x.lostRate != y.lostRate) return x.lostRate > y.lostRate;
      if (x.lost != y.lost) return x.lost > y.lost;
      return x.label.compareTo(y.label) < 0;
    }).take(limit).toList();
  }

  // breaks

  /// Where the hits of [list] broke; null when none has a time.
  static BreakSummary? breaksOf(List<Round> list, {required BreakDistanceModel model}) {
    final samples = <BreakSample>[];
    for (final r in list) {
      for (var i = 0; i < Round.targetCount; i++) {
        final s = r.breakShot(i), d = r.directions[i];
        if (s <= 0 || d == null) continue;
        final p = model.breakPoint(
          scheme: r.scheme,
          station: r.station(i),
          direction: d,
          timeSec: s == 1 ? r.firstShot[i] : r.secondShot[i],
        );
        if (p == null) continue;
        samples.add(BreakSample(barrel: s, direction: d, point: p));
      }
    }
    if (samples.isEmpty) return null;
    List<double> distances(Iterable<BreakSample> of, [int? barrel]) => [
      for (final s in of)
        if (barrel == null || s.barrel == barrel) s.point.distance,
    ];
    final dists = distances(samples);
    final bins = <double, HistogramBin>{};
    for (final s in samples) {
      final start = (s.point.distance / 2).floorToDouble() * 2;
      final b = bins.putIfAbsent(start, () => HistogramBin(start: start));
      if (s.barrel == 1) {
        b.a += 1;
      } else {
        b.b += 1;
      }
    }
    final byDir = <DirectionBreaks>[];
    for (final d in Direction.displayOrder) {
      final ds = samples.where((s) => s.direction == d).toList();
      if (ds.isEmpty) continue;
      byDir.add(
        DirectionBreaks(
          direction: d,
          breaks: ds.length,
          averageFirst: ResultTiming.mean(distances(ds, 1)),
          averageSecond: ResultTiming.mean(distances(ds, 2)),
        ),
      );
    }
    return BreakSummary(
      samples: samples,
      averageFirst: ResultTiming.mean(distances(samples, 1)),
      averageSecond: ResultTiming.mean(distances(samples, 2)),
      nearest: dists.reduce(min),
      farthest: dists.reduce(max),
      histogram: [for (final k in bins.keys.toList()..sort()) bins[k]!],
      byDirection: byDir,
    );
  }

  // timing

  /// First-shot timing of [list]; null when no target with a direction and a result has a time.
  static TimingSummary? timingOf(List<Round> list) {
    var shots = <({double time, bool lost, Direction direction, int station})>[];
    final splits = <double>[];
    for (final r in list) {
      for (var i = 0; i < Round.targetCount; i++) {
        final res = r.results[i], d = r.directions[i], t = r.firstShot[i];
        if (res == null || d == null || t == null || !t.isFinite || !(t > 0)) continue;
        shots.add((time: t, lost: res == TargetResult.lost, direction: d, station: r.station(i)));
        final t2 = r.countedSecondShot(i); // no split after a 1st-barrel hit
        if (t2 != null && t2.isFinite && t2 > t) splits.add(t2 - t);
      }
    }
    if (shots.isEmpty) return null;
    // same outlier rule as the trap analysis: more than 0.25 s from the median is a mis-trigger or a mis-key
    final median = ([for (final s in shots) s.time]..sort())[shots.length ~/ 2];
    shots = [
      for (final s in shots)
        if ((s.time - median).abs() <= 0.25) s,
    ];
    final times = [for (final s in shots) s.time];
    final all = Spread.of('All', times);
    if (all == null) return null;
    final bins = <int, HistogramBin>{};
    for (final s in shots) {
      final k = (s.time * 20 + 1e-9).floor();
      final b = bins.putIfAbsent(k, () => HistogramBin(start: k / 20));
      if (s.lost) {
        b.b += 1;
      } else {
        b.a += 1;
      }
    }
    return TimingSummary(
      timed: shots.length,
      average: all.mean,
      sd: all.sd,
      fastest: times.reduce(min),
      slowest: times.reduce(max),
      averageSplit: ResultTiming.mean(splits),
      histogram: [for (final k in bins.keys.toList()..sort()) bins[k]!],
      byDirection: [
        for (final d in Direction.displayOrder)
          ?Spread.of(d.displayName, [
            for (final s in shots)
              if (s.direction == d) s.time,
          ]),
      ],
      byStation: [
        for (var n = 1; n <= 5; n++)
          ?Spread.of('Station $n', [
            for (final s in shots)
              if (s.station == n) s.time,
          ]),
      ],
    );
  }
}
