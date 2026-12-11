// Writes a backup of a large generated library, for the phone rows that need many rounds (phase A8 device checklist,
// row 11: gate A3 row 5 and gate A6 row 1). The rounds are those of the storage timing (`timingRounds`), so the
// list on the phone shows the same library the timing measured.
//
//   cd ligowsky_flutter/packages/trap_data
//   dart run tool/make_library.dart                       → ../../build/a8/LIGOWSKY-2000-rounds.trapbackup.json
//   dart run tool/make_library.dart <count> <file>
//
// The file is read back with `Backup.decode` before the tool ends, and the count is printed.

import 'dart:io';

import 'package:trap_data/src/backup.dart';
import 'package:trap_data/tools/storage_timing.dart';

void main(List<String> args) {
  final count = args.isEmpty ? 2000 : int.parse(args[0]);
  final file = File(args.length > 1 ? args[1] : '../../build/a8/LIGOWSKY-$count-rounds.trapbackup.json');
  final rounds = timingRounds(count);
  final text = Backup.encode(rounds, appVersion: 'android-a8-library');
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
  final back = Backup.decode(text);
  stdout.writeln(
    '${file.path}: ${rounds.length} rounds written, ${back.length} read back, '
    '${(text.length / 1024 / 1024).toStringAsFixed(1)} MB',
  );
  if (back.length != count) exitCode = 1;
}
