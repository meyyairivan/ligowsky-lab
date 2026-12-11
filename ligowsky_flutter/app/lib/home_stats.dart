// Port of Packages/TrapApp/Sources/TrapApp/HomeStats.swift. Pure Dart.

import 'package:trap_core/trap_core.dart';

/// The period filter of Home.
enum HomePeriod {
  /// The last 7 days.
  week('7D', 7, '7 days'),

  /// The last 30 days.
  month('30D', 30, '30 days'),

  /// The last 90 days.
  quarter('90D', 90, '90 days'),

  /// The last 365 days.
  year('12M', 365, '12 months'),

  /// Every round.
  all('All', null, 'all time');

  const HomePeriod(this.rawValue, this.days, this.spoken);

  /// The text on the control, and the stored value.
  final String rawValue;

  /// Days back from today; null for no limit.
  final int? days;

  /// The period in words.
  final String spoken;

  /// The period with this stored value, or null.
  static HomePeriod? fromRaw(String? raw) {
    for (final p in values) {
      if (p.rawValue == raw) return p;
    }
    return null;
  }
}

/// Training, competition or both.
enum HomeTypeFilter {
  /// Both.
  all('All'),

  /// Training rounds.
  training('Training'),

  /// Competition rounds.
  competition('Competition');

  const HomeTypeFilter(this.rawValue);

  /// The text on the control, the stored value, and the round's `type`.
  final String rawValue;

  /// True when [r] passes the filter.
  bool matches(Round r) => this == HomeTypeFilter.all || r.type == rawValue;

  /// The filter with this stored value, or null.
  static HomeTypeFilter? fromRaw(String? raw) {
    for (final t in values) {
      if (t.rawValue == raw) return t;
    }
    return null;
  }
}

/// Hits and targets of one station.
final class StationLine {
  /// Creates the line.
  const StationLine({required this.station, required this.hits, required this.targets});

  /// 1...5
  final int station;

  /// Targets hit.
  final int hits;

  /// Targets with a result.
  final int targets;

  /// Hits over targets, 0 with no targets.
  double get rate => targets > 0 ? hits / targets : 0;
}

/// Rounds, average and hits of one scheme.
final class SchemeLine {
  /// Creates the line.
  const SchemeLine({
    required this.scheme,
    required this.rounds,
    required this.averageScore,
    required this.hits,
    required this.targets,
  });

  /// Scheme number.
  final int scheme;

  /// Rounds shot on it.
  final int rounds;

  /// Mean score of its full rounds; null with none.
  final double? averageScore;

  /// Targets hit.
  final int hits;

  /// Targets with a result.
  final int targets;
}

/// What the athlete home dashboard shows (LIGOWSKY screen 06), from the rounds in the chosen period and type.
/// Scores, averages and the best round count full rounds only, as Analysis does; hit rates count every recorded
/// target.
final class HomeStats {
  /// Rounds in the period.
  int rounds = 0;

  /// Score of the newest full round.
  int? latestScore;

  /// Its date.
  String? latestDate;

  /// Best full round.
  int? personalBest;

  /// Targets hit.
  int hits = 0;

  /// Targets with a result.
  int targets = 0;

  /// Average score of the last 5, 10 and 20 full rounds; no entry when there are fewer.
  Map<int, double> lastAverages = {};

  /// One line per station, always five.
  List<StationLine> stations = [];

  /// One line per scheme shot.
  List<SchemeLine> schemes = [];

  /// Newest first, at most five.
  List<Round> recent = [];

  /// Hits over targets as "84.0%".
  String get hitRateText => Analysis.percent(hits, targets);

  /// The rolling averages shown.
  static const windows = [5, 10, 20];

  /// The dashboard for [all] rounds, filtered by [period] and [type].
  static HomeStats make(List<Round> all, {required HomePeriod period, required HomeTypeFilter type, DateTime? now}) {
    final t = (now ?? DateTime.now()).toLocal();
    final days = period.days;
    // the calendar's "same time, n days earlier", as Swift's `date(byAdding: .day, value: -n)`
    final from = days == null
        ? null
        : DateText.day(DateTime(t.year, t.month, t.day - days, t.hour, t.minute, t.second));
    final list = stableSorted(
      all.where((r) => r.recorded > 0 && type.matches(r) && (from == null || r.date.compareTo(from) >= 0)),
      (a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate > 0 : a.createdAt.compareTo(b.createdAt) > 0;
      },
    );
    final s = HomeStats()
      ..rounds = list.length
      ..recent = list.take(5).toList();
    final full = [
      for (final r in list)
        if (r.recorded == Round.targetCount) r,
    ];
    if (full.isNotEmpty) {
      s
        ..latestScore = full.first.score
        ..latestDate = full.first.date
        ..personalBest = full.map((r) => r.score).reduce((a, b) => a > b ? a : b);
    }
    for (final n in windows) {
      if (full.length >= n) s.lastAverages[n] = _averageScore(full.take(n))!;
    }

    final stationHits = List.filled(Round.stationCount, 0), stationTargets = List.filled(Round.stationCount, 0);
    for (final r in list) {
      for (var i = 0; i < Round.targetCount; i++) {
        final res = r.results[i];
        if (res == null) continue;
        final k = r.stationIndex(i);
        stationTargets[k] += 1;
        if (res.isHit) {
          stationHits[k] += 1;
          s.hits += 1;
        }
        s.targets += 1;
      }
    }
    s.stations = [
      for (var k = 0; k < Round.stationCount; k++)
        StationLine(station: k + 1, hits: stationHits[k], targets: stationTargets[k]),
    ];

    final numbers = {for (final r in list) r.scheme}.toList()..sort();
    s.schemes = [
      for (final n in numbers)
        () {
          final rs = [
            for (final r in list)
              if (r.scheme == n) r,
          ];
          final st = Analysis.stats(rs);
          return SchemeLine(
            scheme: n,
            rounds: rs.length,
            averageScore: _averageScore(rs.where((r) => r.recorded == Round.targetCount)),
            hits: st.hits,
            targets: st.targets,
          );
        }(),
    ];
    return s;
  }

  /// Mean score, null for no rounds.
  static double? _averageScore(Iterable<Round> rounds) {
    var sum = 0, count = 0;
    for (final r in rounds) {
      sum += r.score;
      count += 1;
    }
    return count == 0 ? null : sum / count;
  }
}
