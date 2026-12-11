// Port of Packages/TrapData/Sources/TrapData/Schema.swift: the stored round and the schema versions, on drift
// (SQLite) where Swift uses SwiftData.

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' show AllowedArgumentCount, Database;
import 'package:trap_core/trap_core.dart';

import 'queries.dart';

/// The schema as a list of steps: step 1 creates the database, step n takes it from version n-1 to n.
///
/// ```
/// TABLE rounds
///   id          TEXT PRIMARY KEY  -- the web app's "r…" ids are kept so imports are idempotent
///   created_at  TEXT              -- ISO-8601 UTC; sorts as text = by time; list order
///   updated_at  TEXT              -- the document's `updatedAt`: the time of the last save
///   date        TEXT              -- yyyy-MM-dd local; filters and section headers
///   scheme      INTEGER           -- 1…10; filter for Analysis
///   type        TEXT              -- Training / Competition
///   session_id  TEXT              -- human id; uniqueness enforced in code (SessionID), not by the store
///   place       TEXT              -- range name for search and grouping
///   score       INTEGER           -- denormalised from the document for list rows
///   recorded    INTEGER           -- denormalised; 25 = full round
///   document    TEXT              -- the round itself, document v2 JSON (25 targets, times, levels, flags)
/// ```
///
/// Indexes: `created_at, id` (the list order, so a page is read off the index with no sort), and `date`, `score`, `recorded`, `place` as the phase asks. (SwiftData
/// on iOS 17 has the primary key only.)
///
/// Why not 25 target rows per round: every field change would be a migration, every list fetch a join, and
/// nothing in the app queries single targets across rounds except Analysis, which wants all of them anyway.
/// The document is the aggregate; the columns are the index.
///
/// When the table changes after the first release: add a step here with the next number and keep the earlier
/// steps as they are. `test/migration_test.dart` shows a step 2 being applied to a version 1 file.
final class TrapSchema {
  /// A schema of [steps]; its version is the number of the last step.
  const TrapSchema(this.steps);

  /// The SQL of each step, the first at index 0.
  final List<List<String>> steps;

  /// The schema version: the number of steps.
  int get version => steps.length;

  /// The schema of this release: version 1.
  static const current = TrapSchema([
    [
      '''
CREATE TABLE rounds (
  id TEXT NOT NULL PRIMARY KEY,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  date TEXT NOT NULL,
  scheme INTEGER NOT NULL,
  type TEXT NOT NULL,
  session_id TEXT NOT NULL,
  place TEXT NOT NULL,
  score INTEGER NOT NULL,
  recorded INTEGER NOT NULL,
  document TEXT NOT NULL
)''',
      'CREATE INDEX rounds_created_at ON rounds (created_at, id)',
      'CREATE INDEX rounds_date ON rounds (date)',
      'CREATE INDEX rounds_score ON rounds (score)',
      'CREATE INDEX rounds_recorded ON rounds (recorded)',
      'CREATE INDEX rounds_place ON rounds (place)',
    ],
  ]);
}

/// The database file was written by a newer version of the app than this one.
final class DatabaseTooNewError extends UserFacingError {
  /// The file has schema version [found]; this app knows up to [known].
  const DatabaseTooNewError({required this.found, required this.known});

  /// Schema version of the file.
  final int found;

  /// Newest schema version this app knows.
  final int known;

  @override
  String get message => 'The saved rounds were written by a newer version of ${AppConstants.displayName}.';

  @override
  String? get recovery => 'Update the app to open them.';
}

/// The SQLite database of the app. Only the drift repository uses it; the app sees `RoundRepository`.
///
/// The tables are written as SQL in [TrapSchema], not as generated drift table classes, so the package needs no
/// code generator (`drift_dev`, `build_runner` and what they bring).
final class TrapDatabase extends GeneratedDatabase {
  /// A database on [executor] with [schema]; tests pass their own of either.
  TrapDatabase(super.executor, {this.schema = TrapSchema.current});

  /// The database in [file], opened on a background isolate so a long import never holds up a frame.
  /// The file must be in app-private storage (gate A3, row 7).
  TrapDatabase.open(File file, {TrapSchema schema = TrapSchema.current})
    : this(NativeDatabase.createInBackground(file, setup: _setup), schema: schema);

  /// The database in [file] on the calling isolate; tests and tools.
  TrapDatabase.openHere(File file, {TrapSchema schema = TrapSchema.current})
    : this(NativeDatabase(file, setup: _setup), schema: schema);

  /// A throwaway database in memory; tests and previews.
  TrapDatabase.inMemory({TrapSchema schema = TrapSchema.current})
    : this(NativeDatabase.memory(setup: _setup), schema: schema);

  /// Name of the database file: "LIGOWSKY.sqlite".
  static const fileName = '${AppConstants.storeName}.sqlite';

  /// The database file in [folder].
  static File fileIn(Directory folder) => File('${folder.path}${Platform.pathSeparator}$fileName');

  /// Name of the SQL function behind the text search: `trap_contains(text, query)`.
  static const containsFunction = 'trap_contains';

  /// The steps this database is created and upgraded with.
  final TrapSchema schema;

  /// Runs on every new connection: the search function, and a write-ahead log so an entry is saved with one
  /// small append.
  static void _setup(Database db) {
    db.createFunction(
      functionName: containsFunction,
      argumentCount: const AllowedArgumentCount(2),
      deterministic: true,
      directOnly: false,
      function: (args) {
        final text = args[0], query = args[1];
        return text is String && query is String && SearchText.contains(text, query) ? 1 : 0;
      },
    );
    db.execute('PRAGMA journal_mode = WAL');
  }

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  int get schemaVersion => schema.version;

  /// Steps [from]+1 to [to] in one transaction: a step that fails leaves the file as it was, at its old version.
  Future<void> _run(int from, int to) => transaction(() async {
    for (var step = from; step < to; step++) {
      for (final sql in schema.steps[step]) {
        await customStatement(sql);
      }
    }
  });

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => _run(0, schema.version),
    onUpgrade: (m, from, to) {
      // drift calls this for a file with a higher version too; an older app must not touch a newer file
      if (from > to) throw DatabaseTooNewError(found: from, known: to);
      return _run(from, to);
    },
  );
}
