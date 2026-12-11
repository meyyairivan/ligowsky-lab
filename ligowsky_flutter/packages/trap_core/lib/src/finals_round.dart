// Port of Packages/TrapCore/Sources/TrapCore/FinalsRound.swift.

import 'direction.dart';
import 'round.dart';
import 'schemes.dart';
import 'session_id.dart';
import 'shared.dart';

/// The cases of [FinalsFinish].
enum FinalsFinishKind {
  /// Out at the end of a stage.
  eliminated,

  /// Second after 30 targets.
  silver,

  /// First after 30 targets.
  gold,
}

/// How a final ended for this shooter.
final class FinalsFinish {
  const FinalsFinish._(this.kind, [this.after]);

  /// Out at the end of a stage (target 10, 15, 20 or 25).
  const FinalsFinish.eliminated({required int after}) : this._(.eliminated, after);

  /// Reads the map written by [toJson]; null when it is none of the three cases.
  static FinalsFinish? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    if (json.containsKey('gold')) return gold;
    if (json.containsKey('silver')) return silver;
    final e = json['eliminated'];
    if (e is Map<String, Object?>) {
      final after = e['after'];
      if (after is num) return FinalsFinish.eliminated(after: after.toInt());
    }
    return null;
  }

  /// Second after 30 targets.
  static const silver = FinalsFinish._(.silver);

  /// First after 30 targets.
  static const gold = FinalsFinish._(.gold);

  /// Which case this is.
  final FinalsFinishKind kind;

  /// The stage end of an elimination, else null.
  final int? after;

  /// "7th–8th", "5th–6th", "4th", "Bronze", "Silver", "Gold".
  String get position => switch (kind) {
    .gold => 'Gold',
    .silver => 'Silver',
    .eliminated => switch (after) {
      10 => '7th–8th',
      15 => '5th–6th',
      20 => '4th',
      _ => 'Bronze',
    },
  };

  /// The finish as Swift's `Codable` writes it: `{"eliminated":{"after":15}}`, `{"silver":{}}`, `{"gold":{}}`.
  Map<String, Object?> toJson() => switch (kind) {
    .eliminated => {
      'eliminated': {'after': after},
    },
    .silver => {'silver': <String, Object?>{}},
    .gold => {'gold': <String, Object?>{}},
  };

  @override
  bool operator ==(Object other) => other is FinalsFinish && other.kind == kind && other.after == after;

  @override
  int get hashCode => Object.hash(kind, after);
}

/// One shooter's ISSF Olympic Trap final (owner's rules, 13 Nov 2026; docs: Backup-Trap/Summary.md): up to 30 targets,
/// one shot each, eight finalists, eliminations after targets 10, 15, 20 and 25, Gold and Silver after 30.
///
/// Kept apart from `Round` on purpose: a final is not a 25-target round, so it never enters document v2, the CSV,
/// Analysis or the golden fixtures.
///
/// Stations: the finalist starts on position 1...8. Positions 6, 7 and 8 are waiting positions behind the line; a
/// finalist starting there shoots the first target from station 1. After every shot the finalist moves on: 1→2→3→4→5→1.
///
/// Directions follow from the station and the stage, so the shooter only enters hit or lost:
///
/// | Station | Targets 1–10 (two visits) | Each later block of 5 |
/// |---|---|---|
/// | 1 | Right, Left | Right |
/// | 2 | Left, Right | Left |
/// | 3 | Straight, Straight | Straight |
/// | 4 | Right, Left | Right |
/// | 5 | Left, Right | Left |
///
/// Swift's `FinalsRound` is a value type. This is a class with value equality: use [copy] where Swift would copy.
final class FinalsRound {
  /// A final with no target shot.
  FinalsRound({required this.id, required this.createdAt, required this.date, required this.startTime})
    : results = List.filled(targetCount, null);

  /// A fresh final for now, with a new id (Swift: `FinalsRound.new(now:)`).
  factory FinalsRound.create({DateTime? now}) {
    final t = now ?? DateTime.now();
    return FinalsRound(
      id: RoundID.make(now: t),
      createdAt: DateText.iso(t),
      date: DateText.day(t),
      startTime: DateText.hourMinute(t),
    );
  }

