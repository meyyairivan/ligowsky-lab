// Port of Packages/ShotTimer/Sources/ShotTimer/CallGate.swift, plus two things the Swift app does not have yet
// (owner, 7 Dec 2026): the gate from target 1 (`GateMemory`, the `seed` arguments) and the shot gate (`ShotGate`).
import 'timer_types.dart';

/// The 7.0.7 automatic call gate (`gateValue` in the page): it learns the athlete's call level from the round and
/// rejects quieter calls, which is the next shooter's voice. With the receiver on the athlete, their own call reaches
/// the mic far louder than a neighbour's. Pure: the detector only receives the resulting `gateDb`; its logic is
/// unchanged (CLAUDE.md rule 1).
abstract final class CallGate {
  /// Timed targets the gate waits for before it follows the round.
  static const warmUp = 3;

  /// Most recent call levels the median is taken over.
  static const window = 10;

  /// Extra dB below the margin while the gate runs on the level remembered from an earlier round ([GateMemory]):
  /// the transmitter is never clipped on in quite the same place, and a gate set too high would time nothing.
  static const seedExtra = 3.0;

  /// The gate the detector should use, dB, or null for no gate.
  /// - Auto: median of the last 10 call levels of the round (in target order, as the page's `slice(-10)`) minus the
  ///   margin, once 3 targets have a call level. Before that: [seed] (the athlete's call level remembered from an
  ///   earlier round on this microphone) minus the margin and [seedExtra], or no gate when there is none.
  /// - Fixed: the shooter's own value. Off, or Beep start: none.
  static double? value(TimerSettings s, {required List<double?> callLevels, required bool beep, double? seed}) {
    if (beep) return null;
    switch (s.gateMode) {
      case CallGateMode.off:
        return null;
      case CallGateMode.fixed:
        return s.gateDb;
      case CallGateMode.auto:
        final v = callLevels.whereType<double>().where((x) => x.isFinite).toList();
        if (v.length < warmUp) return seed == null || !seed.isFinite ? null : seed - s.gateMargin - seedExtra;
        return median(v.sublist(v.length > window ? v.length - window : 0)) - s.gateMargin;
    }
  }

  /// The settings with `gateDb` set to the gate in force, ready for `ShotTimerControlling.apply`.
  static TimerSettings resolved(
    TimerSettings s, {
    required List<double?> callLevels,
    required bool beep,
    double? seed,
  }) => s.copy()..gateDb = value(s, callLevels: callLevels, beep: beep, seed: seed);

  /// One line for the Timer tab and Settings, worded as the page's `showGate`.
  static String status(TimerSettings s, {required List<double?> callLevels, required bool beep, double? seed}) {
    if (beep || s.gateMode == CallGateMode.off) return 'Call gate off.';
    final g = value(s, callLevels: callLevels, beep: beep, seed: seed);
    if (g == null) {
      return s.gateMode == CallGateMode.auto ? 'Call gate starts after $warmUp timed targets.' : 'Call gate off.';
    }
    if (s.gateMode == CallGateMode.fixed) return 'Call gate: ${jsRound(g)} dB (fixed).';
    if (callLevels.whereType<double>().where((x) => x.isFinite).length < warmUp) {
      return 'Call gate: ${jsRound(g)} dB (from your last round, until $warmUp targets are timed).';
    }
    return 'Call gate: ${jsRound(g)} dB (athlete call ${jsRound(g + s.gateMargin)} dB).';
  }

  /// The page's `median`: middle value, or the mean of the two middle values.
  static double median(List<double> a) {
    final s = List<double>.of(a)..sort();
    final m = s.length ~/ 2;
    return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
  }

  /// JavaScript `Math.round` (halves round up).
  static int jsRound(double x) => (x + 0.5).floor();
}

