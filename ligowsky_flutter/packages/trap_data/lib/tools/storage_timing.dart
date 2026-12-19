/// The timing of gate A3, row 5: 2,000 rounds, first page of summaries, search.
///
/// Not part of `trap_data.dart` and not used by the app's screens. Two callers: `test/timing_test.dart` on the PC
/// and `app/lib/storage_timing_main.dart` on a phone, so both measure the same thing.
library;

import 'package:trap_core/trap_core.dart';

import '../src/queries.dart';
import '../src/round_repository.dart';

/// [count] different rounds: valid, full or part recorded, spread over ranges, schemes and days.
List<Round> timingRounds(int count) {
  const places = ['Kongunadu (KRC)', 'Al Ain Range 2', 'Capri Range', 'Lonato', 'Åre skytte'];
  const order = [Direction.right, Direction.left, Direction.straight, Direction.right, Direction.left];
  final start = DateTime.utc(2021, 1, 1, 6);
  final out = <Round>[];
  for (var n = 0; n < count; n++) {
    final t = start.add(Duration(hours: 7 * n));
    final iso = DateText.iso(t);
    final r =
        Round(
            id: 'm${n.toString().padLeft(5, '0')}',
            createdAt: iso,
            date: iso.substring(0, 10),
            startTime: '09:${(n % 60).toString().padLeft(2, '0')}',
          )
          ..scheme = n % 10 + 1
          ..type = n % 7 == 0 ? 'Competition' : 'Training'
          ..place = places[n % places.length]
          ..shooter = 'Mohammad Tajudeen'
          ..startStation = n % 5 + 1
          ..temperature = 18.5 + n % 15
          ..humidity = 40.0 + n % 50
          ..notes = 'round $n';
    r.sessionId = '${r.date.replaceAll('-', '')}-${r.startTime.replaceAll(':', '')}-MT';
    final recorded = n % 9 == 0 ? 10 : Round.targetCount;
    // each station gets right, left, straight, right, left over its five visits, as the rule asks
    final seen = List.filled(Round.stationCount, 0);
    for (var i = 0; i < recorded; i++) {
      final first = 0.5 + ((i * 7 + n) % 40) / 100;
      final result = (i + n) % 6 == 0
          ? TargetResult.lost
          : ((i + n) % 5 == 0 ? TargetResult.hitSecond : TargetResult.hitFirst);
      r.directions[i] = order[seen[r.stationIndex(i)]++];
      r.results[i] = result;
      r.firstShot[i] = first;
      if (result != TargetResult.hitFirst) r.secondShot[i] = first + 0.35;
      r.callLevel[i] = -20.0 - i % 6;
      r.timerMic[i] = 'External microphone';
    }
    out.add(r);
  }
  return out;
}

/// What [measureStorage] found, in milliseconds.
final class StorageTiming {
  /// The readings.
  const StorageTiming({
    required this.rounds,
    required this.writeMs,
    required this.firstPageColdMs,
    required this.firstPageMs,
    required this.searchMs,
    required this.searchCountMs,
    required this.pageRows,
    required this.searchRows,
  });

  /// Budget of the first page, ms (gate A3, row 5).
  static const firstPageBudgetMs = 50.0;

  /// Budget of a search, ms (gate A3, row 5).
  static const searchBudgetMs = 100.0;

  /// Rounds in the repository.
  final int rounds;

  /// Writing all rounds with one `saveMany`.
  final double writeMs;

  /// The very first page fetch after the write.
  final double firstPageColdMs;

  /// The slowest of the page fetches that followed.
  final double firstPageMs;

  /// The slowest search (text in range name or session id, first page).
  final double searchMs;

  /// The slowest count of all rounds a search finds.
  final double searchCountMs;

  /// Rows in the page.
  final int pageRows;

  /// Rounds the search finds.
  final int searchRows;

  /// True when the first page and the search are inside their budgets, the cold fetch included.
  bool get insideBudget =>
      firstPageColdMs < firstPageBudgetMs && firstPageMs < firstPageBudgetMs && searchMs < searchBudgetMs;

  /// The readings as lines for a log, each starting with [label].
  List<String> lines(String label) {
    String ms(double v) => v.toStringAsFixed(1);
    final page =
        '$label: first page of $pageRows summaries: first fetch ${ms(firstPageColdMs)} ms, '
        'slowest of the next $repeats ${ms(firstPageMs)} ms (budget < ${ms(firstPageBudgetMs)} ms)';
    final search =
        '$label: search "al ain", first page: slowest of $repeats ${ms(searchMs)} ms; '
        'count of all $searchRows found: ${ms(searchCountMs)} ms (budget < ${ms(searchBudgetMs)} ms)';
    return [
      '$label: $rounds rounds written in ${ms(writeMs)} ms (one saveMany)',
      page,
      search,
      '$label: ${insideBudget ? 'inside' : 'OUTSIDE'} the budgets',
    ];
  }

  /// How often each fetch is repeated; the slowest run is the reading.
  static const repeats = 20;

  /// Rows of a page of the Rounds list.
  static const pageSize = 50;
}

/// Writes [count] rounds into the empty [repo] and times the first page of summaries and a search.
Future<StorageTiming> measureStorage(RoundRepository repo, {int count = 2000}) async {
  final watch = Stopwatch()..start();
  double lap() {
    final ms = watch.elapsedMicroseconds / 1000;
    watch
      ..reset()
      ..start();
    return ms;
  }

  final rounds = timingRounds(count);
  lap();
  await repo.saveMany(rounds);
  final writeMs = lap();
  final page = await repo.fetchSummaries(limit: StorageTiming.pageSize);
  final coldMs = lap();
  var pageMs = 0.0, searchMs = 0.0, countMs = 0.0, found = 0;
  final search = RoundFilter(text: 'al ain');
  for (var i = 0; i < StorageTiming.repeats; i++) {
    lap();
    await repo.fetchSummaries(limit: StorageTiming.pageSize);
    final a = lap();
    await repo.fetchSummaries(filter: search, limit: StorageTiming.pageSize);
    final b = lap();
    found = await repo.count(filter: search);
    final c = lap();
    if (a > pageMs) pageMs = a;
    if (b > searchMs) searchMs = b;
    if (c > countMs) countMs = c;
  }
  return StorageTiming(
    rounds: await repo.count(),
    writeMs: writeMs,
    firstPageColdMs: coldMs,
    firstPageMs: pageMs,
    searchMs: searchMs,
    searchCountMs: countMs,
    pageRows: page.length,
    searchRows: found,
  );
}
