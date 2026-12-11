// Port of Packages/TrapData/Sources/TrapData/Backup.swift.

import 'dart:convert';

import 'package:trap_core/trap_core.dart';
import 'package:trap_io/trap_io.dart';

import 'round_repository.dart';

/// Why a file was not read as a backup. The texts are the ones the Swift Settings screen shows.
final class BackupError extends UserFacingError {
  const BackupError._(this.message);

  /// The file is not JSON text.
  static const notABackup = BackupError._('That file is not a ${AppConstants.displayName} backup or round export.');

  /// The file is over [Backup.maxBytes].
  static const tooLarge = BackupError._('That file is larger than any backup (over 50 MB).');

  /// The file could not be opened or read.
  static const unreadable = BackupError._('The file could not be opened.');

  @override
  final String message;
}

/// Full-library backup: every round as its document v2, in one JSON file the shooter keeps.
abstract final class Backup {
  /// [decode] does not check this string, so a backup with any older format name still restores.
  static const format = 'ligowsky-backup';

  /// Version of the backup layout.
  static const version = 1;

  /// File name ending of a backup.
  static const fileExtension = 'trapbackup.json';

  /// Largest file read as a backup: 50 MB, the limit of the Swift import screen.
  static const maxBytes = 50 * 1048576;

  /// Deepest nesting [Importer.rounds] follows; `JSONSerialization`, which the Swift app reads with, stops at 512.
  static const maxDepth = 512;

  /// The backup of [rounds] as JSON text (Swift returns the same text as UTF-8 data).
  ///
  /// Finals go under their own `finals` key; the `rounds` part is unchanged, and older versions of the app, which
  /// read only `rounds`, ignore them. Throws [RoundDocumentError.notEncodable] when a round or final holds a value
  /// JSON has no form for.
  static String encode(
    List<Round> rounds, {
    List<FinalsRound> finals = const [],
    DateTime? now,
    required String appVersion,
  }) {
    final t = now ?? DateTime.now();
    final body = <String, Object?>{
      'app': AppConstants.exportName,
      'format': format,
      'v': version,
      'appVersion': appVersion,
      'exported': DateText.iso(t),
      'count': rounds.length,
      'rounds': [
        for (final r in rounds) {'id': r.id, 'doc': RoundDocument.document(r, now: t)},
      ],
    };
    if (finals.isNotEmpty) body['finals'] = [for (final f in finals) f.toJson()];
    return RoundDocument.jsonText(body, pretty: true);
  }

  /// The name the backup file gets: "LIGOWSKY-LAB-backup-2026-11-20.trapbackup.json" (Swift: `BackupFile.filename`).
  static String fileName({DateTime? now}) =>
      '${AppConstants.exportName}-backup-${DateText.day(now ?? DateTime.now())}.$fileExtension';

  /// The finals in a backup; none in older backups or other shapes. Broken entries are skipped.
  static List<FinalsRound> decodeFinals(String text) {
    final Object? any;
    try {
      any = jsonDecode(_withoutMark(text));
    } on FormatException {
      return [];
    }
    if (any is! Map<String, Object?>) return [];
    final list = any['finals'];
    if (list is! List<Object?>) return [];
    final out = <FinalsRound>[];
    for (final item in list) {
      if (item is! Map<String, Object?> || !_swiftWouldDecode(item)) continue;
      final f = FinalsRound.fromJson(item);
      if (f.startPosition < FinalsRound.firstStartPosition || f.startPosition > FinalsRound.lastStartPosition) {
        f.startPosition = 1;
      }
      f.place = SwiftText.prefix(f.place, Validation.textLimit);
      f.notes = SwiftText.prefix(f.notes, Validation.notesLimit);
      f.shooter = SwiftText.prefix(f.shooter, Validation.textLimit);
      out.add(f);
    }
    return out;
  }

  /// True when Swift's `JSONDecoder` would read [m] as a `FinalsRound` with 30 results: every key that is not
  /// optional is there with its type. `FinalsRound.fromJson` alone is more tolerant, and a final the iPhone would
  /// skip must not appear on Android.
  static bool _swiftWouldDecode(Map<String, Object?> m) {
    bool whole(Object? v) => v is int || (v is double && JSMath.exactInt(v) != null);
    bool optional(String k, bool Function(Object? v) ok) => m[k] == null || ok(m[k]);
    const texts = ['id', 'createdAt', 'date', 'startTime', 'sessionId', 'place', 'sky', 'wind', 'shooter', 'notes'];
    if (!texts.every((k) => m[k] is String)) return false;
    if (!whole(m['startPosition']) || !whole(m['scheme']) || m['started'] is! bool) return false;
    final results = m['results'], cleared = m['cleared'];
    if (results is! List<Object?> || results.length != FinalsRound.targetCount) return false;
    if (!results.every((v) => v == null || v is bool)) return false;
    if (cleared is! List<Object?> || !cleared.every(whole)) return false;
    if (!optional('field', whole)) return false;
    if (!optional('temperature', (v) => v is num && v.isFinite)) return false;
    if (!optional('humidity', (v) => v is num && v.isFinite)) return false;
    return optional('finish', (v) => FinalsFinish.fromJson(v) != null);
  }

