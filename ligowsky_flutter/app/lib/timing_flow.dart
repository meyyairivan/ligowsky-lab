// Port of Packages/TrapApp/Sources/TrapApp/TimingFlow.swift. Pure Dart: no Flutter import (gate_test checks it).

import 'package:trap_core/trap_core.dart';

/// What starts the clock. Always the athlete's call: the beep start of 7.0.7 was removed on 18 Dec 2026 (ADR-036)
/// and the app plays no sound. The type stays only so settings and backups written before that still read and
/// write the same keys.
enum StartSignal {
  /// The athlete's call starts the clock.
  voice,

  /// Read from older settings only, and ignored.
  beep,
}

/// Timer settings > Arming.
enum Arming {
  /// The timer arms for the next target by itself.
  auto,

  /// The scorer taps "12 Seconds" on Record for each target; the timer then listens for 12 s (ADR-030).
  tap,
}

/// How the timer is started for each target (Timer settings > Arming). The default is tap arming ("12 Seconds" on Record), for a shooter alone too (ADR-030).
final class TimingPreferences {
  /// Voice call and tap arming.
  TimingPreferences({this.startSignal = StartSignal.voice, this.arming = Arming.tap});

  /// Tap arming: how long the timer listens after a tap on "12 Seconds" before it stops (ADR-030).
  static const Duration listenWindow = Duration(seconds: 12);

  /// Reads the map written by [toJson]; a missing or unknown value keeps its default.
  factory TimingPreferences.fromJson(Map<String, Object?> json) {
    final p = TimingPreferences();
    for (final s in StartSignal.values) {
      if (s.name == json['startSignal']) p.startSignal = s;
    }
    for (final a in Arming.values) {
      if (a.name == json['arming']) p.arming = a;
    }
    return p;
  }

  /// Kept for the file format; a stored beep is ignored (ADR-036).
  StartSignal startSignal;

  /// Auto or tap.
  Arming arming;

  /// The keys Swift's `Codable` writes.
  Map<String, Object?> toJson() => {'startSignal': startSignal.name, 'arming': arming.name};

  /// A separate value with the same fields.
  TimingPreferences copy() => TimingPreferences(startSignal: startSignal, arming: arming);

  @override
  bool operator ==(Object other) =>
      other is TimingPreferences && other.startSignal == startSignal && other.arming == arming;

  @override
  int get hashCode => Object.hash(startSignal, arming);
}

/// What the detector should do after a step of the flow.
final class TimerCommand {
  const TimerCommand._(this._kind, {this.beep = false, this.once = false});

  /// Arm the detector; [beep] starts the clock with the phone's beep, [once] disarms after one target.
  const TimerCommand.arm({required bool beep, required bool once}) : this._(1, beep: beep, once: once);

  /// Leave the detector as it is.
  static const none = TimerCommand._(0);

  /// Stop timing targets; the microphone keeps running.
  static const disarm = TimerCommand._(2);

  final int _kind;

  /// Start with the beep (only for an arm command).
  final bool beep;

  /// One target, then disarm (only for an arm command).
  final bool once;

  /// True for an arm command.
  bool get isArm => _kind == 1;

  @override
  bool operator ==(Object other) =>
      other is TimerCommand && other._kind == _kind && other.beep == beep && other.once == once;

  @override
  int get hashCode => Object.hash(_kind, beep, once);

  @override
  String toString() => switch (_kind) {
    0 => 'none',
    2 => 'disarm',
    _ => 'arm(beep: $beep, once: $once)',
  };
}

/// What the timer is waiting for.
enum TimingPhase {
  /// Timer not running.
  off,

  /// Round not started yet.
  wait,

  /// Tap arming: waiting for the scorer to tap Arm.
  idle,

  /// Listening for the call.
  armed,

  /// Call and 1st shot heard, waiting for a 2nd shot.
  timing,

  /// The target on screen has its time (or none); waiting for direction and result.
  entry,

