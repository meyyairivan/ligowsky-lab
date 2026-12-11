// Port of Packages/TrapCore/Sources/TrapCore/TrapAnalysis.swift.
//
// The functions at the end are Swift's `extension Analysis`; call them as `Analysis.trapAnalysis(...)` and so on
// (analysis.dart forwards). The package's public library exports only the types of this file.

import 'dart:math';

import 'analysis.dart';
import 'direction.dart';
import 'round.dart';
import 'round_rules.dart';
import 'schemes.dart';
import 'shared.dart';

/// Least-squares fit of first-shot time against trap angle and height: t = b0 + b1·angle + b2·height.
final class GeometryFit {
  /// A fit.
  const GeometryFit({required this.b0, required this.b1, required this.b2, required this.r2});

  /// Constant term, seconds.
  final double b0;

  /// Seconds per degree of angle.
  final double b1;

  /// Seconds per metre of height.
  final double b2;

  /// Coefficient of determination, 0...1.
  final double r2;

  /// The time the fit gives a trap of [angle] degrees and [height] metres.
  double predicted({required double angle, required double height}) => b0 + b1 * angle + b2 * height;
}

/// One trap machine's record within a scheme.
final class TrapStat {
  /// A machine with nothing counted yet.
  TrapStat({
    required this.number,
    required this.station,
    required this.label,
    required this.angle,
    required this.height,
  });

  /// Machine number, 1...15.
  final int number;

  /// Station it serves, 1...5.
  final int station;

  /// Scheme table label, e.g. "45R".
  final String label;

  /// Unsigned angle.
  final int angle;

  /// Height at 10 m, metres.
  final double height;

  /// Targets thrown with a result.
  int shots = 0;

  /// Hits with the first shot.
  int hitFirst = 0;

  /// Hits with the second shot.
  int hitSecond = 0;

  /// Lost targets.
  int lost = 0;

  /// First-shot times that survived the outlier filter, seconds.
  List<double> times = [];

  /// Mean of [times], null when there are none.
  double? averageTime;

  /// Average minus the fit's prediction for this trap, ms. Negative is faster than your own pattern.
  double? versusFit;

  /// Hits with either shot.
  int get hits => hitFirst + hitSecond;
}

/// One station's record within a scheme.
final class StationStat {
  /// A station with nothing counted yet.
  StationStat({required this.station});

  /// Station number, 1...5 (0 for the totals).
  final int station;

  /// Targets with a result.
  int shots = 0;

  /// Hits with the first shot.
  int hitFirst = 0;

  /// Hits with the second shot.
  int hitSecond = 0;

  /// Lost targets.
  int lost = 0;

  /// Hits with either shot.
  int get hits => hitFirst + hitSecond;
}

/// Targets and hits of a part of the round.
final class HitBucket {
  /// An empty bucket.
  HitBucket();

  /// Targets with a result.
  int targets = 0;

  /// Hits with either shot.
  int hits = 0;
}

/// How first-shot timing relates to misses: faster than usual, about usual, slower than usual.
final class DeviationBand {
  /// An empty band.
  DeviationBand({required this.key});

  /// The band's label.
  final String key;

  /// Timed targets in the band.
  int targets = 0;

  /// Lost targets among them.
  int misses = 0;
}

/// Trap analysis of one scheme over a list of rounds (the web app's `trapStats`).
final class TrapAnalysis {
  /// An analysis.
  const TrapAnalysis({
    required this.scheme,
    required this.rounds,
    required this.skipped,
    required this.traps,
    required this.stations,
    required this.totals,
    required this.fit,
    required this.timed,
    required this.outliers,
    required this.averageTime,
    required this.early,
    required this.late,
    required this.deviations,
  });

  /// The scheme analysed.
  final int scheme;

  /// Rounds of this scheme with data.
  final int rounds;

  /// Rounds with data of other schemes.
  final int skipped;

  /// The machines that threw a target, by machine number.
  final List<TrapStat> traps;

