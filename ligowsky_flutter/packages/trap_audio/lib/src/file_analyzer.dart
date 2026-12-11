// Port of Packages/ShotTimer/Sources/ShotTimer/FileAnalyzer.swift. Pure Dart.
import 'dart:typed_data';

import 'package:trap_io/trap_io.dart';

import 'audio_detector.dart';
import 'timer_types.dart';
import 'wav.dart';

/// Everything the detector reported for one file, in order (`FileAnalyzer.Result`).
class AnalysisResult {
  /// An empty result.
  AnalysisResult();

  /// Each timed target: call to 1st shot, optional 2nd shot, call level.
  List<TimedTarget> targets = [];

  /// Sounds the detector rejected (clicks, calls without shots, quiet calls, loud voices).
  List<RejectReason> rejects = [];

  /// Length of the recording, seconds.
  double seconds = 0;

  /// Sample rate the file was decoded at.
  double sampleRate = 0;

  /// Channels in the file.
  int channels = 0;

  /// Call to 1st shot of every target, ms. Convenience for comparisons.
  List<double> get firstMs => [for (final t in targets) t.firstMs];
}

/// Why a file could not be timed (`FileAnalyzer.Failure`).
enum FileAnalyzerFailureKind {
  /// The file could not be opened as audio.
  unreadable,

  /// The file has no frames.
  empty,

  /// Decoding stopped part way.
  readFailed,
}

/// `FileAnalyzer.Failure`.
class FileAnalyzerFailure implements Exception {
  /// Creates the failure; [detail] is the file name, or for `readFailed` the file, the place and the cause.
  const FileAnalyzerFailure(this.kind, [this.detail = '']);

  /// Which of the three.
  final FileAnalyzerFailureKind kind;

  /// The file name, and for `readFailed` where it stopped.
  final String detail;

  @override
  bool operator ==(Object other) => other is FileAnalyzerFailure && other.kind == kind && other.detail == detail;

  @override
  int get hashCode => Object.hash(kind, detail);

  @override
  String toString() => '${kind.name}($detail)';
}

/// Turns a compressed recording (`.m4a`) into a WAV file both detectors can read. On the phone the Kotlin plugin
/// does it (`MediaCodec`); on a PC the regression runner uses ffmpeg. Returns the path of the WAV file.
typedef AudioDecoder = Future<String> Function(String path);

/// "Time a recording": feeds an audio file through the same `AudioDetector` the live timer uses, with the same
/// settings, armed for every target the way the range flow arms after each result. Nothing about detection is
/// different from the microphone path except where the samples come from, so a recording with known call and
/// shot times is a regression test of the detector (`DetectorFixture`).
abstract final class FileAnalyzer {
  static String _name(String path) => path.split(RegExp(r'[\\/]')).last;

  /// Times the file at [path] on a background isolate, never on the caller's (gate A4 row 11).
  ///
  /// A `.wav` is read directly; anything else goes through [decoder] first. Throws [FileAnalyzerFailure].
  static Future<AnalysisResult> time(String path, {TimerSettings? settings, AudioDecoder? decoder}) async {
    var wavPath = path;
    if (!path.toLowerCase().endsWith('.wav')) {
      if (decoder == null || !File(path).existsSync()) {
        throw FileAnalyzerFailure(FileAnalyzerFailureKind.unreadable, _name(path));
      }
      try {
        wavPath = await decoder(path);
      } on FileAnalyzerFailure {
        rethrow;
      } on Object {
        throw FileAnalyzerFailure(FileAnalyzerFailureKind.unreadable, _name(path));
      }
    }
    final json = (settings ?? TimerSettings()).toJson();
    final name = _name(path);
    final r = await Isolate.run(() => _timeFile(wavPath, name, json));
    final error = r.$2;
    if (error != null) throw error;
    return r.$1!;
  }

  /// Runs on the background isolate. Errors come back as values: an exception type of this package crosses the
  /// isolate border as itself.
  static (AnalysisResult?, FileAnalyzerFailure?) _timeFile(String wavPath, String name, Map<String, Object?> json) {
    final WavAudio wav;
    try {
      wav = readWav(wavPath);
    } on WavFormatException catch (e) {
      final kind = e.message.startsWith('empty') ? FileAnalyzerFailureKind.empty : FileAnalyzerFailureKind.unreadable;
      return (null, FileAnalyzerFailure(kind, kind == FileAnalyzerFailureKind.empty ? '' : name));
    } on Object catch (e) {
      return (null, FileAnalyzerFailure(FileAnalyzerFailureKind.readFailed, '$name: $e'));
    }
    return (
      timeSamples(wav.samples, wav.sampleRate.toDouble(), wav.channels, settings: TimerSettings.fromJson(json)),
      null,
    );
  }

  /// Times the WAV file at [path] on the calling isolate. For command-line tools; throws [WavFormatException].
  static AnalysisResult timeWavSync(String path, {TimerSettings? settings}) {
    final wav = readWav(path);
    return timeSamples(wav.samples, wav.sampleRate.toDouble(), wav.channels, settings: settings);
  }

  /// Times interleaved samples: 1024-frame buffers (the engine's tap size), armed for every target.
  static AnalysisResult timeSamples(Float32List samples, double sampleRate, int channels, {TimerSettings? settings}) {
    final s = settings ?? TimerSettings();
    final result = AnalysisResult();
    final detector = AudioDetector()..setConfig(s.detectorConfig);
    detector.onTarget = (t1, t2, db) => result.targets.add(TimedTarget(firstMs: t1, secondMs: t2, callDb: db));
    detector.onReject = (r) {
      final reason = RejectReason.fromWire(r.wire);
      if (reason != null) result.rejects.add(reason);
    };
    detector.setup(sampleRate);
    detector.arm(beep: false, once: false); // stay armed: every target in the file counts

    const frames = 1024; // the engine's tap size
    final total = samples.length ~/ channels;
    var position = 0;
    while (position < total) {
      final want = (total - position) < frames ? total - position : frames;
      detector.process(
        Float32List.sublistView(samples, position * channels, (position + want) * channels),
        want,
        channels,
      );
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
