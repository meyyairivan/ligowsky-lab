// The UserDefaults of the Android app: small text values in one JSON file in the app's own folder. Moved here from
// app/lib/app_settings.dart in phase A7 (unchanged), with `CodableDefaults` from
// Packages/TrapPlatform/Sources/TrapPlatform/Storage.swift. Pure Dart.

import 'dart:async';
import 'dart:convert';

import 'package:trap_io/trap_io.dart';

/// Small text values that survive a relaunch (UserDefaults in Swift). Reads are immediate; a write is kept in
/// memory at once and reaches the disk in the returned future.
abstract interface class KeyValueStore {
  /// The value under [key], or null.
  String? string(String key);

  /// Sets or, with null, removes the value under [key].
  Future<void> set(String key, String? value);
}

/// A store that lives as long as the object: tests, previews and demo mode.
final class MemoryKeyValueStore implements KeyValueStore {
  /// A store holding [initial].
  MemoryKeyValueStore([Map<String, String> initial = const {}]) : _values = Map.of(initial);

  final Map<String, String> _values;

  @override
  String? string(String key) => _values[key];

  @override
  Future<void> set(String key, String? value) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }
}

/// The store on the device: one JSON object of text values in a file in the app's own folder. Every write
/// rewrites the file through a second file and a rename, one write after the other, so a kill in the middle leaves
/// the old file or the new one, never half of one.
final class FileKeyValueStore implements KeyValueStore {
  FileKeyValueStore._(this.file, this._values);

  /// The file name inside the app's data folder.
  static const fileName = 'state.json';

  /// Opens [file], reading what is there. A missing or unreadable file is an empty store.
  static Future<FileKeyValueStore> open(File file) async {
    final values = <String, String>{};
    try {
      if (await file.exists()) {
        final j = jsonDecode(await file.readAsString());
        if (j is Map) {
          j.forEach((k, v) {
            if (k is String && v is String) values[k] = v;
          });
        }
      }
    } on Object {
      // unreadable: start empty; the next write replaces the file
    }
    return FileKeyValueStore._(file, values);
  }

  /// Where the values are kept.
  final File file;
  final Map<String, String> _values;
  Future<void> _writing = Future.value();

  @override
  String? string(String key) => _values[key];

  @override
  Future<void> set(String key, String? value) {
    if (_values[key] == value) return _writing;
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    final text = jsonEncode(_values);
    return _writing = _writing.then((_) async {
      try {
        await file.parent.create(recursive: true);
        final swap = File('${file.path}.new');
        await swap.writeAsString(text, flush: true);
        await swap.rename(file.path);
      } on FileSystemException {
        // the value stays in memory for this run; nothing on screen depends on the write
      }
    });
  }
}

/// A JSON value in a [KeyValueStore]. Settings are small; this keeps them typed and in one place (Swift:
/// `CodableDefaults` over UserDefaults). A value that no longer decodes gives [fallback].
final class CodableDefaults<T> {
  /// The value under [key] in [store], written with [encode] and read with [decode].
  const CodableDefaults({
    required this.key,
    required this.fallback,
    required this.store,
    required this.encode,
    required this.decode,
  });

  /// Where the value is kept.
  final String key;

  /// What [load] gives when nothing usable is stored.
  final T fallback;

  /// The store.
  final KeyValueStore store;

  /// The value as JSON.
  final Object? Function(T value) encode;

  /// JSON back to the value; throws on anything it cannot read.
  final T Function(Object? json) decode;

  /// The stored value, or [fallback].
  T load() {
    final text = store.string(key);
    if (text == null) return fallback;
    try {
      return decode(jsonDecode(text));
    } on Object {
      return fallback;
    }
  }

  /// Stores [value].
  Future<void> save(T value) => store.set(key, jsonEncode(encode(value)));

  /// Removes the stored value.
  Future<void> reset() => store.set(key, null);
}
