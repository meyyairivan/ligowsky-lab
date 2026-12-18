// The logic of Packages/TrapApp/Sources/TrapApp/AnalysisScreen.swift that is not a view: `AnalysisKind`,
// `AnalysisFilters`, the scope of the finals tab, the break note and the detail line of a one-round report.
// Pure Dart.

import 'package:trap_core/trap_core.dart';

import 'app_settings.dart';

/// What the Analysis tab is showing.
enum AnalysisKind {
  /// Training and Competition rounds.
  rounds('Training & Competition'),

  /// Finals: kept apart, with their own analysis.
  finals('Finals');

  const AnalysisKind(this.title);

  /// The name on the picker.
  final String title;
}

/// Which finals the finals tab covers.
final class FinalsScope {
  const FinalsScope._(this.latest, this.id);

  /// The latest [n] finals.
  const FinalsScope.latest(int n) : this._(n, null);

  /// One final by id.
  const FinalsScope.one(String id) : this._(null, id);

  /// Every final.
  static const all = FinalsScope._(null, null);

  /// How many, for the latest finals; else null.
  final int? latest;

  /// The final's id, for one final; else null.
  final String? id;

  /// The finals of [all] (newest first) in this scope.
  List<FinalsRound> apply(List<FinalsRound> all) {
    final n = latest, one = id;
    if (n != null) return all.take(n).toList();
    if (one != null) {
      return [
        for (final f in all)
          if (f.id == one) f,
      ];
    }
    return all;
  }

  /// "All finals · 6", "Latest 3 finals", "One final · 13-11-2026 | 10:00am | KRC".
  String title(List<FinalsRound> all) {
    final n = latest, one = id;
    if (n != null) return 'Latest $n finals';
    if (one != null) {
      for (final f in all) {
        if (f.id == one) return 'One final · ${f.displayTitle.isEmpty ? f.date : f.displayTitle}';
      }
      return 'One final';
    }
    return 'All finals · ${all.length}';
  }

  @override
  bool operator ==(Object other) => other is FinalsScope && other.latest == latest && other.id == id;

  @override
  int get hashCode => Object.hash(latest, id);
}

/// Grouping helpers for the Analysis filters.
abstract final class AnalysisFilters {
  /// A range as one label: trimmed, so "KRC " and "KRC" are one range.
  static String key(String place) {
    final p = SwiftText.trimSpaces(place);
    return p.isEmpty ? 'No range' : p;
  }

  /// Ranges in name order, no repeats.
  static List<String> ranges(Iterable<String> places) => ({for (final p in places) key(p)}.toList()..sort());

  /// Hit / 2nd / lost per group, groups in name order.
  static List<SplitRow> split(List<Round> list, String Function(Round r) group) {
    final acc = <String, ResultSplit>{};
    for (final r in list) {
      for (final res in r.results) {
        if (res != null) acc.putIfAbsent(group(r), ResultSplit.new).add(res);
      }
    }
    return [for (final k in acc.keys.toList()..sort()) SplitRow(label: k, split: acc[k]!)];
  }

  /// Rounds that pass the range and type filters, before the all / latest / one-round scope.
  static List<Round> base(List<Round> rounds, {String? range, String? type}) => [
    for (final r in rounds)
      if ((range == null || key(r.place) == range) && (type == null || r.type == type)) r,
  ];

  /// The scheme of the trap sections: the picked one when the chosen rounds have it, else the one most of them use.
  static int scheme(List<Round> chosen, int? picked) {
    if (picked != null && Analysis.schemeCounts(chosen).containsKey(picked)) return picked;
    return Analysis.dominantScheme(chosen) ?? Schemes.defaultScheme;
  }

  /// The break-distance model, or null when break distances are off.
  static BreakDistanceModel? breakModel(AppSettings settings) =>
      settings.breakDistance.enabled ? BreakDistanceModel(settings: settings.breakDistance) : null;

  /// How break distances are estimated; null when they are off.
  static String? breakNote(AppSettings settings) {
    final b = settings.breakDistance;
    if (!b.enabled) return null;
    return 'Shot times are call to shot, less your timing offset. Break distances are estimates from the shot time '
        'with the break-distance model: timing offset ${b.timingOffsetMs.truncate()} '
        'ms, clay ${b.claySpeed.truncate()} m/s, shot ${b.shotSpeed.truncate()} m/s, size ${b.shotSize.rawValue}. '
        'Change them in Timer, Break distance.';
  }

  /// For one round, the line the 7.1 report prints under the name.
  static List<String> details(List<Round> list) {
    if (list.length != 1) return const [];
    final r = list.first;
    final sky = Sky.fromRaw(r.sky), wind = Wind.fromRaw(r.wind);
    final t = r.temperature, h = r.humidity;
    return [
      [
        r.displayTitle.isEmpty ? r.date : r.displayTitle,
        r.type,
        'Scheme ${r.scheme}',
        '${r.score}/${r.recorded}',
        if (sky != null) sky.displayName,
        if (t != null) '${JSText.number(t)} °C',
        if (h != null) '${JSText.number(h)} % humidity',
        if (wind != null) '${wind.displayName.toLowerCase()} wind',
      ].join(' · '),
    ];
  }
}