  /// The five stations.
  final List<StationStat> stations;

  /// All stations together.
  final StationStat totals;

  /// The geometry fit, null under 30 timed shots or when it cannot be solved.
  final GeometryFit? fit;

  /// First shots used for timing figures.
  final int timed;

  /// First shots dropped as outliers (more than 0.25 s from the median).
  final int outliers;

  /// Mean first-shot time, seconds.
  final double? averageTime;

  /// Targets 1 to 5 of each round.
  final HitBucket early;

  /// Targets 6 to 25.
  final HitBucket late;

  /// Faster, usual, slower.
  final List<DeviationBand> deviations;
}

/// Overview tiles of the Analysis tab.
final class Overview {
  /// An overview.
  const Overview({
    required this.rounds,
    required this.fullRounds,
    required this.averageScore,
    required this.bestScore,
    required this.targets,
    required this.hits,
    required this.firstBarrel,
    required this.secondBarrel,
  });

  /// Rounds in the list.
  final int rounds;

  /// Rounds with all 25 results.
  final int fullRounds;

  /// Mean score of the full rounds.
  final double? averageScore;

  /// Best score of the full rounds.
  final int? bestScore;

  /// Targets with a result.
  final int targets;

  /// Hits with either shot.
  final int hits;

  /// Hits with the first shot.
  final int firstBarrel;

  /// Hits with the second shot.
  final int secondBarrel;

  /// "21.5" or "–".
  String get averageScoreText {
    final a = averageScore;
    return a == null ? '–' : JSText.fixed(a, 1);
  }

  /// "24" or "–".
  String get bestScoreText => bestScore?.toString() ?? '–';

  /// Hits over targets, "86.0%".
  String get hitRateText => Analysis.percent(hits, targets);

  /// First-barrel hits over targets.
  String get firstBarrelText => Analysis.percent(firstBarrel, targets);

  /// Second-barrel hits over targets.
  String get secondBarrelText => Analysis.percent(secondBarrel, targets);
}

/// One bar of the score trend.
final class TrendPoint {
  /// A point.
  const TrendPoint({required this.roundID, required this.date, required this.score});

  /// The round's id.
  final String roundID;

  /// The round's date, "yyyy-MM-dd".
  final String date;

  /// Its score.
  final int score;
}

/// A timed first shot, input of the geometry fit.
final class TimedPoint {
  /// A point.
  const TimedPoint({
    required this.angle,
    required this.height,
    required this.time,
    required this.trap,
    required this.result,
  });

  /// Unsigned angle of the trap, degrees.
  final double angle;

  /// Height at 10 m, metres.
  final double height;

  /// Call-to-first-shot, seconds.
  final double time;

  /// Machine number.
  final int trap;

  /// The target's result.
  final TargetResult result;
}

// scheme selection

/// See `Analysis.schemeCounts`.
Map<int, int> schemeCounts(List<Round> list) {
  final c = <int, int>{};
  for (final r in list) {
    if (r.recorded > 0) c[r.scheme] = (c[r.scheme] ?? 0) + 1;
  }
  return c;
}

/// See `Analysis.dominantScheme`.
int? dominantScheme(List<Round> list) {
  final c = schemeCounts(list);
  int? best;
  for (final k in c.keys.toList()..sort()) {
    if (best == null || c[k]! > c[best]!) best = k;
  }
  return best;
}

// overview and trend

/// See `Analysis.overview`.
Overview overview(List<Round> list) {
  final full = [
    for (final r in list)
      if (r.recorded == Round.targetCount) r,
  ];
  final all = Analysis.stats(list);
  var best = 0, sum = 0, g = 0, y = 0;
  for (final r in full) {
    final sc = r.score;
    sum += sc;
    best = max(best, sc);
  }
  for (final r in list) {
    final c = r.counts;
    g += c.hitFirst;
    y += c.hitSecond;
  }
  return Overview(
    rounds: list.length,
    fullRounds: full.length,
    averageScore: full.isEmpty ? null : sum / full.length,
    bestScore: full.isEmpty ? null : best,
    targets: all.targets,
    hits: all.hits,
    firstBarrel: g,
    secondBarrel: y,
  );
}

