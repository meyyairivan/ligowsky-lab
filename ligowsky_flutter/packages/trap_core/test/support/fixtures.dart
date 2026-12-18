// Twin of Packages/TrapCore/Tests/TrapCoreTests/Fixtures.swift.
//
// Loads the golden fixtures written by Tools/golden/generate.js from the 7.0.7 JavaScript. They are read in place
// from the Swift package (fixed decision 8): never copied, never regenerated for Dart.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';

/// The fixture folder, relative to the package folder (where `flutter test` runs).
const fixtureFolder = '../../../Packages/TrapCore/Tests/TrapCoreTests/Fixtures';

/// A JSON object.
typedef Json = Map<String, Object?>;

/// The golden fixtures.
abstract final class Fixtures {
  /// The parsed fixture `name.json`.
  static Object? json(String name) {
    final file = File('$fixtureFolder/$name.json');
    if (!file.existsSync()) fail('Missing fixture $name.json at ${file.absolute.path}');
    return jsonDecode(file.readAsStringSync());
  }

  /// A fixture that is an object.
  static Json dict(String name) => json(name)! as Json;

  /// A fixture that is a list of objects.
  static List<Json> array(String name) => objects(json(name));
}

/// [v] as a list of JSON objects.
List<Json> objects(Object? v) => (v! as List<Object?>).cast<Json>();

/// [v] as a JSON object.
Json object(Object? v) => v! as Json;

/// [v] as a list.
List<Object?> list(Object? v) => v! as List<Object?>;

/// Reads a JavaScript round object (same keys as the document, plus id) into a Round.
Round fixtureRound(Json r) => RoundDocument.round(r['id'] as String? ?? '', r);

/// A JSON number as a double; null for anything else.
double? num_(Object? v) => RoundDocument.jsonNumber(v);

/// A JSON number as an int.
int? int_(Object? v) => num_(v)?.toInt();

/// A JSON number or null (the same as [num_]; kept as the twin of Swift's `optDouble`).
double? optDouble(Object? v) => v == null ? null : num_(v);

/// JSON equality: numbers by value (2 equals 2.0), lists and objects element by element.
bool jsonEquals(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !jsonEquals(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}

/// The page's CSV without its `choke_1st` and `choke_2nd` columns, which the app no longer writes (ADR-035). Every
/// other cell keeps its text, so the comparison with our export stays byte for byte.
String withoutChokeColumns(String csv) {
  final rows = [
    [StringBuffer()],
  ];
  var quoted = false;
  for (final c in csv.split('')) {
    if (c == '"') quoted = !quoted;
    if (c == ',' && !quoted) {
      rows.last.add(StringBuffer());
    } else if (c == '\n' && !quoted) {
      rows.add([StringBuffer()]);
    } else {
      rows.last.last.write(c);
    }
  }
  // the page's `release_delay_ms` is the app's `timing_offset_ms` (ADR-038)
  final renamed = rows.first.indexWhere((name) => '$name' == 'release_delay_ms');
  if (renamed >= 0) rows.first[renamed] = StringBuffer('timing_offset_ms');
  final keep = [
    for (final (n, name) in rows.first.indexed)
      if (!'$name'.startsWith('choke_')) n,
  ];
  return [
    for (final row in rows)
      [
        for (final n in keep)
          if (n < row.length) row[n],
      ].join(','),
  ].join('\n');
}

/// Compares our document with the JavaScript one key by key, with a useful message per key.
void expectDocument(Json ours, Json theirs, {Set<String> ignoring = const {'updatedAt'}}) {
  for (final MapEntry(key: k, value: v) in ours.entries) {
    if (ignoring.contains(k)) continue;
    expect(theirs.containsKey(k), isTrue, reason: 'key $k missing in fixture');
    expect(jsonEquals(v, theirs[k]), isTrue, reason: 'key $k: ours $v theirs ${theirs[k]}');
  }
}

/// Both null, or both set and within [accuracy] (twin of Swift's `assertOptional`).
void expectOptional(double? a, double? b, String message, {double accuracy = 1e-9}) {
  if (a != null && b != null) {
    expect(a, closeTo(b, accuracy), reason: message);
  } else {
    expect(a, b, reason: message);
  }
}
