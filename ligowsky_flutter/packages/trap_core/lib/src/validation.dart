// Port of Packages/TrapCore/Sources/TrapCore/Validation.swift.

import 'dart:math';

import 'errors.dart';
import 'round.dart';
import 'round_rules.dart';
import 'schemes.dart';
import 'shared.dart';
import 'twelve_seconds.dart';

/// The cases of [ValidationIssue].
enum ValidationIssueKind {
  /// The date is not yyyy-mm-dd.
  badDate,

  /// The start time is not hh:mm.
  badStartTime,

  /// The start station is not 1...5.
  badStartStation,

  /// The scheme is not 1...10.
  badScheme,

  /// The session is under 1.
  badSession,

  /// A text is longer than its limit.
  textTooLong,

  /// The temperature is outside -50...60 °C.
  temperatureOutOfRange,

  /// The humidity is outside 0...100 %.
  humidityOutOfRange,

  /// A shot time is outside 0...5 s.
  shotTimeOutOfRange,

  /// The 2nd shot is before the 1st.
  secondBeforeFirst,

  /// A station has more of a direction than the rule allows.
  stationOverQuota,
}

/// What is wrong with a round. Imports, restores and the entry screens use the same rules.
final class ValidationIssue extends UserFacingError {
  const ValidationIssue._(this.kind, {this.subject, this.number, this.value, this.limit});

  /// The date [date] is not in the form yyyy-mm-dd.
  const ValidationIssue.badDate(String date) : this._(.badDate, subject: date);

  /// The start time [time] is not in the form hh:mm.
  const ValidationIssue.badStartTime(String time) : this._(.badStartTime, subject: time);

  /// Start station [station] is not between 1 and 5.
  const ValidationIssue.badStartStation(int station) : this._(.badStartStation, number: station);

  /// Scheme [scheme] does not exist.
  const ValidationIssue.badScheme(int scheme) : this._(.badScheme, number: scheme);

  /// Session [session] is under 1.
  const ValidationIssue.badSession(int session) : this._(.badSession, number: session);

  /// The text of [field] is longer than [limit] characters.
  const ValidationIssue.textTooLong({required String field, required int limit})
    : this._(.textTooLong, subject: field, limit: limit);

  /// Temperature [celsius] is outside -50 to 60.
  const ValidationIssue.temperatureOutOfRange(double celsius) : this._(.temperatureOutOfRange, value: celsius);

  /// Humidity [percent] is outside 0 to 100.
  const ValidationIssue.humidityOutOfRange(double percent) : this._(.humidityOutOfRange, value: percent);

  /// A shot time of [seconds] on target index [target] is outside 0 to 5 s.
  const ValidationIssue.shotTimeOutOfRange({required int target, required double seconds})
    : this._(.shotTimeOutOfRange, number: target, value: seconds);

  /// On target index [target] the 2nd shot is before the 1st.
  const ValidationIssue.secondBeforeFirst({required int target}) : this._(.secondBeforeFirst, number: target);

  /// Station [station] (1...5) has more of one direction than the rule allows.
  const ValidationIssue.stationOverQuota({required int station}) : this._(.stationOverQuota, number: station);

  /// Which case this is.
  final ValidationIssueKind kind;

  /// The date, the time or the field name of the case.
  final String? subject;

  /// The station, scheme, session or target index of the case.
  final int? number;

  /// The temperature, humidity or seconds of the case.
  final double? value;

  /// The character limit of [ValidationIssueKind.textTooLong].
  final int? limit;

  /// Swift's `Int(x)` in a message, without its crash on a value that is not finite.
  static String _whole(double x) => x.isFinite ? x.truncate().toString() : JSText.number(x);

  @override
  String get message => switch (kind) {
    .badDate => 'The date "$subject" is not in the form yyyy-mm-dd.',
    .badStartTime => 'The start time "$subject" is not in the form hh:mm.',
    .badStartStation => 'Start station $number is not between 1 and 5.',
    .badScheme => 'Scheme $number does not exist; schemes run 1 to 10.',
    .badSession => 'Session $number must be 1 or more.',
    .textTooLong => '$subject is longer than $limit characters.',
    .temperatureOutOfRange => 'Temperature ${_whole(value!)} °C is outside -50 to 60.',
    .humidityOutOfRange => 'Humidity ${_whole(value!)} % is outside 0 to 100.',
    .shotTimeOutOfRange => 'Target ${number! + 1}: a shot time of $value s is outside 0 to 5 s.',
    .secondBeforeFirst => 'Target ${number! + 1}: the 2nd shot is before the 1st.',
    .stationOverQuota => 'Station $number has more of one direction than the rule allows.',
  };

  @override
  bool operator ==(Object other) =>
      other is ValidationIssue &&
      other.kind == kind &&
      other.subject == subject &&
      other.number == number &&
      other.value == value &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(kind, subject, number, value, limit);
}

