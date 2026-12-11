// Dart port of FileAnalyzer.swift and DetectorFixture.swift: "time a recording" through the same detector the
// live path uses, and compare the result with a fixture's expected times.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'audio_detector.dart';
import 'timer_types.dart';
import 'wav.dart';

/// Everything the detector reported for one file, in order.
class AnalysisResult {
  final List<TimedTarget> targets = [];
  final List<Reject> rejects = [];
  double seconds = 0;
  double sampleRate = 0;
  int channels = 0;
  List<double> get firstMs => targets.map((t) => t.firstMs).toList();
}

abstract final class FileAnalyzer {
  /// Times the WAV file at `path`. Throws `WavFormatException` when it cannot be read.
  static AnalysisResult time(String path, {TimerSettings? settings}) {
    final wav = readWav(path);
    return timeSamples(wav.samples, wav.sampleRate.toDouble(), wav.channels, settings: settings);
  }

  /// Times interleaved samples: 1024-frame buffers (the engine's tap size), armed for every target.
  static AnalysisResult timeSamples(Float32List samples, double sampleRate, int channels, {TimerSettings? settings}) {
    final s = settings ?? TimerSettings();
    final result = AnalysisResult();
    final detector = AudioDetector()..setConfig(s.detectorConfig);
    detector.onTarget = (t1, t2, db) => result.targets.add(TimedTarget(firstMs: t1, secondMs: t2, callDb: db));
    detector.onReject = result.rejects.add;
    detector.setup(sampleRate);
    detector.arm(beep: false, once: false); // stay armed: every target in the file counts

    const frames = 1024;
    final total = samples.length ~/ channels;
    var position = 0;
    while (position < total) {
      final want = (total - position) < frames ? total - position : frames;
      detector.process(Float32List.sublistView(samples, position * channels, (position + want) * channels), want, channels);
      position += want;
    }
    // A 2nd shot window still open at the end of the file closes only when more samples arrive; feed silence
    // for the window plus a margin so the last target is reported.
    final tail = ((s.secondWinMs / 1000 + 0.2) * sampleRate).toInt();
    detector.process(Float32List(tail * channels), tail, channels);

    result.seconds = total / sampleRate;
    result.sampleRate = sampleRate;
    result.channels = channels;
    return result;
  }
}

/// Expected times for one target, ms from the call onset, as read off the waveform.
class FixtureTarget {
  const FixtureTarget(this.firstMs, [this.secondMs]);
  final double firstMs;
  final double? secondMs;
}

/// One recording with known answers (`Tools/detector-fixtures/*.json`).
class DetectorFixture {
  DetectorFixture({required this.name, required this.audio, required this.targets, this.settings, this.toleranceMs});

  final String name;
  final String audio;
  final List<FixtureTarget> targets;
  final Map<String, dynamic>? settings;
  final double? toleranceMs;

  /// The plan's tolerance when the fixture does not say otherwise.
  static const defaultToleranceMs = 7.0;

  factory DetectorFixture.fromJson(Map<String, dynamic> j) => DetectorFixture(
        name: j['name'] as String,
        audio: j['audio'] as String,
        targets: [
          for (final t in j['targets'] as List)
            FixtureTarget(((t as Map)['firstMs'] as num).toDouble(), (t['secondMs'] as num?)?.toDouble()),
        ],
        settings: (j['settings'] as Map?)?.cast<String, dynamic>(),
        toleranceMs: (j['toleranceMs'] as num?)?.toDouble(),
      );

  static DetectorFixture load(String jsonPath) =>
      DetectorFixture.fromJson(jsonDecode(File(jsonPath).readAsStringSync()) as Map<String, dynamic>);

  /// The app's `TimerSettings` with the fixture's overrides applied; a gate value means a fixed gate.
  TimerSettings get timerSettings {
    final s = TimerSettings();
    final o = settings;
    if (o == null) return s;
    double? d(String k) => (o[k] as num?)?.toDouble();
    s.callDb = d('callDb') ?? s.callDb;
    s.shotDb = d('shotDb') ?? s.shotDb;
    final g = d('gateDb');
    if (g != null) {
      s.gateDb = g;
      s.gateMode = CallGateMode.fixed;
    }
    s.secondWinMs = d('secondWinMs') ?? s.secondWinMs;
    s.offset = d('offset') ?? s.offset;
    return s;
  }

  /// Compares the detector's result with the expected targets, in order. Wording as the Swift `Mismatch`.
  List<String> mismatches(List<TimedTarget> got) {
    final tol = toleranceMs ?? defaultToleranceMs;
    String ms(double? v) => v == null ? 'none' : '$v ms';
    final out = <String>[];
    final n = targets.length > got.length ? targets.length : got.length;
    for (var i = 0; i < n; i++) {
      if (i >= targets.length) {
        out.add('target ${i + 1}: detected but not expected');
        continue;
      }
      if (i >= got.length) {
        out.add('target ${i + 1}: expected but not detected');
        continue;
      }
      final e = targets[i], g = got[i];
      if ((e.firstMs - g.firstMs).abs() > tol) {
        out.add('target ${i + 1}: 1st shot expected ${ms(e.firstMs)}, got ${ms(g.firstMs)}');
      }
      final a = e.secondMs, b = g.secondMs;
      final ok = (a == null && b == null) || (a != null && b != null && (a - b).abs() <= tol);
      if (!ok) out.add('target ${i + 1}: 2nd shot expected ${ms(a)}, got ${ms(b)}');
    }
    return out;
  }
}
