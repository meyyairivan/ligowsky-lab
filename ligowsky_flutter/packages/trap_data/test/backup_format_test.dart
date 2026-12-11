// Twin of Packages/TrapData/Tests/TrapDataTests/BackupFormatTests.swift.
//
// Backups must keep restoring whatever format name an earlier build wrote.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';

void main() {
  group('BackupFormatTests', () {
    test('testBackupWithAnOlderFormatNameStillRestores', () {
      final r = Round(id: 'old1', createdAt: '2026-11-01T07:00:00.000Z', date: '2026-11-01', startTime: '09:00');
      r.directions[0] = Direction.left;
      r.results[0] = TargetResult.hitFirst;
      final body = <String, Object?>{
        'app': 'earlier-build',
        'format': 'earlier-backup',
        'v': 1,
        'rounds': [
          {'id': r.id, 'doc': RoundDocument.document(r, now: DateTime.now())},
        ],
      };
      final rounds = Backup.decode(jsonEncode(body));
      expect([for (final x in rounds) x.id], ['old1']);
      expect(rounds.first.score, 1);
    });

    test('testNewBackupsUseTheLigowskyFormat', () {
      final data = Backup.encode([], appVersion: 'test');
      final any = jsonDecode(data) as Map<String, Object?>;
      expect(any['format'], 'ligowsky-backup');
    });
  });
}