  /// Reads the map written by [toJson] (the shape of Swift's `Codable`). Missing optional keys are null; a missing
  /// or wrong value of another key keeps its default; [results] is cut or padded to 30.
  factory FinalsRound.fromJson(Map<String, Object?> json) {
    String str(String k) {
      final v = json[k];
      return v is String ? v : '';
    }

    int? integer(String k) {
      final v = json[k];
      return v is num ? v.toInt() : null;
    }

    double? number(String k) {
      final v = json[k];
      return v is num ? v.toDouble() : null;
    }

    final f = FinalsRound(id: str('id'), createdAt: str('createdAt'), date: str('date'), startTime: str('startTime'));
    f.sessionId = str('sessionId');
    f.startPosition = integer('startPosition') ?? f.startPosition;
    f.scheme = integer('scheme') ?? f.scheme;
    f.field = integer('field');
    f.place = str('place');
    f.sky = str('sky');
    f.wind = str('wind');
    f.temperature = number('temperature');
    f.humidity = number('humidity');
    f.shooter = str('shooter');
    f.notes = str('notes');
    final results = json['results'];
    if (results is List) {
      for (var i = 0; i < targetCount && i < results.length; i++) {
        final v = results[i];
        f.results[i] = v is bool ? v : null;
      }
    }
    final cleared = json['cleared'];
    if (cleared is List) f.cleared = [for (final v in cleared.whereType<num>()) v.toInt()];
    f.finish = FinalsFinish.fromJson(json['finish']);
    f.started = json['started'] == true;
    return f;
  }

  /// Most targets in a final.
  static const targetCount = 30;

  /// First starting position.
  static const firstStartPosition = 1;

  /// Last starting position (6, 7 and 8 wait behind the line).
  static const lastStartPosition = 8;

  /// Targets after which the controller eliminates, or (30) the final ends.
  static const stageEnds = [10, 15, 20, 25, 30];

  /// The round type of a final.
  static const type = 'Finals';

  /// Row id.
  String id;

  /// UTC timestamp of creation.
  String createdAt;

  /// "yyyy-MM-dd".
  String date;

  /// "HH:mm".
  String startTime;

  /// Session id, e.g. "20261113-1000-MT".
  String sessionId = '';

  /// 1...8.
  int startPosition = 1;

  /// Scheme number, 1...10.
  int scheme = Schemes.defaultScheme;

  /// Field (range) number, when entered.
  int? field;

  /// Range name.
  String place = '';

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

  /// Free notes.
  String notes = '';

  /// true hit, false lost, null not shot. Always 30 long.
  List<bool?> results;

  /// Stage ends the shooter got through ("Continue").
  List<int> cleared = [];

  /// How the final ended; null while it runs.
  FinalsFinish? finish;

  /// Set when the shooter tapped Start; range data stays editable.
  bool started = false;

  // stations and directions

  /// Station of the first target: positions 6...8 step up to station 1.
  int get firstStation => startPosition >= 1 && startPosition <= 5 ? startPosition : 1;

  /// Station 1...5 of target [i] (0-based).
  int station(int i) => (firstStation - 1 + i) % 5 + 1;

  /// The direction the rules give target [i] (0-based).
  Direction direction(int i) {
    final s = station(i);
    if (i < 10) {
      final second = i >= 5;
      switch (s) {
        case 1 || 4:
          return second ? .left : .right;
        case 2 || 5:
          return second ? .right : .left;
        default:
          return .straight;
      }
    }
    return switch (s) {
      1 || 4 => .right,
      2 || 5 => .left,
      _ => .straight,
    };
  }

  /// The machine that throws target [i] in the round's scheme.
  TrapMachine? machine(int i) => Schemes.machine(scheme: scheme, station: station(i), direction: direction(i));

  // progress

  /// Targets shot so far.
  int get shot {
    var n = 0;
    while (n < results.length && results[n] != null) {
      n += 1;
    }
    return n;
  }

  /// Hits.
  int get hits => results.where((r) => r == true).length;

