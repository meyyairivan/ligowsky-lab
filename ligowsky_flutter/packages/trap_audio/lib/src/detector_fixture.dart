// Port of Packages/ShotTimer/Sources/ShotTimer/DetectorFixture.swift. Pure Dart.
import 'dart:convert';

import 'package:trap_io/trap_io.dart';

import 'timer_types.dart';

/// Expected times for one target, ms from the call onset, as read off the waveform.
class FixtureTarget {
  /// Creates the value.
  const FixtureTarget(this.firstMs, [this.secondMs]);

  /// Call to 1st shot.
  final double firstMs;

  /// Call to 2nd shot, or null when there was one shot.
  final double? secondMs;
}

/// Timer settings the recording was made with; fields left out keep the app's defaults.
class FixtureSettings {
  /// Creates the overrides.
  const FixtureSettings({this.callDb, this.shotDb, this.gateDb, this.secondWinMs, this.offset});

  /// Reads the `settings` object of a fixture.
  factory FixtureSettings.fromJson(Map<String, Object?> j) {
    double? d(String k) => (j[k] as num?)?.toDouble();
    return FixtureSettings(
      callDb: d('callDb'),
      shotDb: d('shotDb'),
      gateDb: d('gateDb'),
      secondWinMs: d('secondWinMs'),
      offset: d('offset'),
    );
  }

  /// Call threshold.
  final double? callDb;

  /// Shot threshold.
  final double? shotDb;

  /// A fixed gate.
  final double? gateDb;

  /// 2nd shot window.
  final double? secondWinMs;

  /// Calibration.
  final double? offset;

  /// The app's `TimerSettings` with these overrides applied.
  TimerSettings get timerSettings {
    final s = TimerSettings();
    if (callDb != null) s.callDb = callDb!;
    if (shotDb != null) s.shotDb = shotDb!;
    if (gateDb != null) {
      s.gateDb = gateDb;
      s.gateMode = CallGateMode.fixed;
    }
    if (secondWinMs != null) s.secondWinMs = secondWinMs!;
    if (offset != null) s.offset = offset!;
    return s;
  }
}

/// What kind of difference a [FixtureMismatch] is.
enum FixtureMismatchKind {
  /// Expected but not detected.
  missing,

  /// Detected but not expected.
  extra,

  /// The 1st shot time is off.
  first,

  /// The 2nd shot time is off, or one side has none.
  second,
}

/// One difference between the fixture and the detector.
class FixtureMismatch {
  /// Creates the value.
  const FixtureMismatch(this.target, this.kind, {this.expected, this.got});

  /// Target number, from 1.
  final int target;

  /// Which difference.
  final FixtureMismatchKind kind;

  /// The fixture's time, for `first` and `second`.
  final double? expected;

  /// The detector's time, for `first` and `second`.
  final double? got;

  static String _ms(double? v) => v == null ? 'none' : '$v ms';

  /// Worded as the Swift `Mismatch.description`.
  String get description => switch (kind) {
    FixtureMismatchKind.missing => 'target $target: expected but not detected',
    FixtureMismatchKind.extra => 'target $target: detected but not expected',
    FixtureMismatchKind.first => 'target $target: 1st shot expected ${_ms(expected)}, got ${_ms(got)}',
    FixtureMismatchKind.second => 'target $target: 2nd shot expected ${_ms(expected)}, got ${_ms(got)}',
  };

  @override
  String toString() => description;
}

/// One recording with known answers: the detector regression set. A fixture is a JSON file beside its audio in
/// `Tools/detector-fixtures/`; the regression runner and the tests run every one. Tolerance from the phase plan:
/// 7 ms on the call to 1st shot interval.
class DetectorFixture {
  /// Creates a fixture.
  const DetectorFixture({
    required this.name,
    required this.audio,
    required this.targets,
    this.receiver,
    this.notes,
    this.settings,
    this.toleranceMs,
  });