/// The rules a round is checked against at every boundary: a file, a backup, the entry screens.
abstract final class Validation {
  /// Longest text field, characters.
  static const textLimit = 200;

  /// Longest notes, characters.
  static const notesLimit = 2000;

  /// Longest call-to-shot time, seconds.
  static const maxShotSeconds = 5.0;

  static final RegExp _dateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final RegExp _timeRegex = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  static bool _shotInRange(double t) => t >= 0 && t <= maxShotSeconds;

  /// Every problem, none fatal. An empty list means the round is clean.
  static List<ValidationIssue> issues(Round r) {
    final out = <ValidationIssue>[];
    if (!_dateRegex.hasMatch(r.date)) out.add(ValidationIssue.badDate(r.date));
    if (r.startTime.isNotEmpty && !_timeRegex.hasMatch(r.startTime)) out.add(ValidationIssue.badStartTime(r.startTime));
    if (r.startStation < 1 || r.startStation > 5) out.add(ValidationIssue.badStartStation(r.startStation));
    if (!Schemes.isValid(r.scheme)) out.add(ValidationIssue.badScheme(r.scheme));
    if (r.session < 1) out.add(ValidationIssue.badSession(r.session));
    final texts = [
      ('Shooter', r.shooter),
      ('Place', r.place),
      ('Weapon', r.weapon),
      ('Ammunition', r.ammo),
      ('1st choke', r.choke1),
      ('2nd choke', r.choke2),
      ('Type', r.type),
    ];
    for (final (name, value) in texts) {
      if (SwiftText.count(value) > textLimit) out.add(ValidationIssue.textTooLong(field: name, limit: textLimit));
    }
    if (SwiftText.count(r.notes) > notesLimit) {
      out.add(const ValidationIssue.textTooLong(field: 'Notes', limit: notesLimit));
    }
    final t = r.temperature;
    if (t != null && !(t >= -50 && t <= 60)) out.add(ValidationIssue.temperatureOutOfRange(t));
    final h = r.humidity;
    if (h != null && !(h >= 0 && h <= 100)) out.add(ValidationIssue.humidityOutOfRange(h));
    for (var i = 0; i < Round.targetCount; i++) {
      final a = r.firstShot[i], b = r.secondShot[i];
      for (final s in [a, b]) {
        if (s != null && (!_shotInRange(s) || !s.isFinite)) {
          out.add(ValidationIssue.shotTimeOutOfRange(target: i, seconds: s));
        }
      }
      if (a != null && b != null && b < a) out.add(ValidationIssue.secondBeforeFirst(target: i));
    }
    for (var s = 0; s < Round.stationCount; s++) {
      if (r.stationOver(s)) out.add(ValidationIssue.stationOverQuota(station: s + 1));
    }
    return out;
  }

  /// Fixes what can be fixed without losing meaning: trims and caps text, clamps conditions, drops impossible times.
  /// Structural problems (date, scheme, quota) are left for the shooter and still reported by [issues].
  /// Returns a new round; [input] is not changed.
  static Round sanitized(Round input) {
    final r = input.copy();
    String clean(String s, int limit) {
      final t = s.trim().replaceAll('\u0000', '');
      return SwiftText.count(t) > limit ? SwiftText.prefix(t, limit) : t;
    }

    r.shooter = clean(r.shooter, textLimit);
    r.place = clean(r.place, textLimit);
    r.weapon = clean(r.weapon, textLimit);
    r.ammo = clean(r.ammo, textLimit);
    r.choke1 = clean(r.choke1, textLimit);
    r.choke2 = clean(r.choke2, textLimit);
    r.type = clean(r.type, textLimit);
    r.notes = clean(r.notes, notesLimit);
    final t = r.temperature;
    if (t != null) r.temperature = t.isFinite ? min(60.0, max(-50.0, t)) : null;
    final h = r.humidity;
    if (h != null) r.humidity = h.isFinite ? min(100.0, max(0.0, h)) : null;
    if (r.session < 1) r.session = 1;
    final f = r.field;
    if (f != null && f < 1) r.field = null;
    for (var i = 0; i < Round.targetCount; i++) {
      final a = r.firstShot[i];
      if (a != null && (!a.isFinite || !_shotInRange(a))) r.firstShot[i] = null;
      final b = r.secondShot[i];
      if (b != null && (!b.isFinite || !_shotInRange(b))) r.secondShot[i] = null;
      final a2 = r.firstShot[i], b2 = r.secondShot[i];
      if (a2 != null && b2 != null && b2 < a2) r.secondShot[i] = null;
      final c = r.callLevel[i];
      if (c != null && !c.isFinite) r.callLevel[i] = null;
      final t = r.readyTime[i];
      if (t != null && (!t.isFinite || t < 0 || t > TwelveSeconds.window)) r.readyTime[i] = null;
      r.timerMic[i] = clean(r.timerMic[i], 80);
      r.noTarget[i] = max(0, min(99, r.noTarget[i]));
    }
    return r;
  }
}
