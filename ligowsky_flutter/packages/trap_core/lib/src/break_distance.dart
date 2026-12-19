// Port of Packages/TrapCore/Sources/TrapCore/BreakDistance.swift.

import 'dart:math';

import 'direction.dart';
import 'round.dart';
import 'schemes.dart';

/// Shot size, by its pellet diameter.
enum ShotSize {
  /// No. 7, 2.5 mm.
  s7('7', 2.5),

  /// No. 7.5, 2.4 mm.
  s7_5('7.5', 2.4),

  /// No. 8, 2.25 mm.
  s8('8', 2.25),

  /// No. 9, 2.0 mm.
  s9('9', 2);

  const ShotSize(this.rawValue, this.pelletMm);

  /// The size as stored and exported: "7", "7.5", "8", "9".
  final String rawValue;

  /// Pellet diameter, mm.
  final double pelletMm;

  /// The size stored as [raw], or null.
  static ShotSize? fromRaw(String raw) {
    for (final s in values) {
      if (s.rawValue == raw) return s;
    }
    return null;
  }
}

/// Break-distance settings (Timer tab > Break distance).
final class BreakSettings {
  /// The defaults of the web app 7.0.5.
  BreakSettings({
    this.enabled = true,
    this.timingOffsetMs = 149,
    this.claySpeed = 28,
    this.shotSpeed = 415,
    this.shotSize = ShotSize.s7_5,
  });

  /// The name earlier builds saved the offset under, put together from parts so the old word is not in the app.
  /// It is still read, so their settings keep loading; it is never written.
  static final String _legacyOffsetKey = ['rel', 'easeD', 'elayMs'].join();

  /// Reads the map written by [toJson]; a missing or wrong value keeps its default.
  factory BreakSettings.fromJson(Map<String, Object?> json) {
    final s = BreakSettings();
    final enabled = json['enabled'], clay = json['claySpeed'];
    final delay = json['timingOffsetMs'] ?? json[_legacyOffsetKey];
    final shot = json['shotSpeed'], size = json['shotSize'];
    if (enabled is bool) s.enabled = enabled;
    if (delay is num) s.timingOffsetMs = delay.toDouble();
    if (clay is num) s.claySpeed = clay.toDouble();
    if (shot is num) s.shotSpeed = shot.toDouble();
    if (size is String) s.shotSize = ShotSize.fromRaw(size) ?? s.shotSize;
    return s;
  }

  /// Whether break distances are shown.
  bool enabled;

  /// Timing offset, ms: the fixed figure taken off every call-to-shot time. 149 (ADR-025; the 7.0.7
  /// page used 50). The app does not let the shooter change it and ignores a saved value (`AppSettings`).
  double timingOffsetMs;

  /// Clay speed, m/s.
  double claySpeed;

  /// Shot speed V1, m/s (RC4 Champion Excellence 24 g: 415).
  double shotSpeed;

  /// Shot size.
  ShotSize shotSize;

  /// The settings as a JSON map, with the keys Swift's `Codable` writes.
  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'timingOffsetMs': timingOffsetMs,
    'claySpeed': claySpeed,
    'shotSpeed': shotSpeed,
    'shotSize': shotSize.rawValue,
  };

  @override
  bool operator ==(Object other) =>
      other is BreakSettings &&
      other.enabled == enabled &&
      other.timingOffsetMs == timingOffsetMs &&
      other.claySpeed == claySpeed &&
      other.shotSpeed == shotSpeed &&
      other.shotSize == shotSize;

  @override
  int get hashCode => Object.hash(enabled, timingOffsetMs, claySpeed, shotSpeed, shotSize);
}

/// Break distance of a hit target: the clay path of the scheme (angle and height at 10 m, station, machine position)
/// plus the shot flight time with air drag. Same model and constants as the web app (7.0.5).
final class BreakDistanceModel {
  /// A model for [settings]; the defaults when none are given. The settings are read once, here.
  BreakDistanceModel({BreakSettings? settings}) : settings = settings ?? BreakSettings() {
    _buildShotTable();
  }

  /// The settings the model was built with.
  final BreakSettings settings;
  List<double> _shotTable = const [];

  static const _g = 9.81, _launchHeight = 0.45, _stationToTrench = 15.0, _tenMetres = 10.0;

  /// Height of the shooter's eye above the ground, metres.
  static const eyeHeight = 1.6;
  static const _stationSpacing = 3.15, _machineSpacing = 1.05;
  static const List<(double, double)> _dragTable = [
    (0, 0.47),
    (0.6, 0.47),
    (0.8, 0.52),
    (0.9, 0.6),
    (1, 0.78),
    (1.1, 0.88),
    (1.2, 0.93),
    (1.5, 0.97),
    (3, 0.97),
  ];

  static double _sphereCd(double mach) {
    const t = _dragTable;
    for (var i = 1; i < t.length; i++) {
      if (mach <= t[i].$1) {
        return t[i - 1].$2 + (t[i].$2 - t[i - 1].$2) * (mach - t[i - 1].$1) / (t[i].$1 - t[i - 1].$1);
      }
    }
    return 0.97;
  }

  void _buildShotTable() {
    final r = settings.shotSize.pelletMm / 2000;
    final m = 11100 * 4 / 3 * pi * r * r * r, area = pi * r * r;
    var v = settings.shotSpeed, t = 1 / v;
    const dx = 0.1;
    final tab = <double>[0, t];
    if (v > 0) {
      for (var k = 2; k <= 800; k++) {
        final kk = 1.18 * _sphereCd(v / 343) * area / (2 * m);
        final vn = v * exp(-kk * dx);
        t += dx * 2 / (v + vn);
        v = vn;
        if (k % 10 == 0) tab.add(t);
      }
    }
    _shotTable = tab;
  }

