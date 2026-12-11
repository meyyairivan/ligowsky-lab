// Twin of Packages/TrapCore/Tests/TrapCoreTests/FinalsRoundTests.swift (7 tests: 5 in FinalsRoundTests,
// 2 in FinalsAnalysisTests).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

FinalsRound _final(int start) {
  final f = FinalsRound(id: 'f', createdAt: '', date: '2026-11-13', startTime: '10:00');
  f.startPosition = start;
  f.started = true;
  return f;
}

var _ids = 0;

FinalsRound _shot({required Set<int> lost, required int through, required void Function(FinalsRound f) finish}) {
  final f = FinalsRound(id: 'final-${_ids++}', createdAt: '', date: '2026-11-13', startTime: '10:00');
  f.started = true;
  while (f.shot < through) {
    f.record(hit: !lost.contains(f.shot));
    if (f.pendingStage != null && f.shot < through) f.continueFinal();
  }
  finish(f);
  return f;
}

int _count(Iterable<Direction> d, Direction which) => d.where((x) => x == which).length;

void main() {
  group('FinalsRoundTests', () {
    test('testStationsFromEveryStartingPosition', () {
      expect([for (var i = 0; i < 6; i++) _final(3).station(i)], [3, 4, 5, 1, 2, 3]);
      for (var p = 6; p <= 8; p++) {
        expect([for (var i = 0; i < 6; i++) _final(p).station(i)], [1, 2, 3, 4, 5, 1], reason: 'waiting position $p');
      }
    });

    test('testDirectionsFollowTheTable', () {
      final f = _final(1);
      final codes = [for (var i = 0; i < 30; i++) f.direction(i).rawValue].join();
      // targets 1-5 first visits, 6-10 second visits, then R L S R L per block of 5
      expect(
        codes,
        'RLSRL'
        'LRSLR'
        'RLSRL'
        'RLSRL'
        'RLSRL'
        'RLSRL',
      );
      for (var start = 1; start <= 8; start++) {
        final g = _final(start);
        final first10 = [for (var i = 0; i < 10; i++) g.direction(i)];
        expect(_count(first10, Direction.right), 4);
        expect(_count(first10, Direction.left), 4);
        expect(_count(first10, Direction.straight), 2);
        for (var block = 10; block < 30; block += 5) {
          final d = [for (var i = block; i < block + 5; i++) g.direction(i)];
          expect([_count(d, Direction.right), _count(d, Direction.left), _count(d, Direction.straight)], [2, 2, 1]);
        }
      }
    });

    test('testStagesEliminationAndUndo', () {
      final f = _final(7);
      for (var k = 0; k < 10; k++) {
        f.record(hit: k != 3);
      }
      expect(f.shot, 10);
      expect(f.pendingStage, 10);
      expect(f.current, isNull);
      f.record(hit: true);
      expect(f.shot, 10, reason: 'no shot while a stage waits');
      f.continueFinal();
      expect(f.current, 10);
      for (var k = 0; k < 5; k++) {
        f.record(hit: true);
      }
      f.eliminate();
      expect(f.finish, const FinalsFinish.eliminated(after: 15));
      expect(f.finish?.position, '5th–6th');
      expect(f.hits, 14);
      f.undo();
      expect(f.finish, isNull);
      f.undo();
      expect(f.shot, 14);
      f.undo();
      expect(f.shot, 13);
    });

    test('testMedalsAfterThirty', () {
      final f = _final(2);
      for (final stage in FinalsRound.stageEnds) {
        while (f.shot < stage) {
          f.record(hit: true);
        }
        if (stage < 30) f.continueFinal();
      }
      expect(f.pendingStage, 30);
      f.eliminate();
      expect(f.finish, isNull, reason: 'no elimination at 30, only Gold or Silver');
      f.finishFinal(gold: true);
      expect(f.finish?.position, 'Gold');
      expect(f.hits, 30);
    });

    test('testCodableRoundTrip', () {
      final f = _final(8);
      f.place = 'Kongunadu (KRC)';
      f.sessionId = '20261113-1000-MT';
      f.record(hit: true);
      f.record(hit: false);
      final back = FinalsRound.fromJson(jsonDecode(jsonEncode(f.toJson())) as Map<String, Object?>);
      expect(back, f);
      expect(back.displayTitle, '13-11-2026 | 10:00am | KRC');
    });
  });

  group('FinalsAnalysisTests', () {
    test('testOneFinalEveryStage', () {
      final f = _shot(lost: {3, 12}, through: 30, finish: (f) => f.finishFinal(gold: false));
      final a = FinalsAnalysis([f]);
      expect(a.shot, 30);
      expect(a.hits, 28);
      expect([for (final s in a.stages) s.split.targets], [10, 5, 5, 5, 5]);
      expect([for (final s in a.stages) s.split.lost], [1, 1, 0, 0, 0], reason: 'target 4 in 1–10, target 13 in 11–15');
      expect(a.byDirection.fold<int>(0, (n, r) => n + r.split.targets), 30);
      expect([for (final s in a.byStation) s.split.targets], [6, 6, 6, 6, 6]);
      expect(a.lostTargets, [4, 13]);
      expect(a.longestRun, 17);
      expect([for (final x in a.finishes) x.label], ['Silver']);
      expect(a.findings, isNotEmpty);
    });

    test('testEliminatedEarlyAndSeveralFinals', () {
      final out = _shot(lost: {0, 5}, through: 10, finish: (f) => f.eliminate());
      expect(FinalsAnalysis([out]).stages.length, 1);
      final gold = _shot(lost: {}, through: 30, finish: (f) => f.finishFinal(gold: true));
      final bronze = _shot(lost: {20}, through: 25, finish: (f) => f.eliminate());
      final all = FinalsAnalysis([out, gold, bronze]);
      expect(all.finals, 3);
      expect(all.shot, 65);
      expect(all.hits, 62);
      expect([for (final x in all.finishes) x.label], ['Gold', 'Bronze', '7th–8th']);
      expect(all.lostTargets, isEmpty, reason: 'lost list is for one final only');
      expect(all.longestRun, 30);
    });
  });
}
