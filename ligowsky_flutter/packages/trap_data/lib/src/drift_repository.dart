// Port of Packages/TrapData/Sources/TrapData/SwiftDataRepository.swift and of the
// `extension SwiftDataRoundRepository` in Queries.swift, on drift (SQLite).

import 'package:drift/drift.dart';
import 'package:trap_core/trap_core.dart';

import 'queries.dart';
import 'round_repository.dart';
import 'schema.dart';

/// The schema, with the repository: on the web both are left out (see `web_unavailable.dart`).
export 'schema.dart';

/// The on-device repository.
final class DriftRoundRepository implements RoundRepository {
  /// A repository on [db]. Whoever opens the database closes it ([close]).
  DriftRoundRepository(this.db);

  /// The database.
  final TrapDatabase db;

  /// Closes the database.
  Future<void> close() => db.close();

  static const _summaryColumns = 'id, created_at, date, scheme, type, session_id, place, score, recorded';
  static const _newestFirst = 'ORDER BY created_at DESC, id DESC';

  /// Insert or replace one row. The document is encoded here, so a round that is not valid JSON throws before
  /// anything is written for it; `updated_at` is the document's `updatedAt`.
  Future<void> _put(Round r) async {
    final doc = RoundDocument.document(r, now: DateTime.now());
    final text = RoundDocument.jsonText(doc);
    await db.customStatement(
      'INSERT INTO rounds (id, created_at, updated_at, date, scheme, type, session_id, place, score, recorded, '
      'document) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT (id) DO UPDATE SET created_at = excluded.created_at, updated_at = excluded.updated_at, '
      'date = excluded.date, scheme = excluded.scheme, type = excluded.type, session_id = excluded.session_id, '
      'place = excluded.place, score = excluded.score, recorded = excluded.recorded, document = excluded.document',
      [r.id, r.createdAt, doc['updatedAt'], r.date, r.scheme, r.type, r.sessionId, r.place, r.score, r.recorded, text],
    );
  }

  static Round? _round(QueryRow row) {
    try {
      return RoundDocument.roundFromJson(row.read<String>('id'), row.read<String>('document'));
    } on FormatException {
      return null; // a row whose document cannot be read is left out, as in Swift (`try? $0.round()`)
    }
  }

  @override
  Future<List<Round>> fetchAll() async {
    final rows = await db.customSelect('SELECT id, document FROM rounds $_newestFirst').get();
    return [for (final row in rows) ?_round(row)];
  }

  @override
  Future<Round?> fetch(String id) async {
    final row = await db
        .customSelect('SELECT id, document FROM rounds WHERE id = ?', variables: [Variable<String>(id)])
        .getSingleOrNull();
    return row == null ? null : _round(row);
  }

  @override
  Future<void> save(Round round) => _put(round);

  @override
  Future<void> delete(String id) => db.customStatement('DELETE FROM rounds WHERE id = ?', [id]);

  @override
  Future<void> deleteAll() => db.customStatement('DELETE FROM rounds');

  /// Column fetch only: never loads the document payloads.
  @override
  Future<List<({String id, String sessionId})>> sessionIdentifiers() async {
    final rows = await db.customSelect('SELECT id, session_id FROM rounds').get();
    return [for (final row in rows) (id: row.read<String>('id'), sessionId: row.read<String>('session_id'))];
  }

  /// The blank rounds. Only rows without a result are read, a handful at most: the columns cannot tell a blank round
  /// from one that has a time or a direction but no result yet.
  Future<List<String>> _blankIds() async {
    final rows = await db.customSelect('SELECT id, document FROM rounds WHERE recorded = 0').get();
    return [
      for (final row in rows)
        if (_round(row)?.isBlank ?? false) row.read<String>('id'),
    ];
  }

  /// The WHERE clause of [f] and its values, in order.
  Future<(String, List<Variable<Object>>)> _where(RoundFilter f) async {
    final parts = <String>[];
    final values = <Variable<Object>>[];
    void add(String sql, Variable<Object> value) {
      parts.add(sql);
      values.add(value);
    }

    final scheme = f.scheme, type = f.type, from = f.dateFrom, to = f.dateTo, text = f.text;
    if (scheme != null) add('scheme = ?', Variable<int>(scheme));
    if (type != null) add('type = ?', Variable<String>(type));
    if (from != null) add('date >= ?', Variable<String>(from));
    if (to != null) add('date <= ?', Variable<String>(to));
    if (f.fullOnly) add('recorded = ?', const Variable<int>(Round.targetCount));
    if (f.startedOnly) {
      final blank = await _blankIds();
      if (blank.isNotEmpty) {
        parts.add('id NOT IN (${List.filled(blank.length, '?').join(', ')})');
        values.addAll(blank.map(Variable<String>.new));
      }
    }
    if (text != null) {
      const fn = TrapDatabase.containsFunction;
      parts.add('($fn(place, ?) OR $fn(session_id, ?))');
      values
        ..add(Variable<String>(text))
        ..add(Variable<String>(text));
    }
    return (parts.isEmpty ? '' : 'WHERE ${parts.join(' AND ')}', values);
  }

  @override
  Future<List<RoundSummary>> fetchSummaries({RoundFilter? filter, int? limit, int offset = 0}) async {
    final (where, values) = await _where(filter ?? RoundFilter.all);
    final rows = await db
        .customSelect(
          'SELECT $_summaryColumns FROM rounds $where $_newestFirst LIMIT ? OFFSET ?',
          variables: [
            ...values,
            Variable<int>(limit == null ? -1 : (limit < 0 ? 0 : limit)), // SQLite: -1 is no limit
            Variable<int>(offset < 0 ? 0 : offset),
          ],
        )
        .get();
    return [
      for (final row in rows)
        RoundSummary(
          id: row.read<String>('id'),
          createdAt: row.read<String>('created_at'),
          date: row.read<String>('date'),
          scheme: row.read<int>('scheme'),
          type: row.read<String>('type'),
          sessionId: row.read<String>('session_id'),
          place: row.read<String>('place'),
          score: row.read<int>('score'),
          recorded: row.read<int>('recorded'),
        ),
    ];
  }

  @override
  Future<int> count({RoundFilter? filter}) async {
    final (where, values) = await _where(filter ?? RoundFilter.all);
    final row = await db.customSelect('SELECT COUNT(*) AS n FROM rounds $where', variables: values).getSingle();
    return row.read<int>('n');
  }

  /// One transaction: every row applied, then one commit; on any error everything is rolled back.
  @override
  Future<void> saveMany(List<Round> rounds) => db.transaction(() async {
    for (final r in rounds) {
      await _put(r);
    }
  });
}
