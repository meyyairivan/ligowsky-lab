// Gate A3, row 3: a backup file made by the Swift app restores, and exporting it again gives the same rounds
// field for field.
//
// The file is the owner's to supply: Tools/backup-fixtures/*.json (see the README there). While the folder holds
// no backup this test FAILS, and the row is open; tool/ci.sh leaves the test out until a file is there and prints
// that it did. Run it alone with:  flutter test --tags swift-backup

@Tags(['swift-backup'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_data/trap_data.dart';

import 'support/backup_compare.dart';
import 'support/stores.dart';

/// Where the Swift-made backups are, relative to the package folder (where `flutter test` runs).
const backupFolder = '../../../Tools/backup-fixtures';

List<File> _backups() {
  final dir = Directory(backupFolder);
  if (!dir.existsSync()) return [];
  return [
    for (final f in dir.listSync().whereType<File>())
      if (f.path.toLowerCase().endsWith('.json')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
}

void main() {
  final files = _backups();

  test('Tools/backup-fixtures holds a backup made by the Swift app', () {
    if (files.isEmpty) {
      fail(
        'Gate A3 row 3 is OPEN: there is no backup file in ${Directory(backupFolder).absolute.path}.\n'
        'On the iPhone or the iOS simulator: Settings → Back up all rounds, with at least one full round and one '
        'final in the library. Put the .trapbackup.json file in Tools/backup-fixtures/ and run this test again.',
      );
    }
  });

  for (final file in files) {
    final name = file.uri.pathSegments.last;
    for (final store in stores) {
      test('$name restores into ${store.name} and exports the same rounds field for field', () async {
        final text = await Backup.read(file);
        final counts = backupCounts(text);
        expect(counts.rounds + counts.finals, greaterThan(0), reason: '$name holds no round and no final');
        final repo = await store.open();
        final result = await restoreAndExport(text, repo: repo, finals: InMemoryFinalsStore());
        // ignore: avoid_print
        print(
          '$name → ${store.name}: ${counts.rounds} rounds, ${counts.finals} finals; ${result.report.summary} '
          '${result.report.issues.length} rounds with issues',
        );
        expect(result.report.added, counts.rounds, reason: 'every round of the file is restored');
        expect(await repo.count(), counts.rounds);
        final differences = compareBackups(text, result.exported);
        expect(differences, isEmpty, reason: differences.join('\n'));
        expect(backupCounts(result.exported), counts);
      });
    }
  }
}