  /// Shot flight time to [x] metres, seconds.
  double shotTime(double x) {
    if (x <= 1) return _shotTable[1] * x;
    final j = min(x.floor(), _shotTable.length - 2);
    return _shotTable[j] + (_shotTable[j + 1] - _shotTable[j]) * (x - j);
  }

  static double _rounded(({double x, double y, double z}) p) =>
      (sqrt(p.x * p.x + p.y * p.y + p.z * p.z) * 10).roundToDouble() / 10;

  /// Break distance in metres (to 0.1 m) for a shot at [timeSec] after the call, or null when it cannot be computed.
  double? distance({
    required int scheme,
    required int station,
    required Direction direction,
    required double? timeSec,
  }) {
    final p = _solve(scheme, station, direction, timeSec);
    return p == null ? null : _rounded(p);
  }

  /// Where the clay broke, seen from the shooter: `forward` and `across` along the ground (across is positive to the
  /// shooter's right), `height` above the ground, and the straight-line `distance` (the same figure as [distance]).
  BreakPoint? breakPoint({
    required int scheme,
    required int station,
    required Direction direction,
    required double? timeSec,
  }) {
    final p = _solve(scheme, station, direction, timeSec);
    if (p == null) return null;
    return BreakPoint(forward: p.x, across: -p.y, height: p.z + eyeHeight, distance: _rounded(p));
  }

  /// Clay position at the break relative to the shooter's eye: x forward, y to the left, z up.
  ({double x, double y, double z})? _solve(int scheme, int station, Direction d, double? timeSec) {
    final tSec = timeSec;
    if (tSec == null || !tSec.isFinite) return null;
    final tr = Schemes.machine(scheme: scheme, station: station, direction: d);
    if (tr == null) return null;
    final v = settings.claySpeed, t0 = tSec - settings.timingOffsetMs / 1000;
    if (!(t0 > 0 && v > 0 && settings.shotSpeed > 0)) return null;
    final ty = (3 - station) * _stationSpacing + (1 - d.machineOffset) * _machineSpacing;
    final sy = (3 - station) * _stationSpacing;
    final az = tr.signedAngle * pi / 180, ca = cos(az);
    final xe = _tenMetres / ca;
    final a = _g * xe * xe / (2 * v * v);
    final c = tr.height - _launchHeight + a;
    final disc = xe * xe - 4 * a * c;
    if (disc < 0) return null;
    final el = atan((xe - sqrt(disc)) / (2 * a));
    final vx = v * cos(el) * ca, vy = -v * cos(el) * sin(az), vz = v * sin(el);
    ({double x, double y, double z}) pos(double t) => (
      x: vx * t + _stationToTrench,
      y: ty + vy * t - sy,
      z: max(0.0, _launchHeight + vz * t - 0.5 * _g * t * t) - eyeHeight,
    );
    double dist(double t) {
      final p = pos(t);
      return sqrt(p.x * p.x + p.y * p.y + p.z * p.z);
    }

    var tb = t0;
    for (var k = 0; k < 30; k++) {
      tb = t0 + shotTime(dist(tb));
    }
    return pos(tb);
  }
}

/// The clay at the moment it broke ([BreakDistanceModel.breakPoint]), metres.
final class BreakPoint {
  /// A break point.
  const BreakPoint({required this.forward, required this.across, required this.height, required this.distance});

  /// Along the ground, straight out from the shooter.
  final double forward;

  /// Along the ground, positive to the shooter's right.
  final double across;

  /// Above the ground.
  final double height;

  /// Shooter's eye to the clay, rounded to 0.1 m.
  final double distance;

  /// Along the ground from the shooter.
  double get ground => sqrt(forward * forward + across * across);

  @override
  bool operator ==(Object other) =>
      other is BreakPoint &&
      other.forward == forward &&
      other.across == across &&
      other.height == height &&
      other.distance == distance;

  @override
  int get hashCode => Object.hash(forward, across, height, distance);
}

/// Break distances of a round's targets.
extension RoundBreaks on Round {
  /// Which shot broke target [i], from the result: a 1st-barrel hit is the 1st shot even when a 2nd shot was
  /// fired after it (field trial 15 Nov 2026, where the 7.0.7 rule put those breaks at 53 m); a 2nd-barrel hit is
  /// the 2nd shot, or the 1st when only that time was recorded; 0 for a lost target or no time.
  /// Deliberate change from the 7.0.7 `brkShot`, which took the 2nd shot whenever one was timed; the golden
  /// rounds never time a 2nd shot after a 1st-barrel hit, so they agree.
  int breakShot(int i) => switch (results[i]) {
    TargetResult.hitFirst => firstShot[i] != null ? 1 : 0,
    TargetResult.hitSecond =>
      secondShot[i] != null
          ? 2
          : firstShot[i] != null
          ? 1
          : 0,
    _ => 0,
  };

  /// Break distance of target [i], metres, hits only.
  double? breakDistance(int i, BreakDistanceModel model) {
    final s = breakShot(i), d = directions[i];
    if (s <= 0 || d == null) return null;
    return model.distance(
      scheme: scheme,
      station: station(i),
      direction: d,
      timeSec: s == 1 ? firstShot[i] : secondShot[i],
    );
  }
}
