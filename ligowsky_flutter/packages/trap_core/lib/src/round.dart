// Port of Packages/TrapCore/Sources/TrapCore/Round.swift.

import 'dart:math';

import 'direction.dart';
import 'schemes.dart';
import 'shared.dart';

/// One round of 25 targets. Mirrors the web app's round object one to one, so the document v2 JSON used by the
/// 7.x web app round-trips without loss.
///
/// Swift's `Round` is a value type. This is a class with value equality: use [copy] where Swift would copy.
final class Round {
  /// An empty round: no direction, result or time on any of the 25 targets.
  Round({required this.id, required this.createdAt, required this.date, required this.startTime})
    : directions = List.filled(targetCount, null),
      results = List.filled(targetCount, null),
      firstShot = List.filled(targetCount, null),
      secondShot = List.filled(targetCount, null),
      callLevel = List.filled(targetCount, null),
      readyTime = List.filled(targetCount, null),
      timerMic = List.filled(targetCount, ''),
      noTarget = List.filled(targetCount, 0);

  /// A fresh round for now, with a new id (Swift: `Round.new(now:)`).
  factory Round.create({DateTime? now}) {
    final t = now ?? DateTime.now();
    return Round(
      id: RoundID.make(now: t),
      createdAt: DateText.iso(t),
      date: DateText.day(t),
      startTime: DateText.hourMinute(t),
    );
  }

  /// Targets in a round.
  static const targetCount = 25;

  /// Stations on the line.
  static const stationCount = 5;

  /// Row id.
  String id;

  /// Owner id in the old cloud store. Kept for import; empty in a local-only app.
  String uid = '';

  /// UTC timestamp of creation, as JavaScript's toISOString().
  String createdAt;

  /// "yyyy-MM-dd" local date.
  String date;

  /// "HH:mm" or "".
  String startTime;

  /// 1...5
  int startStation = 1;

  /// Session number of the day, 1 or more.
  int session = 1;

  /// Session id, e.g. "20261022-0930-MT".
  String sessionId = '';

  /// "Training", "Competition" ...
  String type = 'Training';

  /// Scheme number, 1...10.
  int scheme = Schemes.defaultScheme;

  /// Field (range) number, when entered.
  int? field;

  /// Sky code, or "".
  String sky = '';

  /// Wind code, or "".
  String wind = '';

  /// Temperature, °C.
  double? temperature;

  /// Relative humidity, %.
  double? humidity;

  /// Shooter's name.
  String shooter = '';

  /// Range name.
  String place = '';

  /// Free notes.
  String notes = '';

  /// Shotgun.
  String weapon = '';

  /// Ammunition.
  String ammo = '';

  /// First barrel choke.
  String choke1 = '';

  /// Second barrel choke.
  String choke2 = '';

  /// Version of the app that wrote the round.
  String appVersion = '';

  /// Direction of each target, null when not recorded.
  List<Direction?> directions;

  /// Result of each target, null when not recorded.
  List<TargetResult?> results;

  /// Call-to-first-shot, seconds.
  List<double?> firstShot;

  /// Call-to-second-shot, seconds.
  List<double?> secondShot;

  /// Call level, dB.
  List<double?> callLevel;

  /// "12 Seconds": seconds from the tap to the call, for a target armed with a tap (ADR-031). Null otherwise.
  List<double?> readyTime;

  /// Microphone label used by the timer.
  List<String> timerMic;

  /// NO TARGET presses.
  List<int> noTarget;

  /// Station (0...4) of target [i]. The shooter picks the first station; the round then runs 3, 4, 5, 1, 2, 3 ...
  int stationIndex(int i) => (startStation - 1 + i) % stationCount;

  /// Station number (1...5) of target [i].
  int station(int i) => stationIndex(i) + 1;

  /// The machine that threw target [i], when its direction is recorded.
  TrapMachine? machine(int i) {
    final d = directions[i];
    if (d == null) return null;
    return Schemes.machine(scheme: scheme, station: station(i), direction: d);
  }