  /// Reads the JSON of one fixture. Throws a [FormatException] or a [TypeError] when a required field is missing.
  factory DetectorFixture.fromJson(Map<String, Object?> j) => DetectorFixture(
    name: j['name']! as String,
    audio: j['audio']! as String,
    targets: [
      for (final t in (j['targets']! as List<Object?>).cast<Map<String, Object?>>())
        FixtureTarget((t['firstMs']! as num).toDouble(), (t['secondMs'] as num?)?.toDouble()),
    ],
    receiver: j['receiver'] as String?,
    notes: j['notes'] as String?,
    settings: j['settings'] == null ? null : FixtureSettings.fromJson(j['settings']! as Map<String, Object?>),
    toleranceMs: (j['toleranceMs'] as num?)?.toDouble(),
  );

  /// For people.
  final String name;

  /// File name of the audio, beside the JSON.
  final String audio;

  /// For people: which receiver.
  final String? receiver;

  /// For people: anything that should be rejected.
  final String? notes;

  /// What differs from the app's defaults.
  final FixtureSettings? settings;

  /// The tolerance, when not 7 ms.
  final double? toleranceMs;

  /// In order of appearance.
  final List<FixtureTarget> targets;

  /// The plan's tolerance when the fixture does not say otherwise.
  static const defaultToleranceMs = 7.0;

  /// The settings to time this recording with.
  TimerSettings get timerSettings => settings?.timerSettings ?? TimerSettings();

  /// Reads one fixture. The audio path is resolved beside the JSON.
  static ({DetectorFixture fixture, String audio}) load(String jsonPath) {
    final file = File(jsonPath);
    final fixture = DetectorFixture.fromJson(jsonDecode(file.readAsStringSync()) as Map<String, Object?>);
    return (fixture: fixture, audio: '${file.parent.path}${Platform.pathSeparator}${fixture.audio}');
  }

  /// Every `*.json` in [folder] that decodes as a fixture, sorted by file name. Missing folder: empty.
  static List<({DetectorFixture fixture, String audio})> all(String folder) {
    final dir = Directory(folder);
    if (!dir.existsSync()) return [];
    final files = [
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.json')) f.path,
    ]..sort();
    final out = <({DetectorFixture fixture, String audio})>[];
    for (final f in files) {
      try {
        out.add(load(f));
      } on Object {
        // not a fixture (as Swift's `try? load`)
      }
    }
    return out;
  }

  /// `Tools/detector-fixtures` of this repository, found by walking up from [from] (the working directory by
  /// default); null outside a checkout.
  static String? repositoryFolder({String? from}) {
    var dir = Directory(from ?? Directory.current.path).absolute;
    for (var i = 0; i < 8; i++) {
      final candidate = Directory(
        '${dir.path}${Platform.pathSeparator}Tools${Platform.pathSeparator}detector-fixtures',
      );
      if (candidate.existsSync()) return candidate.path;
      if (dir.parent.path == dir.path) break;
      dir = dir.parent;
    }
    return null;
  }

  /// Compares the detector's targets with the expected ones, in order.
  List<FixtureMismatch> mismatches(List<TimedTarget> got) {
    final tol = toleranceMs ?? defaultToleranceMs;
    final out = <FixtureMismatch>[];
    final n = targets.length > got.length ? targets.length : got.length;
    for (var i = 0; i < n; i++) {
      if (i >= targets.length) {
        out.add(FixtureMismatch(i + 1, FixtureMismatchKind.extra));
        continue;
      }
      if (i >= got.length) {
        out.add(FixtureMismatch(i + 1, FixtureMismatchKind.missing));
        continue;
      }
      final e = targets[i], g = got[i];
      if ((e.firstMs - g.firstMs).abs() > tol) {
        out.add(FixtureMismatch(i + 1, FixtureMismatchKind.first, expected: e.firstMs, got: g.firstMs));
      }
      final a = e.secondMs, b = g.secondMs;
      final ok = (a == null && b == null) || (a != null && b != null && (a - b).abs() <= tol);
      if (!ok) out.add(FixtureMismatch(i + 1, FixtureMismatchKind.second, expected: a, got: b));
    }
    return out;
  }
}
