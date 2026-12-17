// Port of `RoundsModel` in Packages/TrapApp/Sources/TrapApp/RoundsScreen.swift.

import 'package:flutter/foundation.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart' show RoundFilter, RoundRepository, RoundSummary;

/// The Rounds list: column fetches through `fetchSummaries` with a filter, 60 rows a page (CLAUDE.md rule 14).
/// It never loads full rounds for the list; one round is read when it is deleted (kept for Undo).
class RoundsModel extends ChangeNotifier {
  /// A model on [repository].
  RoundsModel({required this.repository});

  /// Rows in a page.
  static const pageSize = 60;

  /// Where rounds are kept.
  final RoundRepository repository;

  String _text = '';
  int? _scheme;
  String? _type;
  bool _fullOnly = false;
  List<RoundSummary> _rows = const [];
  int _total = 0;
  DisplayError? _error;
  Round? _deleted;
  int _request = 0;
  bool _loadingMore = false;

  /// The search text: range or session id.
  String get text => _text;

  /// The scheme filter; null for all schemes.
  int? get scheme => _scheme;

  /// The type filter; null for all types. "Finals" shows the finals list instead of rounds.
  String? get type => _type;

  /// Only rounds with all 25 targets.
  bool get fullOnly => _fullOnly;

  /// The rows loaded so far, newest first.
  List<RoundSummary> get rows => _rows;

  /// Rounds that pass the filter.
  int get total => _total;

  /// What went wrong, as a line on the screen.
  DisplayError? get error => _error;

  /// The last deleted round, kept for Undo.
  Round? get deleted => _deleted;

  /// The filter in force. A round is listed once something is entered for a target; a blank one stays out.
  RoundFilter get filter =>
      RoundFilter(scheme: _scheme, type: _type, fullOnly: _fullOnly, startedOnly: true, text: _text);

  /// True while more rows can be loaded.
  bool get hasMore => _rows.length < _total;

  /// Changes the search text and loads the list again.
  Future<void> setText(String v) => _filter(() => _text = v, changed: v != _text);

  /// Changes the scheme filter and loads the list again.
  Future<void> setScheme(int? v) => _filter(() => _scheme = v, changed: v != _scheme);

  /// Changes the type filter and loads the list again.
  Future<void> setType(String? v) => _filter(() => _type = v, changed: v != _type);

  /// Changes the full-rounds filter and loads the list again.
  Future<void> setFullOnly({required bool on}) => _filter(() => _fullOnly = on, changed: on != _fullOnly);

  Future<void> _filter(void Function() change, {required bool changed}) {
    if (!changed) return Future.value();
    change();
    notifyListeners();
    return reload();
  }

  /// Loads the first page and the count. An answer that arrives after a newer request is dropped.
  Future<void> reload() async {
    final request = ++_request;
    final f = filter;
    try {
      final rows = await repository.fetchSummaries(filter: f, limit: pageSize);
      final total = await repository.count(filter: f);
      if (request != _request) return;
      _rows = rows;
      _total = total;
      _error = null;
    } on Object catch (e) {
      if (request != _request) return;
      _error = DisplayError.any(e);
    }
    notifyListeners();
  }

  /// Loads the next page, if there is one.
  Future<void> loadMore() async {
    if (!hasMore || _loadingMore) return;
    _loadingMore = true;
    final request = _request;
    try {
      final more = await repository.fetchSummaries(filter: filter, limit: pageSize, offset: _rows.length);
      if (request != _request) return;
      _rows = [..._rows, ...more];
      // a list that shrank under us ends here
      if (more.isEmpty) _total = _rows.length;
    } on Object catch (e) {
      if (request != _request) return;
      _error = DisplayError.any(e);
    } finally {
      _loadingMore = false;
    }
    notifyListeners();
  }

  /// Deletes the round and keeps it for [undoDelete].
  Future<void> delete(String id) async {
    try {
      _deleted = await repository.fetch(id);
      await repository.delete(id);
    } on Object catch (e) {
      _error = DisplayError.any(e);
      notifyListeners();
      return;
    }
    await reload();
  }

  /// Puts the last deleted round back.
  Future<void> undoDelete() async {
    final r = _deleted;
    if (r == null) return;
    try {
      await repository.save(r);
      _deleted = null;
    } on Object catch (e) {
      _error = DisplayError.any(e);
      notifyListeners();
      return;
    }
    await reload();
  }
}
