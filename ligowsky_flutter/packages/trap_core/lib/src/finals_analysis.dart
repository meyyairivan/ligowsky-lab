// Port of Packages/TrapCore/Sources/TrapCore/FinalsAnalysis.swift.

import 'dart:math';

import 'analysis.dart';
import 'analysis_report.dart';
import 'direction.dart';
import 'finals_round.dart';
import 'shared.dart';

/// Analysis of one final or several, whatever the outcome (eliminated at 10, 15, 20, Bronze, Silver or Gold).
/// Only the targets actually shot count. Kept apart from `AnalysisReport`: finals never mix into the 25-target figures.
/// Rows reuse `SplitRow`/`ResultSplit` with `first` = hit and `lost` = lost (finals have one shot, no 2nd barrel).
final class FinalsAnalysis {
  /// The analysis of the finals in [list].
  factory FinalsAnalysis(List<FinalsRound> list) {
    final stage = [for (var k = 0; k < 5; k++) ResultSplit()];
    final dir = <Direction, ResultSplit>{};
    final stn = [for (var k = 0; k < 5; k++) ResultSplit()];
    final trap = <String, ResultSplit>{};
    final trapOrder = <String>[];
    var shot = 0, hits = 0, longest = 0;
    final finishCount = <String, int>{};
    for (final f in list) {
      var run = 0;
      for (var i = 0; i < FinalsRound.targetCount; i++) {
        final r = f.results[i];
        if (r == null) continue;
        final res = r ? TargetResult.hitFirst : TargetResult.lost;
        shot += 1;
        if (r) hits += 1;
        run = r ? run + 1 : 0;
        longest = max(longest, run);
        final s = i < 10 ? 0 : (i - 10) ~/ 5 + 1;
        stage[s].add(res);
        dir.putIfAbsent(f.direction(i), ResultSplit.new).add(res);
        stn[f.station(i) - 1].add(res);
        final m = f.machine(i);
        if (m != null) {
          final key = '${m.label} · ${JSText.number(m.height)} m';
          if (!trap.containsKey(key)) trapOrder.add(key);
          trap.putIfAbsent(key, ResultSplit.new).add(res);
        }
      }
      final label = f.finish?.position ?? 'In progress';
      finishCount[label] = (finishCount[label] ?? 0) + 1;
    }
    final only = list.length == 1 ? list[0] : null;
    return FinalsAnalysis._(
      finals: list.length,
      shot: shot,
      hits: hits,
      stages: [
        for (var k = 0; k < 5; k++)
          if (stage[k].targets > 0) SplitRow(label: stageLabels[k], split: stage[k]),
      ],
      byDirection: [
        for (final d in Direction.displayOrder)
          if (dir[d] != null) SplitRow(label: d.displayName, split: dir[d]!),
      ],
      byStation: [
        for (var k = 0; k < 5; k++)
          if (stn[k].targets > 0) SplitRow(label: 'St ${k + 1}', split: stn[k]),
      ],
      byTrap: stableSorted<SplitRow>(
        [for (final k in trapOrder) SplitRow(label: k, split: trap[k]!)],
        (a, b) =>
            a.split.hitRate != b.split.hitRate ? a.split.hitRate < b.split.hitRate : a.split.targets > b.split.targets,
      ),
      longestRun: longest,
      lostTargets: [
        if (only != null)
          for (var i = 0; i < FinalsRound.targetCount; i++)
            if (only.results[i] == false) i + 1,
      ],
      finishes: [
        for (final k in finishOrder)
          if (finishCount[k] != null) (label: k, count: finishCount[k]!),
      ],
    );
  }

  const FinalsAnalysis._({
    required this.finals,
    required this.shot,
    required this.hits,
    required this.stages,
    required this.byDirection,
    required this.byStation,
    required this.byTrap,
    required this.longestRun,
    required this.lostTargets,
    required this.finishes,
  });

  /// Finals in the list.
  final int finals;

  /// Targets shot.
  final int shot;

  /// Hits.
  final int hits;

  /// Hits in each stage reached: 1–10, 11–15, 16–20, 21–25, 26–30.
  final List<SplitRow> stages;

  /// Left, straight, right.
  final List<SplitRow> byDirection;

  /// Stations 1 to 5.
  final List<SplitRow> byStation;

  /// Trap shapes, worst hit rate first.
  final List<SplitRow> byTrap;

  /// Longest run of hits without a miss, within one final.
  final int longestRun;

  /// Target numbers lost (1-based), for a single final.
  final List<int> lostTargets;

  /// How each final ended, in finishing order: Gold, Silver, Bronze, 4th, 5th–6th, 7th–8th, In progress.
  final List<({String label, int count})> finishes;

  /// Hits over targets shot, 0 when none.
  double get hitRate => shot > 0 ? hits / shot : 0;

  /// Hits over targets shot, "93.3%".
  String get hitText => Analysis.percent(hits, shot);

  /// The five stages of a final.
  static const stageLabels = ['Targets 1–10', 'Targets 11–15', 'Targets 16–20', 'Targets 21–25', 'Targets 26–30'];

  /// The finishes, best first.
  static const finishOrder = ['Gold', 'Silver', 'Bronze', '4th', '5th–6th', '7th–8th', 'In progress'];

  /// The first row for which no other row is [before] it (Swift's `min(by:)`); null when [rows] is empty.
  static SplitRow? _first(Iterable<SplitRow> rows, bool Function(SplitRow a, SplitRow b) before) {
    SplitRow? result;
    for (final e in rows) {
      if (result == null || before(e, result)) result = e;
    }
    return result;
  }

  /// Plain-language notes for the shooter.
  List<String> get findings {
    final out = <String>[];
    if (shot <= 0) return out;
    out.add('Hit $hits of $shot ($hitText) over ${finals == 1 ? 'this final' : '$finals finals'}.');
    final worst = _first(stages, (a, b) => a.split.hitRate < b.split.hitRate);
    if (worst != null && stages.length > 1 && worst.split.lost > 0) {
      out.add('Weakest stage: ${worst.label.toLowerCase()}, ${worst.split.hitText} (${worst.split.lost} lost).');
    }
    final d = _first(byDirection.where((r) => r.split.lost > 0), (a, b) => a.split.hitRate < b.split.hitRate);
    if (d != null) {
      out.add('Most trouble going ${d.label.toLowerCase()}: ${d.split.lost} of ${d.split.targets} lost.');
    }
    final s = _first(byStation.where((r) => r.split.lost > 0), (a, b) => a.split.lost > b.split.lost);
    if (s != null) {
      out.add('Most misses at station ${s.label.substring(3)}: ${s.split.lost} of ${s.split.targets}.');
    }
    out.add('Longest run without a miss: $longestRun.');
    if (lostTargets.isNotEmpty) out.add('Lost targets: ${lostTargets.join(', ')}.');
    return out;
  }
}