/// See `Analysis.trend`.
List<TrendPoint> trend(List<Round> list, {int limit = 14}) {
  final full = stableSorted<Round>(
    list.where((r) => r.recorded == Round.targetCount),
    (a, b) => a.createdAt.compareTo(b.createdAt) < 0,
  );
  return [
    for (final r in full.skip(max(0, full.length - limit))) TrendPoint(roundID: r.id, date: r.date, score: r.score),
  ];
}

// trap analysis

/// See `Analysis.solve3`.
List<double>? solve3(List<List<double>> a, List<double> b) {
  final m = [
    for (var i = 0; i < 3; i++) [...a[i], b[i]],
  ];
  const n = 3;
  for (var i = 0; i < n; i++) {
    var p = i;
    for (var k = i + 1; k < n; k++) {
      if (m[k][i].abs() > m[p][i].abs()) p = k;
    }
    if (m[p][i].abs() < 1e-9) return null;
    final row = m[i];
    m[i] = m[p];
    m[p] = row;
    for (var k = i + 1; k < n; k++) {
      final f = m[k][i] / m[i][i];
      for (var j = i; j <= n; j++) {
        m[k][j] -= f * m[i][j];
      }
    }
  }
  final x = [0.0, 0.0, 0.0];
  for (var i = n - 1; i >= 0; i--) {
    var s = m[i][n];
    for (var j = i + 1; j < n; j++) {
      s -= m[i][j] * x[j];
    }
    x[i] = s / m[i][i];
  }
  return x;
}

/// See `Analysis.fitGeometry`.
GeometryFit? fitGeometry(List<TimedPoint> pts) {
  final n = pts.length;
  if (n < 30) return null;
  final s = [
    [0.0, 0.0, 0.0],
    [0.0, 0.0, 0.0],
    [0.0, 0.0, 0.0],
  ];
  final b = [0.0, 0.0, 0.0];
  var sy = 0.0, syy = 0.0;
  for (final p in pts) {
    final x = [1.0, p.angle, p.height];
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        s[i][j] += x[i] * x[j];
      }
      b[i] += x[i] * p.time;
    }
    sy += p.time;
    syy += p.time * p.time;
  }
  final be = solve3(s, b);
  if (be == null) return null;
  final mean = sy / n, sst = syy - n * mean * mean;
  var sse = 0.0;
  for (final p in pts) {
    final e = p.time - (be[0] + be[1] * p.angle + be[2] * p.height);
    sse += e * e;
  }
  return GeometryFit(b0: be[0], b1: be[1], b2: be[2], r2: sst > 0 ? 1 - sse / sst : 0);
}