  /// Number of NO TARGET presses on target [i].
  int noTargetCount(int i) => max(0, noTarget[i]);

  /// An independent copy: changing it leaves this round as it is.
  Round copy() => Round(id: id, createdAt: createdAt, date: date, startTime: startTime)
    ..uid = uid
    ..startStation = startStation
    ..session = session
    ..sessionId = sessionId
    ..type = type
    ..scheme = scheme
    ..field = field
    ..sky = sky
    ..wind = wind
    ..temperature = temperature
    ..humidity = humidity
    ..shooter = shooter
    ..place = place
    ..notes = notes
    ..weapon = weapon
    ..ammo = ammo
    ..choke1 = choke1
    ..choke2 = choke2
    ..appVersion = appVersion
    ..directions = List.of(directions, growable: false)
    ..results = List.of(results, growable: false)
    ..firstShot = List.of(firstShot, growable: false)
    ..secondShot = List.of(secondShot, growable: false)
    ..callLevel = List.of(callLevel, growable: false)
    ..readyTime = List.of(readyTime, growable: false)
    ..timerMic = List.of(timerMic, growable: false)
    ..noTarget = List.of(noTarget, growable: false);

  @override
  bool operator ==(Object other) =>
      other is Round &&
      other.id == id &&
      other.uid == uid &&
      other.createdAt == createdAt &&
      other.date == date &&
      other.startTime == startTime &&
      other.startStation == startStation &&
      other.session == session &&
      other.sessionId == sessionId &&
      other.type == type &&
      other.scheme == scheme &&
      other.field == field &&
      other.sky == sky &&
      other.wind == wind &&
      other.temperature == temperature &&
      other.humidity == humidity &&
      other.shooter == shooter &&
      other.place == place &&
      other.notes == notes &&
      other.weapon == weapon &&
      other.ammo == ammo &&
      other.choke1 == choke1 &&
      other.choke2 == choke2 &&
      other.appVersion == appVersion &&
      listEquals(other.directions, directions) &&
      listEquals(other.results, results) &&
      listEquals(other.firstShot, firstShot) &&
      listEquals(other.secondShot, secondShot) &&
      listEquals(other.callLevel, callLevel) &&
      listEquals(other.readyTime, readyTime) &&
      listEquals(other.timerMic, timerMic) &&
      listEquals(other.noTarget, noTarget);

  @override
  int get hashCode => Object.hash(id, createdAt, date, startTime, sessionId, Object.hashAll(results));
}

/// Round ids in the web app's format: "r" + base-36 milliseconds + 3 random base-36 characters.
abstract final class RoundID {
  static final Random _random = Random();

  /// A new id for a round created at [now].
  static String make({DateTime? now}) {
    final ms = (now ?? DateTime.now()).millisecondsSinceEpoch;
    const digits = '0123456789abcdefghijklmnopqrstuvwxyz';
    final tail = [for (var k = 0; k < 3; k++) digits[_random.nextInt(digits.length)]].join();
    return 'r${ms.toRadixString(36)}$tail';
  }
}

/// Date strings in the formats the round document uses.
abstract final class DateText {
  static String _pad(int v, [int width = 2]) => v.toString().padLeft(width, '0');

  /// Local date, "yyyy-MM-dd".
  static String day(DateTime date) {
    final d = date.toLocal();
    return '${_pad(d.year, 4)}-${_pad(d.month)}-${_pad(d.day)}';
  }

  /// Local time, "HH:mm".
  static String hourMinute(DateTime date) {
    final d = date.toLocal();
    return '${_pad(d.hour)}:${_pad(d.minute)}';
  }

  /// UTC timestamp with milliseconds, like JavaScript's toISOString().
  static String iso(DateTime date) {
    final d = date.toUtc();
    return '${_pad(d.year, 4)}-${_pad(d.month)}-${_pad(d.day)}T${_pad(d.hour)}:${_pad(d.minute)}:${_pad(d.second)}'
        '.${_pad(d.millisecond, 3)}Z';
  }
}
