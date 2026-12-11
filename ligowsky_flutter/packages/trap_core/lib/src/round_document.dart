// Port of Packages/TrapCore/Sources/TrapCore/RoundDocument.swift.

import 'dart:convert';
import 'dart:math';

import 'direction.dart';
import 'errors.dart';
import 'round.dart';
import 'schemes.dart';
import 'shared.dart';

/// Round document v2: the JSON shape the 7.x web app stores and exports.
/// Decoding is tolerant, exactly like the web app's `norm`: wrong types fall back to defaults,
/// short arrays are padded, long arrays are cut, unknown schemes become scheme 2.
abstract final class RoundDocument {
  /// Document version written by [document].
  static const version = 2;

  /// Builds a round from a document map (parsed JSON). [id] is the row id, not part of the document.
  static Round round(String id, Map<String, Object?> d, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final r = Round(id: id, createdAt: DateText.iso(t), date: DateText.day(t), startTime: '');
    String? str(String k) {
      final v = d[k];
      return v is String ? v : null;
    }

    double? number(String k) => jsonNumber(d[k]);
    bool isNull(String k) => d.containsKey(k) && d[k] == null;

    r.uid = str('uid') ?? r.uid;
    r.createdAt = str('createdAt') ?? r.createdAt;
    r.date = str('date') ?? r.date;
    r.startTime = str('startTime') ?? r.startTime;
    r.sessionId = str('sessionId') ?? r.sessionId;
    r.type = str('type') ?? r.type;
    r.sky = str('sky') ?? r.sky;
    r.wind = str('wind') ?? r.wind;
    r.shooter = str('shooter') ?? r.shooter;
    r.place = str('place') ?? r.place;
    r.notes = str('notes') ?? r.notes;
    r.weapon = str('weapon') ?? r.weapon;
    r.ammo = str('ammo') ?? r.ammo;
    r.choke1 = str('choke1') ?? r.choke1;
    r.choke2 = str('choke2') ?? r.choke2;
    r.appVersion = str('ver') ?? r.appVersion;

    final session = number('session'); // session is an integer count
    if (session != null) r.session = JSMath.safeInt(session) ?? r.session;
    final scheme = number('scheme'); // 3.5 is not a scheme
    if (scheme != null) r.scheme = JSMath.exactInt(scheme) ?? -1;
    final field = number('field');
    if (field != null) {
      r.field = JSMath.safeInt(field);
    } else if (isNull('field')) {
      r.field = null;
    }
    final temp = number('temp');
    if (temp != null) {
      r.temperature = temp;
    } else if (isNull('temp')) {
      r.temperature = null;
    }
    final hum = number('hum');
    if (hum != null) {
      r.humidity = hum;
    } else if (isNull('hum')) {
      r.humidity = null;
    }
    final startStn = number('startStn');
    if (startStn != null && startStn >= 1 && startStn <= 5) {
      r.startStation = JSMath.exactInt(startStn) ?? r.startStation;
    }
    if (!Schemes.isValid(r.scheme)) r.scheme = Schemes.defaultScheme;

    const n = Round.targetCount;
    final dirs = str('dirs');
    if (dirs != null && dirs.length == n) r.directions = [for (var i = 0; i < n; i++) Direction.fromRaw(dirs[i])];
    final res = str('res');
    if (res != null && res.length == n) r.results = [for (var i = 0; i < n; i++) TargetResult.fromRaw(res[i])];
    List<double?>? doubles(String k) {
      final a = d[k];
      if (a is! List) return null;
      return [for (var i = 0; i < n; i++) i < a.length ? jsonNumber(a[i]) : null];
    }

    r.firstShot = doubles('t1') ?? r.firstShot;
    r.secondShot = doubles('t2') ?? r.secondShot;
    r.callLevel = doubles('call') ?? r.callLevel;
    r.readyTime = doubles('ready') ?? r.readyTime;
    final tmic = d['tmic'];
    if (tmic is List) {
      r.timerMic = [
        for (var i = 0; i < n; i++)
          if (i < tmic.length && tmic[i] is String) tmic[i] as String else '',
      ];
    }
    final nt = d['nt'];
    if (nt is List) {
      int presses(Object? v) {
        final x = jsonNumber(v);
        if (x == null || !(x > 0)) return 0;
        final i = JSMath.safeInt(x.roundToDouble());
        return i == null ? 0 : min(i, 9999);
      }

      r.noTarget = [for (var i = 0; i < n; i++) i < nt.length ? presses(nt[i]) : 0];
    }
    return r;
  }

