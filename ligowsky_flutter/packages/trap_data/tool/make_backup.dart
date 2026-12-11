// Writes a backup file with the Dart code, for the Mac check of gate A3 row 4 (docs/android/mac-notes.md, item 8):
// the Swift app must restore it.
//
//   cd ligowsky_flutter/packages/trap_data
//   dart run tool/make_backup.dart            → ../../build/a3/dart-made.trapbackup.json
//
// In it: the seven golden rounds (read in place from the Swift package's fixtures), five generated rounds, and
// two finals, one won and one ended at target 15.

import 'dart:convert';
import 'dart:io';

import 'package:trap_core/trap_core.dart';
import 'package:trap_data/src/backup.dart';
import 'package:trap_data/tools/storage_timing.dart';

void main(List<String> args) {
  const fixture = '../../../Packages/TrapCore/Tests/TrapCoreTests/Fixtures/rounds.json';
  final golden = [
    for (final fx in (jsonDecode(File(fixture).readAsStringSync()) as List<Object?>).cast<Map<String, Object?>>())
      RoundDocument.round(
        (fx['round']! as Map<String, Object?>)['id']! as String,
        fx['round']! as Map<String, Object?>,
      ),
  ];
  final gold = FinalsRound(id: 'fdart1', createdAt: '2026-11-13T10:00:00.000Z', date: '2026-11-13', startTime: '10:00')
    ..sessionId = '20261113-1000-MT'
    ..startPosition = 7
    ..place = 'Kongunadu (KRC)'
    ..field = 2
    ..temperature = 21.5
    ..shooter = 'Mohammad Tajudeen'
    ..started = true;
  for (var i = 0; i < FinalsRound.targetCount; i++) {
    gold.record(hit: i % 7 != 3);
    if (gold.pendingStage != null && gold.pendingStage! < FinalsRound.targetCount) gold.continueFinal();
  }
  gold.finishFinal(gold: true);
  final out15 = FinalsRound(id: 'fdart2', createdAt: '2026-11-14T10:00:00.000Z', date: '2026-11-14', startTime: '15:30')
    ..sessionId = '20261114-1530-MT'
    ..started = true;
  for (var i = 0; i < 15; i++) {
    out15.record(hit: i.isEven);
    if (out15.pendingStage == 10) out15.continueFinal();
  }
  out15.eliminate();

  final rounds = [...golden, ...timingRounds(5)];
  final text = Backup.encode(rounds, finals: [gold, out15], appVersion: 'android-a3');
  final file = File(args.isEmpty ? '../../build/a3/dart-made.trapbackup.json' : args.first);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
  stdout.writeln('${file.path}: ${rounds.length} rounds, 2 finals, ${text.length} characters');
  stdout.writeln('rounds: ${[for (final r in rounds) r.id].join(' ')}');
  stdout.writeln(
    'finals: ${gold.id} ${gold.finish?.position} ${gold.hits}/30, ${out15.id} ${out15.finish?.position} ${out15.hits}/15',
  );
}
