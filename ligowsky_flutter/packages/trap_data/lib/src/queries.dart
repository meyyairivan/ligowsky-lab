// Port of Packages/TrapData/Sources/TrapData/Queries.swift (the value types; the SQL of the Swift
// `extension SwiftDataRoundRepository` is in the drift repository).

import 'package:trap_core/trap_core.dart';

/// What a list row needs. Fetched without the document payload, so a thousand rows cost a thousand small rows,
/// not a thousand JSON decodes.
final class RoundSummary {
  /// A row from its columns.
  const RoundSummary({
    required this.id,
    required this.createdAt,
    required this.date,
    required this.scheme,
    required this.type,
    required this.sessionId,
    required this.place,
    required this.score,
    required this.recorded,
  });

  /// The row of [r] (Swift: `RoundSummary(_ r: Round)`).
  RoundSummary.of(Round r)
    : this(
        id: r.id,
        createdAt: r.createdAt,
        date: r.date,
        scheme: r.scheme,
        type: r.type,
        sessionId: r.sessionId,
        place: r.place,
        score: r.score,
        recorded: r.recorded,
      );

  /// Row id.
  final String id;

  /// UTC timestamp of creation; the list order.
  final String createdAt;

  /// "yyyy-MM-dd".
  final String date;

  /// Scheme number.
  final int scheme;

  /// "Training", "Competition" ...
  final String type;

  /// Session id, e.g. "20261022-0930-MT".
  final String sessionId;

  /// Range name.
  final String place;

  /// Targets hit.
  final int score;

  /// Targets with a result.
  final int recorded;

  /// True when all 25 targets have a result.
  bool get isFull => recorded == Round.targetCount;

  /// Date-time-range title ([SessionID.title]), as on every screen.
  String get title => SessionID.title(sessionId: sessionId, date: date, startTime: '', place: place);

  @override
  bool operator ==(Object other) =>
      other is RoundSummary &&
      other.id == id &&
      other.createdAt == createdAt &&
      other.date == date &&
      other.scheme == scheme &&
      other.type == type &&
      other.sessionId == sessionId &&
      other.place == place &&
      other.score == score &&
      other.recorded == recorded;

  @override
  int get hashCode => Object.hash(id, createdAt, date, scheme, type, sessionId, place, score, recorded);

  @override
  String toString() => 'RoundSummary($id, $createdAt, $score/$recorded)';
}

/// A WHERE clause for rounds. All parts optional and ANDed.
final class RoundFilter {
  /// A filter; a [text] of spaces only is no text filter.
  RoundFilter({
    this.scheme,
    this.type,
    this.dateFrom,
    this.dateTo,
    this.fullOnly = false,
    this.startedOnly = false,
    String? text,
  }) : text = _searchText(text);

  /// No filter: every round.
  static final RoundFilter all = RoundFilter();

  /// Only rounds of this scheme.
  final int? scheme;

  /// Only rounds of this type.
  final String? type;

  /// First day, inclusive, "yyyy-MM-dd".
  final String? dateFrom;

  /// Last day, inclusive, "yyyy-MM-dd".
  final String? dateTo;

  /// Only rounds with all 25 targets recorded.
  final bool fullOnly;

  /// Leaves out blank rounds ([RoundRules.isBlank]), which are saved when a round is opened and nothing is entered.
  final bool startedOnly;

  /// Case-insensitive search in range name and session id; trimmed, null when empty.
  final String? text;

  static String? _searchText(String? text) {
    if (text == null) return null;
    final s = SwiftText.trimSpaces(text);
    return s.isEmpty ? null : s;
  }

  /// True when [s] passes every part of the filter but [startedOnly], which a list row cannot answer: the repository
  /// does.
  bool matches(RoundSummary s) {
    if (scheme != null && s.scheme != scheme) return false;
    if (type != null && s.type != type) return false;
    final from = dateFrom, to = dateTo, t = text;
    if (from != null && s.date.compareTo(from) < 0) return false;
    if (to != null && s.date.compareTo(to) > 0) return false;
    if (fullOnly && !s.isFull) return false;
    if (t != null && !(SearchText.contains(s.place, t) || SearchText.contains(s.sessionId, t))) return false;
    return true;
  }

  @override
  bool operator ==(Object other) =>
      other is RoundFilter &&
      other.scheme == scheme &&
      other.type == type &&
      other.dateFrom == dateFrom &&
      other.dateTo == dateTo &&
      other.fullOnly == fullOnly &&
      other.startedOnly == startedOnly &&
      other.text == text;

  @override
  int get hashCode => Object.hash(scheme, type, dateFrom, dateTo, fullOnly, startedOnly, text);
}

/// The text search of the Rounds list. One function, used by the in-memory filter and, registered as an SQL
/// function, by the database, so both give the same rows.
///
/// Swift uses `localizedStandardContains`, which ignores case and accents by the phone's language. This ignores
/// case only (Unicode lower case): "are" does not find "Åre".
abstract final class SearchText {
  /// True when [text] holds [query], whatever the case of either.
  static bool contains(String text, String query) => text.toLowerCase().contains(query.toLowerCase());
}

/// The order of every list of rounds: newest first by `createdAt`; rounds created in the same millisecond by id,
/// highest first, so the order never depends on the store. (Swift sorts by `createdAt` only and leaves ties open.)
bool newerFirst(({String createdAt, String id}) a, ({String createdAt, String id}) b) {
  final c = a.createdAt.compareTo(b.createdAt);
  return c != 0 ? c > 0 : a.id.compareTo(b.id) > 0;
}