/// The shot gate: the athlete's own gun is closer to the microphone than a neighbour's, so a 1st shot quieter than
/// the athlete's usual shot belongs to the next shooter and its target is dropped. Works like [CallGate] and, like
/// it, stays outside the detector: the detector reports each 1st shot's level (`TimerFirstShot.shotDb`) and the
/// Record model drops the target. It can only tell the two guns apart while the neighbour's shot does not reach
/// full scale at the microphone.
abstract final class ShotGate {
  /// The gate, dB, or null for none: median of the last 10 shot levels minus the margin once 3 are known; before
  /// that [seed] minus the margin and [CallGate.seedExtra]. None with the switch off or Beep start.
  static double? value(TimerSettings s, {required List<double> shotLevels, required bool beep, double? seed}) {
    if (beep || !s.shotGate) return null;
    final v = shotLevels.where((x) => x.isFinite).toList();
    if (v.length < CallGate.warmUp) {
      return seed == null || !seed.isFinite ? null : seed - s.shotGateMargin - CallGate.seedExtra;
    }
    final last = v.sublist(v.length > CallGate.window ? v.length - CallGate.window : 0);
    return CallGate.median(last) - s.shotGateMargin;
  }

  /// True when a 1st shot at [shotDb] is below [gate]. A shot with no level, or no gate, always counts.
  static bool rejects(double? shotDb, double? gate) => gate != null && shotDb != null && shotDb < gate;

  /// One line for the Timer tab, after the call gate's.
  static String status(TimerSettings s, {required List<double> shotLevels, required bool beep, double? seed}) {
    if (beep || !s.shotGate) return 'Shot gate off.';
    final g = value(s, shotLevels: shotLevels, beep: beep, seed: seed);
    if (g == null) return 'Shot gate starts after ${CallGate.warmUp} timed targets.';
    return 'Shot gate: ${CallGate.jsRound(g)} dB.';
  }
}

/// What the gates learned about the athlete on one microphone, kept between rounds so both gates work from
/// target 1. Only used on the same microphone: another one sits elsewhere and hears other levels.
final class GateMemory {
  /// Creates the value.
  const GateMemory({required this.mic, this.callDb, this.shotDb});

  /// The microphone's name (`AudioRoute.label`).
  final String mic;

  /// The athlete's median call level, dB.
  final double? callDb;

  /// The athlete's median 1st-shot level, dB.
  final double? shotDb;

  /// Reads the map written by [toJson]; null when it holds no microphone or no level.
  static GateMemory? fromJson(Map<String, Object?> j) {
    final mic = j['mic'];
    double? d(String k) {
      final v = j[k];
      return v is num && v.isFinite ? v.toDouble() : null;
    }

    final call = d('callDb'), shot = d('shotDb');
    if (mic is! String || mic.isEmpty || (call == null && shot == null)) return null;
    return GateMemory(mic: mic, callDb: call, shotDb: shot);
  }

  /// The memory after a round with these levels on [mic]: a level is replaced once the round has 3 of it; until
  /// then the level of [before] is kept, if that was the same microphone.
  static GateMemory? learned({
    required GateMemory? before,
    required String mic,
    required List<double?> callLevels,
    required List<double> shotLevels,
  }) {
    if (mic.isEmpty) return before;
    double? level(Iterable<double> all, double? kept) {
      final v = all.where((x) => x.isFinite).toList();
      if (v.length < CallGate.warmUp) return kept;
      return CallGate.median(v.sublist(v.length > CallGate.window ? v.length - CallGate.window : 0));
    }

    final same = before != null && before.mic == mic ? before : null;
    final call = level(callLevels.whereType<double>(), same?.callDb);
    final shot = level(shotLevels, same?.shotDb);
    if (call == null && shot == null) return before;
    return GateMemory(mic: mic, callDb: call, shotDb: shot);
  }

  /// The memory when it was learned on [mic], else null.
  GateMemory? on(String mic) => this.mic == mic ? this : null;

  /// A plain map for the key-value store.
  Map<String, Object?> toJson() => {
    'mic': mic,
    if (callDb != null) 'callDb': callDb,
    if (shotDb != null) 'shotDb': shotDb,
  };

  @override
  bool operator ==(Object other) =>
      other is GateMemory && other.mic == mic && other.callDb == callDb && other.shotDb == shotDb;

  @override
  int get hashCode => Object.hash(mic, callDb, shotDb);
}
