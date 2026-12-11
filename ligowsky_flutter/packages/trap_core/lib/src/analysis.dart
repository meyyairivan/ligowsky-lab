// Port of Packages/TrapCore/Sources/TrapCore/Analysis.swift.
//
// Swift adds the trap analysis to `Analysis` in an extension in TrapAnalysis.swift. Dart cannot add static members
// to a class from another file, so the logic stays in trap_analysis.dart as functions and `Analysis` forwards to it.

import 'direction.dart';
import 'round.dart';
import 'round_rules.dart';
import 'shared.dart';
import 'trap_analysis.dart' as trap;

/// Totals over a list of rounds.
final class RoundStats {
  /// Totals, all 0 unless given.
  RoundStats({this.rounds = 0, this.targets = 0, this.hits = 0, this.firstShotHits = 0});

  /// Rounds in the list.
  int rounds;

  /// Targets with a result.
  int targets;

  /// Hits with either shot.
  int hits;

  /// Hits with the first shot.
  int firstShotHits;

  @override
  bool operator ==(Object other) =>
      other is RoundStats &&
      other.rounds == rounds &&
      other.targets == targets &&
      other.hits == hits &&
      other.firstShotHits == firstShotHits;

  @override
  int get hashCode => Object.hash(rounds, targets, hits, firstShotHits);
}

/// One line of an analysis table.
final class AnalysisRow {
  /// A row.
  const AnalysisRow({required this.key, required this.targets, required this.hits, required this.firstShotHits});

  /// The row's label: a direction, a station, a band ...
  final String key;

  /// Targets with a result.
  final int targets;

  /// Hits with either shot.
  final int hits;

  /// Hits with the first shot.
  final int firstShotHits;

  /// Hits over targets, 0 when there are none.
  double get hitRate => targets > 0 ? hits / targets : 0;

  @override
  bool operator ==(Object other) =>
      other is AnalysisRow &&
      other.key == key &&
      other.targets == targets &&
      other.hits == hits &&
      other.firstShotHits == firstShotHits;

  @override
  int get hashCode => Object.hash(key, targets, hits, firstShotHits);
}

/// One dimension of the analysis (direction, station, angle band ...), with its rows in display order.
final class AnalysisTable {
  /// A table.
  const AnalysisTable({required this.title, required this.rows});

  /// The dimension's name.
  final String title;

  /// Its rows, in display order.
  final List<AnalysisRow> rows;
}

final class _Dimension {
  const _Dimension(this.title, this.order, this.key);
  final String title;
  final List<String> order;
  final String? Function(Round r, int i) key;
}

/// Your analysis: hit rates by direction, station, angle, height, position, scheme, sky, wind, temperature and
/// humidity; and (from TrapAnalysis.swift) the overview, the trend, the trap analysis and its findings.
abstract final class Analysis {
  /// Angle bands, narrow to wide.
  static const angleBands = ['0 to 10°', '15 to 25°', '30 to 35°', '40 to 45°'];

  /// Height bands, low to high.
  static const heightBands = ['Under 2.0 m', '2.0 to 2.5 m', 'Over 2.5 m'];

  /// Temperature bands, cold to warm.
  static const temperatureBands = ['Under 15 °C', '15 to 24 °C', '25 °C and over'];

  /// Humidity bands, dry to damp.
  static const humidityBands = ['Under 40 %', '40 to 59 %', '60 % and over'];

  /// The five blocks of five targets.
  static const blocks = ['Shots 1 to 5', 'Shots 6 to 10', 'Shots 11 to 15', 'Shots 16 to 20', 'Shots 21 to 25'];

