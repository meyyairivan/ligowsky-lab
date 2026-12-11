// Gate A3, row 5, on this machine: 2,000 rounds, first page of summaries under 50 ms, search under 100 ms.
//
// The row asks for a mid-range phone. This test is the same measurement on whatever runs it (the PC, CI) and is
// recorded as that; the phone runs it from the app:
//   cd ligowsky_flutter/app && flutter run --release -t lib/storage_timing_main.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_data/tools/storage_timing.dart';
import 'package:trap_data/trap_data.dart';

import 'support/stores.dart';

void main() {
  final machine = '${Platform.operatingSystem} ${Platform.localHostname.isEmpty ? '' : '(this PC)'}'.trim();

  test('2,000 rounds in a database file: first page < 50 ms, search < 100 ms', () async {
    final file = TrapDatabase.fileIn(tempFolder('timing'));
    final repo = DriftRoundRepository(TrapDatabase.open(file));
    addTearDown(repo.close);
    final t = await measureStorage(repo);
    // ignore: avoid_print
    print(t.lines('A3 timing, drift file, $machine, not a phone').join('\n'));
    // ignore: avoid_print
    print('A3 timing: database file ${(file.lengthSync() / 1048576).toStringAsFixed(1)} MB for ${t.rounds} rounds');
    expect(t.rounds, 2000);
    expect(t.pageRows, StorageTiming.pageSize);
    expect(t.searchRows, 400);
    expect(t.firstPageColdMs, lessThan(StorageTiming.firstPageBudgetMs));
    expect(t.firstPageMs, lessThan(StorageTiming.firstPageBudgetMs));
    expect(t.searchMs, lessThan(StorageTiming.searchBudgetMs));
    expect(t.searchCountMs, lessThan(StorageTiming.searchBudgetMs));
  });

  test('2,000 rounds in memory (tests and previews): the same questions', () async {
    final t = await measureStorage(InMemoryRoundRepository());
    // ignore: avoid_print
    print(t.lines('A3 timing, in memory, $machine, not a phone').join('\n'));
    expect(t.rounds, 2000);
    expect(t.searchRows, 400);
  });
}