  /// The target on screen is complete; the scorer moves on or re-times it.
  review,

  /// All 25 targets recorded.
  done,
}

/// Where a finished target's times go.
final class Placement {
  /// Creates the value.
  const Placement({required this.index, required this.firstShot, this.secondShot, this.callLevel});

  /// The target, 0...24.
  final int index;

  /// Call to 1st shot, seconds, to the millisecond.
  final double firstShot;

  /// Call to 2nd shot, seconds.
  final double? secondShot;

  /// Call level, dB, one decimal.
  final double? callLevel;

  @override
  bool operator ==(Object other) =>
      other is Placement &&
      other.index == index &&
      other.firstShot == firstShot &&
      other.secondShot == secondShot &&
      other.callLevel == callLevel;

  @override
  int get hashCode => Object.hash(index, firstShot, secondShot, callLevel);
}

/// Which target the next time goes to, and what the timer is waiting for. A port of the 7.0.7 page's live timing
/// (`slot`, `waitState`, `arm`, `onFirst`, `onTarget`, `skip`, `here`, `noTarget`): live timing is locked to the
/// target on screen; after its call and shots the timer stops listening until direction and result are entered,
/// then arms for the next open target. Shots fired while a result is being entered are therefore never counted.
/// Pure: the Record model applies the commands to the timer and the times to the `RoundSession`.
///
/// Swift's `TimingFlow` is a value type whose steps are `mutating`; this is a class the Record model owns.
final class TimingFlow {
  TimingPhase _phase = TimingPhase.off;
  String _status = 'Shot timer off.';
  int? _forced;
  int? _timingFor;
  DateTime? _noTargetAt;
  DateTime? _listenUntil;

  /// Tap arming: when the 12 s after the tap end. Null when the timer is not listening on a tap (ADR-030).
  DateTime? get listenUntil => _listenUntil;

  /// What the timer is waiting for.
  TimingPhase get phase => _phase;

  /// The line under the timer.
  String get status => _status;

  /// Re-time: the target that takes a time even though it is complete.
  int? get forced => _forced;

  /// The target the call and 1st shot belong to, fixed when the 1st shot is heard.
  int? get timingFor => _timingFor;

  /// When NO TARGET was pressed; events within 400 ms belong to the cleared clay and are dropped.
  DateTime? get noTargetAt => _noTargetAt;

  /// Start signal and arming.
  TimingPreferences preferences = TimingPreferences();

  /// Release delay, ms: the status line shows shot times from clay release (ADR-026).
  double releaseDelayMs = 0;

  /// A call-to-shot time as the status line shows it: from clay release, '–' when not after the release.
  String _shown(double seconds) {
    final t = ReleaseTime.of(seconds, delayMs: releaseDelayMs);
    return t == null ? '–' : JSText.fixed(t, 3);
  }

  /// How long after NO TARGET the detector's events are dropped.
  static const noTargetGuard = Duration(milliseconds: 400);

  bool _inGuard(DateTime now) {
    final at = _noTargetAt;
    return at != null && now.difference(at) < noTargetGuard;
  }

  // rules

  /// The target that can take a time now, or null. `slot()` in the page.
  int? slot(RoundSession s) {
    final i = s.index, r = s.round;
    if (r.firstShot[i] != null || s.skipped.contains(i)) return null;
    return r.isIncomplete(i) || _forced == i ? i : null;
  }

  /// What the timer waits for when no target can take a time. `waitState()` in the page.
  TimingPhase waitPhase(RoundSession s) {
    if (!s.hasStarted) return TimingPhase.wait;
    if (s.round.isComplete) return TimingPhase.done;
    final i = s.index;
    if ((s.round.firstShot[i] != null || s.skipped.contains(i)) && s.round.isIncomplete(i)) return TimingPhase.entry;
    return TimingPhase.review;
  }

  /// "Target 3 · Station 5".
  static String slotText(int i, Round r) => 'Target ${i + 1} · Station ${r.station(i)}';