  static final List<_Dimension> _dimensions = [
    _Dimension('Direction', const ['Left', 'Straight', 'Right'], (r, i) => r.directions[i]?.displayName),
    _Dimension('Station', const ['1', '2', '3', '4', '5'], (r, i) => r.station(i).toString()),
    _Dimension('Angle', angleBands, (r, i) {
      final t = r.machine(i);
      if (t == null) return null;
      final a = t.angle.abs();
      return a <= 10
          ? angleBands[0]
          : a <= 25
          ? angleBands[1]
          : a <= 35
          ? angleBands[2]
          : angleBands[3];
    }),
    _Dimension('Height at 10 m', heightBands, (r, i) {
      final t = r.machine(i);
      if (t == null) return null;
      return t.height < 2
          ? heightBands[0]
          : t.height <= 2.5
          ? heightBands[1]
          : heightBands[2];
    }),
    _Dimension('Position in round', blocks, (_, i) => blocks[i ~/ 5]),
    _Dimension('Scheme', [for (var n = 1; n <= 10; n++) '$n'], (r, _) => r.scheme.toString()),
    _Dimension('Sky', Sky.names, (r, _) => Sky.fromRaw(r.sky)?.displayName),
    _Dimension('Wind', Wind.names, (r, _) => Wind.fromRaw(r.wind)?.displayName),
    _Dimension('Temperature', temperatureBands, (r, _) {
      final t = r.temperature;
      if (t == null) return null;
      return t < 15
          ? temperatureBands[0]
          : t < 25
          ? temperatureBands[1]
          : temperatureBands[2];
    }),
    _Dimension('Humidity', humidityBands, (r, _) {
      final h = r.humidity;
      if (h == null) return null;
      return h < 40
          ? humidityBands[0]
          : h < 60
          ? humidityBands[1]
          : humidityBands[2];
    }),
  ];

  /// Rounds, recorded targets, hits and first-shot hits of [list].
  static RoundStats stats(List<Round> list) {
    final o = RoundStats(rounds: list.length);
    for (final r in list) {
      o.targets += r.recorded;
      o.hits += r.score;
      o.firstShotHits += r.counts.hitFirst;
    }
    return o;
  }

  /// Tables for every dimension that has data, rows in the dimension's display order.
  static List<AnalysisTable> tables(List<Round> list) {
    final out = <AnalysisTable>[];
    for (final dim in _dimensions) {
      final g = <String, ({int n, int hit, int g})>{};
      for (final r in list) {
        for (var i = 0; i < Round.targetCount; i++) {
          final res = r.results[i];
          if (res == null) continue;
          final k = dim.key(r, i);
          if (k == null) continue;
          final o = g[k] ?? (n: 0, hit: 0, g: 0);
          g[k] = (n: o.n + 1, hit: o.hit + (res.isHit ? 1 : 0), g: o.g + (res == TargetResult.hitFirst ? 1 : 0));
        }
      }
      final rows = <AnalysisRow>[];
      for (final k in dim.order) {
        final o = g[k];
        if (o != null) rows.add(AnalysisRow(key: k, targets: o.n, hits: o.hit, firstShotHits: o.g));
      }
      if (rows.isNotEmpty) out.add(AnalysisTable(title: dim.title, rows: rows));
    }
    return out;
  }

  /// "72.0%" or "–".
  static String percent(int a, int b) => b > 0 ? '${JSText.fixed(100 * a / b, 1)}%' : '–';

  // From TrapAnalysis.swift: scheme selection

  /// Rounds with data per scheme.
  static Map<int, int> schemeCounts(List<Round> list) => trap.schemeCounts(list);

  /// The scheme with most rounds; the lowest scheme number on a tie.
  static int? dominantScheme(List<Round> list) => trap.dominantScheme(list);

  // overview and trend

  /// The overview tiles of the Analysis tab.
  static trap.Overview overview(List<Round> list) => trap.overview(list);

  /// Scores of the last [limit] full rounds, oldest first.
  static List<trap.TrendPoint> trend(List<Round> list, {int limit = 14}) => trap.trend(list, limit: limit);

  // trap analysis

  /// Solves a 3×3 linear system by Gaussian elimination with partial pivoting; null when singular.
  static List<double>? solve3(List<List<double>> a, List<double> b) => trap.solve3(a, b);

  /// Least-squares fit of time against angle and height. Needs at least 30 points.
  static trap.GeometryFit? fitGeometry(List<trap.TimedPoint> pts) => trap.fitGeometry(pts);

  /// The trap analysis of [scheme] over [list] (the web app's `trapStats`).
  static trap.TrapAnalysis trapAnalysis(List<Round> list, {required int scheme}) => trap.trapAnalysis(list, scheme);

  // findings

  /// A machine label for a sentence: "straight" for "0".
  static String angleLabel(String l) => trap.angleLabel(l);

  /// A height for a sentence: "1.75 m".
  static String heightLabel(double h) => trap.heightLabel(h);

  /// JavaScript Math.round: halves go up.
  static double jsRound(double x) => JSMath.round(x);

  /// Plain-language findings of a trap analysis, in the web app's wording.
  static List<String> findings(trap.TrapAnalysis a) => trap.findings(a);

  /// "+12 ms", "−8 ms", "0 ms" or "–".
  static String signedMs(double? v) => trap.signedMs(v);
}
