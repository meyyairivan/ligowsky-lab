// Port of Packages/TrapData/Sources/TrapData/RoundRepository.swift, with the repository part of Queries.swift.

import 'package:trap_core/trap_core.dart';

import 'queries.dart';

/// Where rounds live. The app talks to this interface only; the implementation is a database on the device and a
/// map in tests and previews.
///
/// Every method is asynchronous (Swift's are synchronous on the main actor): the database answers through a
/// `Future`, and so would any store added later.
abstract interface class RoundRepository {
  /// Every round, newest first.
  Future<List<Round>> fetchAll();

  /// The round with this id, or null.
  Future<Round?> fetch(String id);

  /// Insert or replace. Throws [RoundDocumentError.notEncodable] for a round that cannot be written as a document.
  Future<void> save(Round round);

  /// Removes the round with this id; nothing happens when there is none.
  Future<void> delete(String id);

  /// Removes every round (Settings → Erase all data). Not in Swift yet: docs/android/mac-notes.md.
  Future<void> deleteAll();

  /// Id and session id of every round, for session id uniqueness. Never loads the documents.
  Future<List<({String id, String sessionId})>> sessionIdentifiers();

  /// List rows without the document payload, newest first, [offset] rows skipped, at most [limit] rows.
  /// No [filter] is every round. (Swift: `summaries(filter:limit:offset:)` and `fetchSummaries`.)
  Future<List<RoundSummary>> fetchSummaries({RoundFilter? filter, int? limit, int offset = 0});

  /// Number of rounds that pass [filter]; all rounds without one. (Swift: `countRounds(filter:)` and `count`.)
  Future<int> count({RoundFilter? filter});

  /// Insert or replace every round, all or nothing: when one round cannot be written, none is.
  Future<void> saveMany(List<Round> rounds);
}

/// What every repository can do through the interface.
extension RoundRepositoryMaking on RoundRepository {
  /// A new round whose session id is unique in this repository.
  Future<Round> makeRound({DateTime? now, String shooter = ''}) async {
    final t = now ?? DateTime.now();
    final r = Round.create(now: t)..shooter = shooter;
    r.sessionId = SessionID.make(r, existing: await sessionIdentifiers(), now: t);
    return r;
  }
}

/// Rounds in a map. Tests, previews, and the import preview.
///
/// It keeps its own copy of every round and hands out copies (Swift's `Round` is a value). It refuses what the
/// database refuses, a round that is not valid document JSON, and its [saveMany] is all or nothing too, so code
/// tested against it behaves the same on the device. (Swift's dictionary keeps any round.)
final class InMemoryRoundRepository implements RoundRepository {
  /// A repository holding [initial].
  InMemoryRoundRepository([List<Round> initial = const []]) {
    for (final r in initial) {
      _rounds[r.id] = r.copy();
    }
  }

  final Map<String, Round> _rounds = {};

  /// Number of rounds held (Swift: `count`, which Dart needs for the interface method).
  int get length => _rounds.length;

  List<Round> _newestFirst() => stableSorted(
    _rounds.values,
    (a, b) => newerFirst((createdAt: a.createdAt, id: a.id), (createdAt: b.createdAt, id: b.id)),
  );

  @override
  Future<List<Round>> fetchAll() async => [for (final r in _newestFirst()) r.copy()];

  @override
  Future<Round?> fetch(String id) async => _rounds[id]?.copy();

  @override
  Future<void> save(Round round) async {
    RoundDocument.json(round); // throws for a round the database could not hold
    _rounds[round.id] = round.copy();
  }

  @override
  Future<void> delete(String id) async {
    _rounds.remove(id);
  }

  @override
  Future<void> deleteAll() async => _rounds.clear();

  @override
  Future<List<({String id, String sessionId})>> sessionIdentifiers() async => [
    for (final r in _rounds.values) (id: r.id, sessionId: r.sessionId),
  ];

  @override
  Future<List<RoundSummary>> fetchSummaries({RoundFilter? filter, int? limit, int offset = 0}) async {
    final f = filter ?? RoundFilter.all;
    final rows = _newestFirst()
        .where((r) => !(f.startedOnly && r.isBlank))
        .map(RoundSummary.of)
        .where(f.matches)
        .skip(offset < 0 ? 0 : offset);
    return (limit == null ? rows : rows.take(limit < 0 ? 0 : limit)).toList();
  }

  @override
  Future<int> count({RoundFilter? filter}) async => (await fetchSummaries(filter: filter)).length;

  @override
  Future<void> saveMany(List<Round> rounds) async {
    for (final r in rounds) {
      RoundDocument.json(r); // all are checked before the first is kept
    }
    for (final r in rounds) {
      _rounds[r.id] = r.copy();
    }
  }
}
