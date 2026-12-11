// Port of Packages/ShotTimer/Sources/ShotTimer/RoundRecorder.swift.
import 'dart:convert';

import 'package:trap_io/trap_io.dart';

import 'engine_interfaces.dart';
import 'platform/audio_channel.dart';

/// Names and the settings file of a round recording. Pure, so they are tested without a phone.
abstract final class RecordingFiles {
  /// The Swift file name: `LIGOWSKY-LAB-<name>-<HHmmss>.m4a`, anything but letters, digits, `_` and `-` replaced.
  /// [exists] says whether a path is taken; a taken name gets `-2`, `-3` …
  static String path({
    required String folder,
    required String name,
    required DateTime now,
    required bool Function(String path) exists,
  }) {
    var safe = name.replaceAll(RegExp('[^A-Za-z0-9_-]+'), '-');
    if (safe.isEmpty) safe = 'round';
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    final base = '$folder/LIGOWSKY-LAB-$safe-$stamp';
    var target = '$base.m4a';
    var n = 2;
    while (exists(target)) {
      target = '$base-$n.m4a';
      n += 1;
    }
    return target;
  }

  /// The `.json` beside the audio: the caller's [meta] plus `sampleRate` and `started` (UTC, to the second, as
  /// Swift's `ISO8601DateFormatter` writes it).
  static String metaJson(Map<String, Object?> meta, {required double sampleRate, required DateTime now}) {
    final started = '${now.toUtc().toIso8601String().split('.').first}Z';
    return const JsonEncoder.withIndent('  ').convert({...meta, 'sampleRate': sampleRate, 'started': started});
  }

  /// `round.m4a` → `round.json`.
  static String jsonPath(String audioPath) => '${audioPath.substring(0, audioPath.lastIndexOf('.'))}.json';
}

/// Saves the microphone audio of a timing session as a compressed .m4a file (mono, 128 kbit/s, about 1 MB per
/// minute), with a small .json file holding the timer settings. The samples are the channel the detector hears,
/// sent from the timing isolate to the Kotlin encoder; this class opens and closes the file.
class RoundRecorder implements RoundRecording {
  /// Uses the plugin's AAC encoder.
  RoundRecorder(this._channel);

  final AudioChannel _channel;
  String? _path;
  int? _handle;
  double _sampleRate = 0;

  @override
  bool get isRecording => _path != null;

  @override
  double get sampleRate => _sampleRate;

  @override
  int? get tapHandle => _handle;

  @override
  Future<String> begin({required String name, required double sampleRate, required Map<String, Object?> meta}) async {
    final folder = await _channel.recordingsFolder();
    await Directory(folder).create(recursive: true);
    final now = DateTime.now();
    final target = RecordingFiles.path(folder: folder, name: name, now: now, exists: (p) => File(p).existsSync());
    final handle = await _channel.encoderBegin(path: target, sampleRate: sampleRate);
    try {
      await File(RecordingFiles.jsonPath(target))
          .writeAsString(RecordingFiles.metaJson(meta, sampleRate: sampleRate, now: now));
    } on FileSystemException {
      // the audio matters more than its settings file
    }
    _handle = handle;
    _path = target;
    _sampleRate = sampleRate;
    return target;
  }

  @override
  Future<({String? path, double seconds, double megabytes})> finish() async {
    final path = _path;
    final handle = _handle;
    final sr = _sampleRate;
    _path = null;
    _handle = null;
    if (path == null || handle == null) return (path: null, seconds: 0.0, megabytes: 0.0);
    final r = await _channel.encoderFinish(handle);
    return (path: path, seconds: sr > 0 ? r.frames / sr : 0.0, megabytes: r.bytes / 1048576);
  }
}
