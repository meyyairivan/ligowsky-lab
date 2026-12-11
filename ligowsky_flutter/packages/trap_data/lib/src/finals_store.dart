// Port of Packages/TrapData/Sources/TrapData/FinalsStore.swift.

import 'dart:convert';

import 'package:trap_core/trap_core.dart';
import 'package:trap_io/trap_io.dart';

/// Where finals live: apart from the 25-target rounds (the database), so a final never touches their store,
/// queries, Analysis or CSV. A few finals a season, so one JSON file is enough.
///
/// Asynchronous like the round repository (Swift's is synchronous).
abstract interface class FinalsStore {
  /// Every final, in no particular order.
  Future<List<FinalsRound>> all();

  /// Insert or replace.
  Future<void> save(FinalsRound f);

  /// Insert or replace every final of [list], in one write.
  Future<void> saveMany(List<FinalsRound> list);

  /// Removes the final with this id; nothing happens when there is none.
  Future<void> delete(String id);
}

/// What every finals store can do through the interface.
extension FinalsStoreSorting on FinalsStore {
  /// Newest first.
  Future<List<FinalsRound>> sorted() async =>
      stableSorted(await all(), (a, b) => a.createdAt.compareTo(b.createdAt) > 0);
}

/// The finals file cannot be read as a list of finals.
final class FinalsStoreError extends UserFacingError {
  const FinalsStoreError._();

  /// The one case: the file is there and is not the JSON this app writes.
  static const unreadable = FinalsStoreError._();

  @override
  String get message => 'The saved finals could not be read.';

  @override
  String? get recovery => 'Restore them from a backup file.';
}

/// Previews, demo mode and tests.
final class InMemoryFinalsStore implements FinalsStore {
  /// A store holding [list]; of two finals with one id the later one is kept.
  InMemoryFinalsStore([List<FinalsRound> list = const []]) {
    for (final f in list) {
      _items[f.id] = f.copy();
    }
  }

  final Map<String, FinalsRound> _items = {};

  @override
  Future<List<FinalsRound>> all() async => [for (final f in _items.values) f.copy()];

  @override
  Future<void> save(FinalsRound f) async {
    _items[f.id] = f.copy();
  }

  @override
  Future<void> saveMany(List<FinalsRound> list) async {
    for (final f in list) {
      _items[f.id] = f.copy();
    }
  }

  @override
  Future<void> delete(String id) async {
    _items.remove(id);
  }
}

/// `<folder>/finals.json`, written whole and swapped in, so a stop in the middle of a write leaves the old file.
///
/// The folder comes from the caller (Swift takes `Application Support/Finals` when none is given): it must be in
/// app-private storage, which on Android is excluded from backup with the database (gate A3, row 7).
final class FileFinalsStore implements FinalsStore {
  /// A store in [folder], which is created with the first write.
  FileFinalsStore(Directory folder) : _file = File('${folder.path}${Platform.pathSeparator}$fileName');

  /// Name of the file in the folder.
  static const fileName = 'finals.json';

  final File _file;
  Map<String, FinalsRound>? _cache;

  Future<Map<String, FinalsRound>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final out = <String, FinalsRound>{};
    String? text;
    try {
      text = await _file.readAsString();
    } on FileSystemException {
      text = null; // no file yet
    }
    if (text != null) {
      final Object? list;
      try {
        list = jsonDecode(text);
      } on FormatException {
        throw FinalsStoreError.unreadable;
      }
      if (list is! List<Object?> || !list.every((e) => e is Map<String, Object?>)) throw FinalsStoreError.unreadable;
      for (final item in list.cast<Map<String, Object?>>()) {
        final f = FinalsRound.fromJson(item);
        out[f.id] = f;
      }
    }
    return _cache = out;
  }

  Future<void> _write(Map<String, FinalsRound> items) async {
    await _file.parent.create(recursive: true);
    final oldestFirst = stableSorted(items.values, (a, b) => a.createdAt.compareTo(b.createdAt) < 0);
    final text = RoundDocument.jsonText([for (final f in oldestFirst) f.toJson()]);
    final swap = File('${_file.path}.tmp');
    await swap.writeAsString(text, flush: true);
    await swap.rename(_file.path);
    _cache = items;
  }

  @override
  Future<List<FinalsRound>> all() async => [for (final f in (await _load()).values) f.copy()];

  @override
  Future<void> save(FinalsRound f) => saveMany([f]);

  @override
  Future<void> saveMany(List<FinalsRound> list) async {
    final items = Map.of(await _load());
    for (final f in list) {
      items[f.id] = f.copy();
    }
    await _write(items);
  }

  @override
  Future<void> delete(String id) async {
    final items = Map.of(await _load())..remove(id);
    await _write(items);
  }
}
