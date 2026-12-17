// Gate A3, row 3: restore a backup file and export it again; compare the two files field for field.
// Used on the real Swift file (backup_fixture_test.dart) and, so the comparison itself is tested, on backups made
// by Dart (dart_only_test.dart).

import 'dart:convert';

import 'package:trap_data/trap_data.dart';

import 'stores.dart';

/// Document keys that are not compared: `updatedAt` is the time of the export, by design, and a backup made before
/// ADR-035 still holds the two chokes, which the app drops.
const notCompared = {'updatedAt', 'choke1', 'choke2'};

Map<String, Map<String, Object?>> _docsById(Object? backup, List<String> problems, String side) {
  final out = <String, Map<String, Object?>>{};
  final rows = backup is Map<String, Object?> ? backup['rounds'] : null;
  if (rows is! List<Object?>) {
    problems.add('$side: no "rounds" list');
    return out;
  }
  for (final row in rows) {
    final id = row is Map<String, Object?> ? row['id'] : null;
    final doc = row is Map<String, Object?> ? row['doc'] : null;
    if (id is! String || doc is! Map<String, Object?>) {
      problems.add('$side: a row is not { id, doc }');
    } else if (out.containsKey(id)) {
      problems.add('$side: id $id twice');
    } else {
      out[id] = doc;
    }
  }
  return out;
}

Map<String, Object?> _finalsById(Object? backup) {
  final list = backup is Map<String, Object?> ? backup['finals'] : null;
  return {
    if (list is List<Object?>)
      for (final f in list)
        if (f is Map<String, Object?>) '${f['id']}': f,
  };
}

/// Every difference between two backup files, as text; empty when they hold the same rounds and finals field for
/// field. Numbers are compared by value (24 equals 24.0); [notCompared] keys are left out.
List<String> compareBackups(String original, String exported) {
  final problems = <String>[];
  final a = jsonDecode(original), b = jsonDecode(exported);
  final docsA = _docsById(a, problems, 'original'), docsB = _docsById(b, problems, 'exported');
  for (final id in docsA.keys) {
    if (!docsB.containsKey(id)) problems.add('round $id is missing from the export');
  }
  for (final id in docsB.keys) {
    if (!docsA.containsKey(id)) problems.add('round $id is in the export only');
  }
  for (final MapEntry(key: id, value: docA) in docsA.entries) {
    final docB = docsB[id];
    if (docB == null) continue;
    for (final key in {...docA.keys, ...docB.keys}.difference(notCompared)) {
      if (!docA.containsKey(key)) {
        problems.add('round $id: key $key is in the export only (${jsonEncode(docB[key])})');
      } else if (!docB.containsKey(key)) {
        problems.add('round $id: key $key is missing from the export (was ${jsonEncode(docA[key])})');
      } else if (!jsonEquals(docA[key], docB[key])) {
        problems.add('round $id: $key was ${jsonEncode(docA[key])}, exported ${jsonEncode(docB[key])}');
      }
    }
  }
  final finalsA = _finalsById(a), finalsB = _finalsById(b);
  for (final id in {...finalsA.keys, ...finalsB.keys}) {
    final fa = finalsA[id], fb = finalsB[id];
    if (fa == null || fb == null) {
      problems.add('final $id is ${fa == null ? 'in the export only' : 'missing from the export'}');
    } else if (!jsonEquals(fa, fb)) {
      problems.add('final $id differs: was ${jsonEncode(fa)}, exported ${jsonEncode(fb)}');
    }
  }
  return problems;
}

/// How many rounds and finals a backup text holds.
({int rounds, int finals}) backupCounts(String text) {
  final any = jsonDecode(text);
  return (rounds: _docsById(any, [], '').length, finals: _finalsById(any).length);
}

/// Restores [text] into empty stores as the Settings screen does (decode, sanitise, one transaction; finals into
/// the finals store) and exports the library again.
Future<({String exported, ImportReport report})> restoreAndExport(
  String text, {
  required RoundRepository repo,
  required FinalsStore finals,
}) async {
  final report = await Importer.merge(Backup.decode(text), into: repo, policy: ImportPolicy.skipExisting);
  await finals.saveMany(Backup.decodeFinals(text));
  final any = jsonDecode(text);
  final appVersion = any is Map<String, Object?> && any['appVersion'] is String ? any['appVersion']! as String : '';
  final exported = Backup.encode(await repo.fetchAll(), finals: await finals.sorted(), appVersion: appVersion);
  return (exported: exported, report: report);
}
