// The Dart end of the Kotlin plugin (`TrapAudioPlugin.kt`). Its three jobs (fixed decision 2): AAC files, the beep
// on the built-in speaker, the device list with raw-input support. With them travel the things only Android can
// tell: the microphone permission, plug and unplug, audio-focus loss, and the app leaving the screen.
import 'dart:async';

import 'package:flutter/services.dart';

import '../engine_interfaces.dart';
import '../file_analyzer.dart';
import '../timer_types.dart';

/// Channel names and method names, shared with the timing isolate.
abstract final class AudioChannelNames {
  /// The method channel.
  static const methods = 'ligowsky/trap_audio';

  /// The event channel.
  static const events = 'ligowsky/trap_audio/events';
}

/// `AudioPlatform` over the method channel, plus the file jobs.
class AudioChannel implements AudioPlatform {
  /// Uses the plugin registered with the app.
  AudioChannel();

  static const _methods = MethodChannel(AudioChannelNames.methods);
  static const _events = EventChannel(AudioChannelNames.events);

  Stream<AudioPlatformEvent>? _stream;

  @override
  Future<bool> requestPermission() async => await _methods.invokeMethod<bool>('permission') ?? false;

  @override
  Future<AudioSystemInfo> system() async {
    final r = await _methods.invokeMapMethod<String, Object?>('devices') ?? const {};
    final inputs = <AudioInput>[];
    for (final raw in (r['inputs'] as List<Object?>?) ?? const <Object?>[]) {
      final d = (raw! as Map<Object?, Object?>).cast<String, Object?>();
      inputs.add(
        AudioInput(
          id: '${d['id']}',
          label: d['label'] as String? ?? '',
          isExternal: d['external'] as bool? ?? false,
          kind: d['kind'] as String? ?? '',
          maker: d['maker'] as String? ?? '',
        ),
      );
    }
    return AudioSystemInfo(
      inputs: inputs,
      model: r['model'] as String? ?? '',
      sdk: r['sdk'] as int? ?? 0,
      unprocessedSupported: r['unprocessedSupported'] as bool? ?? false,
    );
  }

  @override
  Stream<AudioPlatformEvent> get events => _stream ??= _events
      .receiveBroadcastStream()
      .map<AudioPlatformEvent?>(
        (e) => switch (e) {
          'devices' => AudioPlatformEvent.devicesChanged,
          'interrupted' => AudioPlatformEvent.interrupted,
          'background' => AudioPlatformEvent.background,
          _ => null,
        },
      )
      .where((e) => e != null)
      .cast<AudioPlatformEvent>();

  @override
  Future<void> beginSession() async {
    try {
      await _methods.invokeMethod<void>('beginSession');
    } on PlatformException catch (e) {
      // the audio focus was refused: a call is under way
      throw CaptureFailure(
        e.code == 'busy' ? 'a call or another app is using the audio' : 'the audio system refused it',
      );
    }
  }

  @override
  Future<void> endSession() => _methods.invokeMethod<void>('endSession');

  /// Plays the start beep on the built-in speaker now; returns the line the plugin logged (where it was routed).
  Future<String> beep() async => await _methods.invokeMethod<String>('beep') ?? '';

  /// The folder round audio is written to (the app's own files, `Recordings`).
  Future<String> recordingsFolder() async => await _methods.invokeMethod<String>('recordingsDir') ?? '';

  /// Opens an AAC encoder writing mono 128 kbit/s `.m4a` at [path]; returns its handle.
  Future<int> encoderBegin({required String path, required double sampleRate}) async {
    final id = await _methods.invokeMethod<int>('encoderBegin', {'path': path, 'sampleRate': sampleRate.round()});
    if (id == null) throw const CaptureFailure('the audio file could not be opened');
    return id;
  }

  /// Closes the file: frames written and its size in bytes.
  Future<({int frames, int bytes})> encoderFinish(int handle) async {
    final r = await _methods.invokeMapMethod<String, Object?>('encoderFinish', {'id': handle}) ?? const {};
    return (frames: (r['frames'] as num?)?.toInt() ?? 0, bytes: (r['bytes'] as num?)?.toInt() ?? 0);
  }

  /// Decodes a recording the system can read (`.m4a`, `.mp4`, `.aac`) into a 16-bit WAV file in the cache folder
  /// and returns its path: the `AudioDecoder` of `FileAnalyzer.time` on the phone.
  Future<String> decodeToWav(String path) async {
    try {
      final wav = await _methods.invokeMethod<String>('decodeToWav', {'path': path});
      if (wav == null) throw FileAnalyzerFailure(FileAnalyzerFailureKind.unreadable, path.split('/').last);
      return wav;
    } on PlatformException catch (e) {
      final kind = switch (e.code) {
        'empty' => FileAnalyzerFailureKind.empty,
        'readFailed' => FileAnalyzerFailureKind.readFailed,
        _ => FileAnalyzerFailureKind.unreadable,
      };
      throw FileAnalyzerFailure(
        kind,
        kind == FileAnalyzerFailureKind.readFailed ? '${path.split('/').last}: ${e.message}' : path.split('/').last,
      );
    }
  }
}