  /// The status line of a waiting phase.
  String waitMessage(TimingPhase p, RoundSession s) {
    final i = s.index;
    switch (p) {
      case TimingPhase.done:
        return 'All 25 targets recorded.';
      case TimingPhase.entry:
        return 'Target ${i + 1}${s.round.firstShot[i] != null ? ' timed.' : ': no time.'}'
            ' Enter direction and result. The timer then arms for the next target.';
      case TimingPhase.review:
        return 'Target ${i + 1} is complete. Tap Time T${i + 1} to time it again, or go to an open target.';
      case TimingPhase.off || TimingPhase.wait || TimingPhase.idle || TimingPhase.armed || TimingPhase.timing:
        return 'Start the round. Timing begins at the first call.';
    }
  }

  // steps

  /// The microphone stopped.
  void timerStopped() {
    _phase = TimingPhase.off;
    _timingFor = null;
    _listenUntil = null;
    _status = 'Shot timer off.';
  }

  /// Arms for the target on screen, or says what the timer waits for. [manual] is a tap on "12 Seconds" (or
  /// Re-time). With tap arming a manual arm listens for [TimingPreferences.listenWindow] only; see [windowClosed].
  TimerCommand arm(RoundSession s, {bool manual = false, required bool running, DateTime? now}) {
    _listenUntil = null;
    if (!running) {
      _phase = TimingPhase.off;
      return TimerCommand.none;
    }
    _timingFor = null;
    final t = s.hasStarted ? slot(s) : null;
    if (t == null) {
      _phase = waitPhase(s);
      _status = waitMessage(_phase, s);
      return TimerCommand.disarm;
    }
    final label = slotText(t, s.round);
    if (preferences.arming == Arming.tap && !manual) {
      _phase = TimingPhase.idle;
      _status = '$label. Tap 12 Seconds on Record when the athlete is ready.';
      return TimerCommand.disarm;
    }
    _phase = TimingPhase.armed;
    final window = preferences.arming == Arming.tap;
    if (window) _listenUntil = (now ?? DateTime.now()).add(TimingPreferences.listenWindow);
    _status = window ? '$label. Listening for the call for 12 s.' : '$label. Listening for the call.';
    return TimerCommand.arm(beep: false, once: window);
  }

  /// Tap arming: the 12 s after the tap are over. Still listening (no 1st shot yet): stop, and wait for the next
  /// tap. A target being timed, or anything else on screen, is left alone.
  TimerCommand windowClosed(RoundSession s, {DateTime? now}) {
    final until = _listenUntil;
    if (_phase != TimingPhase.armed || until == null || (now ?? DateTime.now()).isBefore(until)) {
      return TimerCommand.none;
    }
    _listenUntil = null;
    _phase = TimingPhase.idle;
    _status = '${slotText(s.index, s.round)}. No shot in 12 s. Tap 12 Seconds on Record again.';
    return TimerCommand.disarm;
  }

  /// The detector heard the call and a 1st shot.
  void firstShot({required double ms, required RoundSession session, DateTime? now}) {
    if (_inGuard(now ?? DateTime.now())) return;
    _phase = TimingPhase.timing;
    _listenUntil = null;
    _timingFor = slot(session);
    final t = _timingFor;
    _status = '${t == null ? '' : 'Target ${t + 1}: '}1st shot ${_shown(ms / 1000)} s. Waiting for a 2nd shot.';
  }