  /// A JSON number as a double; JSON true/false and null are not numbers.
  static double? jsonNumber(Object? v) => v is num ? v.toDouble() : null;

  /// Builds a round from document JSON text (Swift: `round(id:fromJSON:)`, which takes UTF-8 data).
  /// Throws a [FormatException] when the text is not JSON or not an object.
  static Round roundFromJson(String id, String json) {
    final d = jsonDecode(json);
    if (d is! Map<String, Object?>) throw const FormatException('Not a round document.');
    return round(id, d);
  }

  /// The document map of a round (the web app's `toDoc`). `updatedAt` is [now].
  static Map<String, Object?> document(Round r, {DateTime? now}) {
    Object? opt(double? v) => v == null ? null : jsNumber(v);
    return {
      'v': version,
      'ver': r.appVersion,
      'uid': r.uid,
      'createdAt': r.createdAt,
      'updatedAt': DateText.iso(now ?? DateTime.now()),
      'date': r.date,
      'startTime': r.startTime,
      'startStn': r.startStation,
      'session': r.session,
      'sessionId': r.sessionId,
      'type': r.type,
      'scheme': r.scheme,
      'field': r.field,
      'sky': r.sky,
      'wind': r.wind,
      'temp': opt(r.temperature),
      'hum': opt(r.humidity),
      'shooter': r.shooter,
      'place': r.place,
      'notes': r.notes,
      'weapon': r.weapon,
      'ammo': r.ammo,
      'choke1': r.choke1,
      'choke2': r.choke2,
      'dirs': [for (final d in r.directions) d?.rawValue ?? '-'].join(),
      'res': [for (final s in r.results) s?.rawValue ?? '-'].join(),
      't1': [for (final v in r.firstShot) opt(v)],
      't2': [for (final v in r.secondShot) opt(v)],
      'call': [for (final v in r.callLevel) opt(v)],
      'tmic': List<String>.of(r.timerMic),
      'nt': List<int>.of(r.noTarget),
      // "12 Seconds" times (ADR-031): written only when the round has any, so a round without them is the 7.0.7
      // document byte for byte (golden fixtures, the coach's tooling).
      if (r.readyTime.any((v) => v != null)) 'ready': [for (final v in r.readyTime) opt(v)],
    };
  }

  /// The document of [r] as JSON text with sorted keys (Swift returns the same text as UTF-8 data).
  /// Throws [RoundDocumentError.notEncodable] when the round holds NaN or infinity.
  static String json(Round r, {DateTime? now, bool pretty = false}) => jsonText(document(r, now: now), pretty: pretty);

  /// [object] as JSON text with sorted keys (Swift: `jsonData`). Throws [RoundDocumentError.notEncodable] instead
  /// of writing something that is not JSON: NaN, infinity, or a value JSON has no form for.
  static String jsonText(Object? object, {bool pretty = false}) {
    if (!_isValidJson(object)) throw RoundDocumentError.notEncodable;
    final encoder = pretty ? const JsonEncoder.withIndent('  ') : const JsonEncoder();
    return encoder.convert(_sorted(object));
  }

  static bool _isValidJson(Object? v) => switch (v) {
    null || String() || bool() || int() => true,
    final double x => x.isFinite,
    final List<Object?> a => a.every(_isValidJson),
    final Map<Object?, Object?> m => m.keys.every((k) => k is String) && m.values.every(_isValidJson),
    _ => false,
  };

  static Object? _sorted(Object? v) {
    if (v is List<Object?>) return [for (final e in v) _sorted(e)];
    if (v is Map<Object?, Object?>) {
      final keys = v.keys.cast<String>().toList()..sort();
      return {for (final k in keys) k: _sorted(v[k])};
    }
    return v;
  }

  /// A number as JSON wants it: integral values without a fraction.
  static Object jsNumber(double v) {
    if (v.isFinite && v == v.roundToDouble() && v.abs() < JSMath.maxSafe) return v.toInt();
    return v;
  }
}