  /// Lost targets.
  int get lost => results.where((r) => r == false).length;

  /// True once the final has a finish.
  bool get isFinished => finish != null;

  /// The stage end just reached that still needs Continue / Eliminated (or Gold / Silver at 30).
  int? get pendingStage {
    final s = shot;
    if (isFinished || !stageEnds.contains(s) || cleared.contains(s)) return null;
    return s;
  }

  /// The target to shoot next (0-based), null when the final is over or waits for a stage decision.
  int? get current => isFinished || pendingStage != null || shot >= targetCount ? null : shot;

  /// Hits within targets 1...[n].
  int hitsThrough(int n) => results.take(n).where((r) => r == true).length;

  // entry

  /// Records the next target. Ignored when no target is waiting.
  void record({required bool hit}) {
    final i = current;
    if (!started || i == null) return;
    results[i] = hit;
  }

  /// At a stage end before 30: go on to the next stage.
  void continueFinal() {
    final s = pendingStage;
    if (s == null || s >= targetCount) return;
    cleared.add(s);
  }

  /// At a stage end before 30: this shooter was eliminated here.
  void eliminate() {
    final s = pendingStage;
    if (s == null || s >= targetCount) return;
    finish = FinalsFinish.eliminated(after: s);
  }

  /// After target 30: the medal.
  void finishFinal({required bool gold}) {
    if (pendingStage != targetCount) return;
    finish = gold ? FinalsFinish.gold : FinalsFinish.silver;
  }

  /// Takes back the last step: a finish, a Continue, or the last shot.
  void undo() {
    if (finish != null) {
      finish = null;
      return;
    }
    final s = shot;
    if (cleared.isNotEmpty && cleared.last == s) {
      cleared.removeLast();
      return;
    }
    if (s > 0) results[s - 1] = null;
  }

  /// True when there is a step to take back.
  bool get canUndo => finish != null || shot > 0;

  /// "13-11-2026 | 09:30am | KRC".
  String get displayTitle => SessionID.title(sessionId: sessionId, date: date, startTime: startTime, place: place);

  /// The final as a JSON map with the keys Swift's `Codable` writes; optional values that are null are left out.
  Map<String, Object?> toJson() => {
    'id': id,
    'createdAt': createdAt,
    'date': date,
    'startTime': startTime,
    'sessionId': sessionId,
    'startPosition': startPosition,
    'scheme': scheme,
    'field': ?field,
    'place': place,
    'sky': sky,
    'wind': wind,
    'temperature': ?temperature,
    'humidity': ?humidity,
    'shooter': shooter,
    'notes': notes,
    'results': List<bool?>.of(results),
    'cleared': List<int>.of(cleared),
    'finish': ?finish?.toJson(),
    'started': started,
  };

  /// An independent copy: changing it leaves this final as it is.
  FinalsRound copy() => FinalsRound(id: id, createdAt: createdAt, date: date, startTime: startTime)
    ..sessionId = sessionId
    ..startPosition = startPosition
    ..scheme = scheme
    ..field = field
    ..place = place
    ..sky = sky
    ..wind = wind
    ..temperature = temperature
    ..humidity = humidity
    ..shooter = shooter
    ..notes = notes
    ..results = List.of(results, growable: false)
    ..cleared = List.of(cleared)
    ..finish = finish
    ..started = started;

  @override
  bool operator ==(Object other) =>
      other is FinalsRound &&
      other.id == id &&
      other.createdAt == createdAt &&
      other.date == date &&
      other.startTime == startTime &&
      other.sessionId == sessionId &&
      other.startPosition == startPosition &&
      other.scheme == scheme &&
      other.field == field &&
      other.place == place &&
      other.sky == sky &&
      other.wind == wind &&
      other.temperature == temperature &&
      other.humidity == humidity &&
      other.shooter == shooter &&
      other.notes == notes &&
      listEquals(other.results, results) &&
      listEquals(other.cleared, cleared) &&
      other.finish == finish &&
      other.started == started;

  @override
  int get hashCode => Object.hash(id, createdAt, date, startTime, sessionId, Object.hashAll(results), finish);
}
