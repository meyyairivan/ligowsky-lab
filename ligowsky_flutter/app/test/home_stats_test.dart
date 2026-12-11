// Twin of `HomeStatsTests` in Packages/TrapApp/Tests/TrapAppTests/AuthAndHomeTests.swift: the same two tests under
// the same names. The other classes of that file test sign-in and come with phase A7.

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/home_stats.dart';
import 'package:trap_core/trap_core.dart';

void main() {
  final now = DateTime.parse('2026-11-06T12:00:00Z');

  test('testDemoRounds', () {
    final rounds = DemoMode.sampleRounds(now: now);
    final s = HomeStats.make(rounds, period: HomePeriod.all, type: HomeTypeFilter.all, now: now);
    final full = rounds.where((r) => r.recorded == Round.targetCount);
    expect(s.rounds, 15);
    expect(s.recent.length, 5);
    expect(s.personalBest, full.map((r) => r.score).reduce((a, b) => a > b ? a : b));
    expect([for (final l in s.stations) l.station], [1, 2, 3, 4, 5]);
    expect(s.stations.fold(0, (sum, l) => sum + l.targets), s.targets);
    expect(s.targets, rounds.fold(0, (sum, r) => sum + r.recorded));
    expect(s.lastAverages[5], isNotNull);
    expect(s.lastAverages[10], isNotNull);
    expect(s.lastAverages[20], isNull); // only 14 full rounds
    expect([for (final l in s.schemes) l.scheme], [2, 7]);
    expect(s.schemes.fold(0, (sum, l) => sum + l.rounds), 15);
  });

  test('testFilters', () {
    final rounds = DemoMode.sampleRounds(now: now);
    final week = HomeStats.make(rounds, period: HomePeriod.week, type: HomeTypeFilter.all, now: now);
    expect(week.rounds, lessThan(15));
    expect(week.rounds, greaterThan(0));
    final comp = HomeStats.make(rounds, period: HomePeriod.all, type: HomeTypeFilter.competition, now: now);
    expect(comp.rounds, rounds.where((r) => r.type == 'Competition').length);
    final empty = HomeStats.make([], period: HomePeriod.all, type: HomeTypeFilter.all, now: now);
    expect(empty.rounds, 0);
    expect(empty.targets, 0);
    expect(empty.personalBest, isNull);
    expect(empty.stations.length, Round.stationCount); // the card always shows five stations
  });

  // Dart only: the figures behind the tiles, on rounds built by hand.
  test('scores count full rounds, hit rates count every recorded target, newest first', () {
    Round round(String id, String date, {required int hits, int targets = Round.targetCount, int scheme = 2}) {
      final r = Round(id: id, createdAt: '${date}T08:00:00.000Z', date: date, startTime: '08:00')..scheme = scheme;
      for (var i = 0; i < targets; i++) {
        r.results[i] = i < hits ? TargetResult.hitFirst : TargetResult.lost;
      }
      return r;
    }

    final rounds = [
      round('a', '2026-11-01', hits: 20),
      round('b', '2026-11-03', hits: 24),
      round('c', '2026-11-05', hits: 5, targets: 10, scheme: 7), // unfinished
      round('d', '2026-10-01', hits: 25),
      round('e', '2026-11-04', hits: 0, targets: 0), // nothing recorded: not a round yet
    ];
    final s = HomeStats.make(rounds, period: HomePeriod.month, type: HomeTypeFilter.all, now: now);
    expect([for (final r in s.recent) r.id], ['c', 'b', 'a'], reason: '30 days back from 6 Nov leaves 1 Oct out');
    expect(s.latestScore, 24);
    expect(s.latestDate, '2026-11-03');
    expect(s.personalBest, 24);
    expect(s.hits, 49);
    expect(s.targets, 60);
    expect(s.hitRateText, '81.7%');
    expect(s.lastAverages, isEmpty);
    expect(s.schemes.length, 2);
    expect(s.schemes[0].averageScore, 22);
    expect(s.schemes[1].averageScore, isNull, reason: 'scheme 7 has no full round');
    expect(s.stations.first.rate, closeTo(10 / 12, 1e-9));
    final all = HomeStats.make(rounds, period: HomePeriod.all, type: HomeTypeFilter.all, now: now);
    expect(all.personalBest, 25);
  });
}