/// See `Analysis.trapAnalysis`.
TrapAnalysis trapAnalysis(List<Round> list, int scheme) {
  final byTrap = <int, TrapStat>{};
  final order = <int>[];
  var pts = <TimedPoint>[];
  var skipped = 0, used = 0;
  final stations = [for (var n = 1; n <= 5; n++) StationStat(station: n)];
  final totals = StationStat(station: 0);
  final early = HitBucket(), late = HitBucket();
  for (final r in list) {
    if (r.recorded <= 0) continue;
    if (r.scheme != scheme) {
      skipped += 1;
      continue;
    }
    used += 1;
    for (var i = 0; i < Round.targetCount; i++) {
      final d = r.directions[i], res = r.results[i];
      if (d == null || res == null) continue;
      final stn = r.station(i);
      final tr = Schemes.machine(scheme: scheme, station: stn, direction: d);
      if (tr == null) continue;
      var stat = byTrap[tr.number];
      if (stat == null) {
        stat = TrapStat(number: tr.number, station: stn, label: tr.label, angle: tr.angle.abs(), height: tr.height);
        byTrap[tr.number] = stat;
        order.add(tr.number);
      }
      final station = stations[stn - 1];
      stat.shots += 1;
      station.shots += 1;
      totals.shots += 1;
      switch (res) {
        case TargetResult.hitFirst:
          stat.hitFirst += 1;
          station.hitFirst += 1;
          totals.hitFirst += 1;
        case TargetResult.hitSecond:
          stat.hitSecond += 1;
          station.hitSecond += 1;
          totals.hitSecond += 1;
        case TargetResult.lost:
          stat.lost += 1;
          station.lost += 1;
          totals.lost += 1;
      }
      final bucket = i < 5 ? early : late;
      bucket.targets += 1;
      if (res.isHit) bucket.hits += 1;
      final t = r.firstShot[i];
      if (t != null) {
        pts.add(TimedPoint(angle: tr.angle.abs().toDouble(), height: tr.height, time: t, trap: tr.number, result: res));
      }
    }
  }
  // a first shot more than 0.25 s from the median is a mis-trigger or a mis-key: leave it out of the timing figures
  var outliers = 0;
  if (pts.isNotEmpty) {
    final sorted = [for (final p in pts) p.time]..sort();
    final median = sorted[sorted.length ~/ 2];
    final kept = [
      for (final p in pts)
        if ((p.time - median).abs() <= 0.25) p,
    ];
    outliers = pts.length - kept.length;
    pts = kept;
  }
  for (final p in pts) {
    byTrap[p.trap]!.times.add(p.time);
  }
  final fit = fitGeometry(pts);
  var tsum = 0.0;
  for (final p in pts) {
    tsum += p.time;
  }
  final traps = [for (final n in order.toList()..sort()) byTrap[n]!];
  for (final t in traps) {
    t.averageTime = t.times.isEmpty ? null : t.times.fold<double>(0, (a, b) => a + b) / t.times.length;
    final avg = t.averageTime;
    if (fit != null && avg != null) {
      t.versusFit = (avg - fit.predicted(angle: t.angle.toDouble(), height: t.height)) * 1000;
    }
  }
  final dev = [
    DeviationBand(key: 'More than 20 ms faster'),
    DeviationBand(key: 'Within 20 ms'),
    DeviationBand(key: 'More than 20 ms slower'),
  ];
  for (final p in pts) {
    final o = byTrap[p.trap]!;
    final avg = o.averageTime;
    if (o.times.length < 3 || avg == null) continue;
    final dv = (p.time - avg) * 1000;
    final g = dv < -20
        ? 0
        : dv > 20
        ? 2
        : 1;
    dev[g].targets += 1;
    if (p.result == TargetResult.lost) dev[g].misses += 1;
  }
  return TrapAnalysis(
    scheme: scheme,
    rounds: used,
    skipped: skipped,
    traps: traps,
    stations: stations,
    totals: totals,
    fit: fit,
    timed: pts.length,
    outliers: outliers,
    averageTime: pts.isEmpty ? null : tsum / pts.length,
    early: early,
    late: late,
    deviations: dev,
  );
}

// findings

/// See `Analysis.angleLabel`.
String angleLabel(String l) => l == '0' ? 'straight' : l;

/// See `Analysis.heightLabel`.
String heightLabel(double h) => '${JSText.number(JSMath.round(h * 100) / 100)} m';

