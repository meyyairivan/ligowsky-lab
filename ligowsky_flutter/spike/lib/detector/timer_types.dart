// Dart port of the parts of Packages/ShotTimer/Sources/ShotTimer/TimerTypes.swift and CallGate.swift that the
// A0 spike needs: the settings, one timed target, and the automatic call gate.
import 'audio_detector.dart';

/// How the call gate is set. Auto is the 7.0.7 default.
enum CallGateMode { auto, fixed, off }

/// `TimerSettings`.
class TimerSettings {
  double callDb = 85;
  double shotDb = 112;
  double echoMs = 120;
  double offset = 120;
  double minCallMs = 80;
  double secondWinMs = 1000;
  double? gateDb;
  CallGateMode gateMode = CallGateMode.auto;
  double gateMargin = 6;

  TimerSettings();

  /// Tolerant: settings saved before the auto gate load with it on, or as fixed when they held a gate value.
  factory TimerSettings.fromJson(Map<String, dynamic> j) {
    final s = TimerSettings();
    double? d(String k) => (j[k] as num?)?.toDouble();
    s.callDb = d('callDb') ?? s.callDb;
    s.shotDb = d('shotDb') ?? s.shotDb;
    s.echoMs = d('echoMs') ?? s.echoMs;
    s.offset = d('offset') ?? s.offset;
    s.minCallMs = d('minCallMs') ?? s.minCallMs;
    s.secondWinMs = d('secondWinMs') ?? s.secondWinMs;
    s.gateDb = d('gateDb');
    final m = j['gateMode'] as String?;
    s.gateMode = m == null
        ? (s.gateDb == null ? CallGateMode.auto : CallGateMode.fixed)
        : CallGateMode.values.firstWhere((e) => e.name == m);
    s.gateMargin = d('gateMargin') ?? s.gateMargin;
    return s;
  }

  Map<String, dynamic> toJson() => {
        'callDb': callDb,
        'shotDb': shotDb,
        'echoMs': echoMs,
        'offset': offset,
        'minCallMs': minCallMs,
        'secondWinMs': secondWinMs,
        if (gateDb != null) 'gateDb': gateDb,
        'gateMode': gateMode.name,
        'gateMargin': gateMargin,
      };

  /// What the detector receives; `gateDb` as it stands (`CallGate.resolved` sets it before this is read).
  DetectorConfig get detectorConfig => DetectorConfig(
        callDb: callDb,
        shotDb: shotDb,
        echoMs: echoMs,
        offset: offset,
        minCallMs: minCallMs,
        secondWinMs: secondWinMs,
        gateDb: gateDb,
      );

  /// `CallGate.resolved`: these settings with `gateDb` set to the gate in force.
  TimerSettings resolved({required List<double?> callLevels, required bool beep}) =>
      TimerSettings.fromJson(toJson())
        ..gateDb = CallGate.value(this, callLevels: callLevels, beep: beep);
}

/// One timed target: call to 1st shot, optional 2nd shot, call level.
class TimedTarget {
  const TimedTarget({required this.firstMs, this.secondMs, this.callDb});
  final double firstMs;
  final double? secondMs;
  final double? callDb;
}

/// The 7.0.7 automatic call gate (`gateValue` in the page).
abstract final class CallGate {
  /// Timed targets the gate waits for before it starts.
  static const warmUp = 3;

  /// Most recent call levels the median is taken over.
  static const window = 10;

  /// The gate the detector should use, dB, or null for no gate.
  static double? value(TimerSettings s, {required List<double?> callLevels, required bool beep}) {
    if (beep) return null;
    switch (s.gateMode) {
      case CallGateMode.off:
        return null;
      case CallGateMode.fixed:
        return s.gateDb;
      case CallGateMode.auto:
        final v = callLevels.whereType<double>().where((x) => x.isFinite).toList();
        if (v.length < warmUp) return null;
        return median(v.sublist(v.length > window ? v.length - window : 0)) - s.gateMargin;
    }
  }

  /// One line for the Timer tab and Settings, worded as the page's `showGate`.
  static String status(TimerSettings s, {required List<double?> callLevels, required bool beep}) {
    if (beep || s.gateMode == CallGateMode.off) return 'Call gate off.';
    final g = value(s, callLevels: callLevels, beep: beep);
    if (g == null) {
      return s.gateMode == CallGateMode.auto ? 'Call gate starts after $warmUp timed targets.' : 'Call gate off.';
    }
    if (s.gateMode == CallGateMode.fixed) return 'Call gate: ${jsRound(g)} dB (fixed).';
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