  /// The detector finished a target. Returns where the times go (the caller records them in the session; null
  /// means: drop them) and the command for the detector. Call [afterTiming] with the updated session to finish.
  (Placement?, TimerCommand) target({
    required double firstMs,
    required double? secondMs,
    required double? callDb,
    required RoundSession session,
    DateTime? now,
  }) {
    final s = session;
    if (!s.hasStarted) {
      _phase = TimingPhase.wait;
      _status = waitMessage(TimingPhase.wait, s);
      return (null, TimerCommand.disarm);
    }
    if (_inGuard(now ?? DateTime.now())) return (null, TimerCommand.none);
    final i = _timingFor ?? slot(s);
    _timingFor = null;
    if (i == null || s.round.firstShot[i] != null) return (null, arm(s, running: true));
    // the page's r3(t / 1000) and Math.round(callDb * 10) / 10
    double seconds(double ms) => JSMath.round(ms / 1000 * 1000) / 1000;
    final level = callDb != null && callDb.isFinite ? JSMath.round(callDb * 10) / 10 : null;
    _forced = null;
    return (
      Placement(
        index: i,
        firstShot: seconds(firstMs),
        secondShot: secondMs == null ? null : seconds(secondMs),
        callLevel: level,
      ),
      TimerCommand.disarm,
    );
  }

  /// Second half of [target]: the session now holds the times of [placed].
  TimerCommand afterTiming({required int placed, required RoundSession session}) {
    final s = session, r = s.round;
    final second = r.secondShot[placed];
    final done =
        'Target ${placed + 1}: ${_shown(r.firstShot[placed] ?? 0)} s'
        '${second == null ? '' : ', 2nd ${_shown(second)} s'}. ';
    if (placed != s.index && slot(s) != null) {
      // the scorer already entered this target and moved on: arm for the target on screen
      final c = arm(s, running: true);
      _status = done + _status;
      return c;
    }
    final i = s.index;
    _phase = !r.isIncomplete(i) ? (r.isComplete ? TimingPhase.done : TimingPhase.review) : TimingPhase.entry;
    _status =
        done +
        switch (_phase) {
          TimingPhase.entry => 'Enter direction and result.',
          TimingPhase.review => 'Go to the next open target.',
          _ => '',
        };
    return TimerCommand.disarm;
  }

  /// Skip: no time for the target on screen. The caller marks it skipped in the session first.
  TimerCommand skipped(int index) {
    _phase = TimingPhase.entry;
    _status = 'Target ${index + 1}: no time. Enter direction and result.';
    return TimerCommand.disarm;
  }

  /// Re-time T#: the caller cleared the target's times in the session; time it again even if complete.
  TimerCommand retime(RoundSession s, {required bool running, DateTime? now}) {
    _forced = s.index;
    return arm(s, manual: true, running: running, now: now);
  }

  /// NO TARGET: drop what the detector heard and re-arm for the same target. The caller cleared the target.
  TimerCommand noTarget(RoundSession s, {required bool running, DateTime? now}) {
    _timingFor = null;
    _forced = null;
    _noTargetAt = now ?? DateTime.now();
    final i = s.index;
    final said = 'No target. Target ${i + 1} stays at station ${s.round.station(i)}.';
    if (!running) {
      _status = '$said Record it when the clay is thrown.';
      return TimerCommand.none;
    }
    final c = arm(s, running: true);
    _status = '$said Timer reset. $_status';
    return c;
  }

  /// Any other change on the Record screen (entry, undo, moving between targets).
  TimerCommand changed(RoundSession s, {required bool running}) {
    if (_phase == TimingPhase.timing) return TimerCommand.none; // a target is being timed; its result arrives next
    return arm(s, running: running);
  }

  /// Undo of a timing or skip on the target on screen makes it take a time again.
  TimerCommand undid({required int index, required RoundSession session, required bool running}) {
    if (index == session.index) _forced = index;
    return changed(session, running: running);
  }

  /// The capture was rebuilt (a receiver plugged in or pulled out, or the watchdog). It comes up disarmed with a
  /// new detector, so a target between call and shot is lost: arm again for the target on screen.
  ///
  /// Swift re-arms only from `armed`. On Android the rebuild also happens between call and shot, and the flow would
  /// then wait in `timing` for a result that never comes, so `timing` is re-armed too.
  TimerCommand restarted(RoundSession s) {
    if (_phase != TimingPhase.armed && _phase != TimingPhase.timing) return TimerCommand.none;
    return arm(s, running: true);
  }
}