  /// Reads a backup, a plain list of rows, or the 7.x browser cache. Unknown rows are skipped, never fatal.
  /// Throws [BackupError.notABackup] when [text] is not JSON.
  static List<Round> decode(String text) {
    final Object? any;
    try {
      any = jsonDecode(_withoutMark(text));
    } on FormatException {
      throw BackupError.notABackup;
    }
    return Importer.rounds(any);
  }

  /// The text of a file's bytes: UTF-8, with or without a byte order mark.
  /// Throws [BackupError.tooLarge] over [maxBytes] and [BackupError.notABackup] when the bytes are not UTF-8.
  static String text(List<int> bytes) {
    if (bytes.length > maxBytes) throw BackupError.tooLarge;
    try {
      return _withoutMark(utf8.decode(bytes));
    } on FormatException {
      throw BackupError.notABackup;
    }
  }

  /// The text of [file], for [decode] and [decodeFinals]. The size is checked before the file is read.
  /// Throws [BackupError.tooLarge], [BackupError.notABackup] or [BackupError.unreadable].
  static Future<String> read(File file) async {
    final List<int> bytes;
    try {
      if (await file.length() > maxBytes) throw BackupError.tooLarge;
      bytes = await file.readAsBytes();
    } on FileSystemException {
      throw BackupError.unreadable;
    }
    return text(bytes);
  }

  static String _withoutMark(String s) => s.startsWith('﻿') ? s.substring(1) : s;
}

/// Merge policy when importing into an existing library.
enum ImportPolicy {
  /// A round already in the library is kept as it is.
  skipExisting,

  /// A round already in the library is replaced by the imported one.
  replaceExisting,
}

/// What an import did (Swift: `Importer.ImportReport`).
final class ImportReport {
  /// Rounds that were not in the library and were written.
  int added = 0;

  /// Rounds that were in the library and were replaced.
  int replaced = 0;

  /// Rounds that were in the library and were kept.
  int skipped = 0;

  /// Rounds that were written but carry problems the shooter should look at, by round id.
  final Map<String, List<ValidationIssue>> issues = {};

  /// One line for the screen.
  String get summary {
    var s = '$added added, $replaced replaced, $skipped already present.';
    if (issues.isNotEmpty) s += ' ${issues.length} with values to check.';
    return s;
  }
}

/// Accepts every shape the old app ever produced:
/// - this app's backup `{ "format": "ligowsky-backup", "rounds": [ { id, doc } ] }`, whatever its format name
/// - a Supabase export of the `rounds` table: `[ { id, uid, doc, ... } ]`
/// - the 7.x browser rounds cache: `{ "<uid>": [ { id, uid, doc } ] }`
/// - the 7.x pending queue: `{ "<id>": { id, uid, doc, at } }`
/// - a single document, or a list of documents, with an `id` field
abstract final class Importer {
  /// The rounds found in parsed JSON (Swift: `rounds(fromJSONObject:)`). Each id once, the first one found.
  static List<Round> rounds(Object? any) {
    final out = <Round>[];
    void take(Map<String, Object?> row) {
      final id = row['id'], doc = row['doc'];
      if (id is! String) return;
      if (doc is Map<String, Object?>) {
        out.add(RoundDocument.round(id, doc)..uid = ''); // no accounts in this app
      } else if (row.containsKey('dirs') || row.containsKey('res') || row.containsKey('date')) {
        out.add(RoundDocument.round(id, row)..uid = '');
      }
    }

    void walk(Object? v, int depth) {
      if (depth > Backup.maxDepth) return;
      if (v is List<Object?>) {
        for (final e in v) {
          walk(e, depth + 1);
        }
        return;
      }
      if (v is! Map<String, Object?>) return;
      final rows = v['rounds'];
      if (rows is List<Object?>) {
        for (final e in rows) {
          walk(e, depth + 1);
        }
        return;
      }
      if (v.containsKey('id')) {
        take(v);
        return;
      }
      for (final value in v.values) {
        walk(value, depth + 1); // cache and pending shapes: values are rows or lists of rows
      }
    }

    walk(any, 0);
    final seen = <String>{};
    return [
      for (final r in out)
        if (seen.add(r.id)) r,
    ];
  }

  /// Rounds are sanitised on the way in; structural problems are reported, not fatal. The write is one transaction.
  static Future<ImportReport> merge(
    List<Round> rounds, {
    required RoundRepository into,
    required ImportPolicy policy,
  }) async {
    final report = ImportReport();
    final toWrite = <Round>[];
    final existing = {for (final e in await into.sessionIdentifiers()) e.id}; // ids only, no document decoding
    for (final raw in rounds) {
      final r = Validation.sanitized(raw);
      final issues = Validation.issues(r);
      if (issues.isNotEmpty) report.issues[r.id] = issues;
      if (existing.contains(r.id)) {
        if (policy == ImportPolicy.replaceExisting) {
          toWrite.add(r);
          report.replaced += 1;
        } else {
          report.skipped += 1;
        }
      } else {
        toWrite.add(r);
        report.added += 1;
      }
    }
    await into.saveMany(toWrite);
    return report;
  }
}