/// See `Analysis.findings`.
List<String> findings(TrapAnalysis a) {
  final f = <String>[];
  final tot = a.totals, hits = tot.hits;
  if (tot.shots <= 0) return f;
  String percent(int x, int y) => Analysis.percent(x, y);
  final rate = hits / tot.shots;
  f.add(
    'You hit $hits of ${tot.shots} (${percent(hits, tot.shots)}). '
    'Over 125 targets that projects to about ${JSMath.round(rate * 125).toInt()}.',
  );
  final tr = [
    for (final o in a.traps)
      if (o.shots >= 5) o,
  ];
  if (tr.isNotEmpty) {
    double hitRate(TrapStat o) => o.hits / o.shots;
    String shape(TrapStat o) => '(${angleLabel(o.label)}, ${heightLabel(o.height)})';
    final rank = stableSorted<TrapStat>(tr, (x, y) {
      if (hitRate(x) != hitRate(y)) return hitRate(x) < hitRate(y);
      if (x.lost != y.lost) return x.lost > y.lost;
      return x.number < y.number;
    });
    final w = rank[0];
    if (w.lost > 0) {
      f.add(
        'Weakest trap: trap ${w.number} ${shape(w)}. It hit ${percent(w.hits, w.shots)} '
        '(${w.hits} of ${w.shots}), ${w.lost}${w.lost == 1 ? ' miss' : ' misses'}.',
      );
    }
    final fb = stableSorted<TrapStat>(tr, (x, y) {
      final fx = x.hitFirst / x.shots, fy = y.hitFirst / y.shots;
      if (fx != fy) return fx > fy;
      if (x.shots != y.shots) return x.shots > y.shots;
      return x.number < y.number;
    })[0];
    f.add(
      'Best on the first barrel: trap ${fb.number} ${shape(fb)}. '
      '${fb.hitFirst} of ${fb.shots} broke on the first shot.',
    );
    final low = tr.where((o) => o.number != w.number && o.lost >= 2 && hitRate(o) < rate - 0.05).take(2);
    for (final o in low) {
      f.add(
        'Also below your average: trap ${o.number} ${shape(o)}, '
        '${percent(o.hits, o.shots)} on ${o.shots} shots.',
      );
    }
  }
  final withShots = [
    for (final s in a.stations)
      if (s.shots > 0) s,
  ];
  final byLost = stableSorted<StationStat>(
    withShots,
    (x, y) => x.lost != y.lost ? x.lost > y.lost : x.station < y.station,
  );
  if (byLost.isNotEmpty && byLost.first.lost > 0) {
    final sm = byLost.first;
    f.add('Most misses at station ${sm.station}: ${sm.lost} of ${sm.shots} (${percent(sm.lost, sm.shots)}).');
  }
  final secondLeaners = stableSorted<StationStat>(withShots.where((s) => s.hits >= 5), (x, y) {
    final rx = x.hitSecond / x.hits, ry = y.hitSecond / y.hits;
    return rx != ry ? rx > ry : x.station < y.station;
  });
  if (secondLeaners.isNotEmpty && secondLeaners.first.hitSecond > 0) {
    final sy = secondLeaners.first;
    f.add('Station ${sy.station} leaned on the second barrel: ${sy.hitSecond} of ${sy.hits} hits.');
  }
  if (a.rounds >= 3 && a.early.targets >= 15 && a.late.targets >= 15) {
    final e = a.early.hits / a.early.targets, l = a.late.hits / a.late.targets;
    final tail = e + 0.08 < l
        ? '. A slow start costs you targets.'
        : e > l + 0.08
        ? '. You start stronger than you finish.'
        : '.';
    f.add(
      'First 5 targets of a round: ${percent(a.early.hits, a.early.targets)}. '
      'The other 20: ${percent(a.late.hits, a.late.targets)}$tail',
    );
  }
  final fit = a.fit;
  if (fit != null) {
    f.add(
      'Shot time follows the trap: about ${JSText.fixed(fit.b1 * 1000, 1)} ms per degree of angle and '
      '${JSText.fixed(fit.b2 * 1000, 0)} ms per metre of height (fit ${JSMath.round(fit.r2 * 100).toInt()}%).',
    );
  }
  return f;
}

/// See `Analysis.signedMs`.
String signedMs(double? v) {
  if (v == null) return '–';
  final sign = v > 0
      ? '+'
      : v < 0
      ? '−'
      : '';
  return '$sign${JSMath.round(v).abs().toInt()} ms';
}
