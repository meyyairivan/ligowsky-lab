// The timing isolate: polls the sample source and runs the Dart detector. Detection never runs on the UI isolate
// (gate A4 row 11); the UI isolate only receives results. The beep and the round audio leave from here too, over
// the plugin's channel, so a busy UI isolate delays neither.
import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../audio_detector.dart';
import '../platform/audio_channel.dart';
import 'sample_source.dart';

/// Which source the isolate opens. It is sent to the isolate, so it holds plain values only.
abstract class SourceSpec {
  /// For subclasses.
  const SourceSpec();

  /// Builds the source inside the timing isolate.
  SampleSource open();
}

/// The microphone, by Android device id (0 = system default).
final class RingSpec extends SourceSpec {
  /// Creates the spec.
  const RingSpec(this.deviceId);

  /// `AudioDeviceInfo.getId()`.
  final int deviceId;

  @override
  SampleSource open() => RingSource(deviceId);
}

/// Samples from memory, for tests.
final class MemorySpec extends SourceSpec {
  /// Creates the spec; see `MemorySource`.
  const MemorySpec(this.samples, this.rate, this.channels, {this.speed = 10, this.stallAfterFrames});

  /// Interleaved samples.
  final Float32List samples;

  /// Hz.
  final double rate;

  /// Channel count.
  final int channels;

  /// Times real time.
  final double speed;

  /// Deliver nothing after this many frames.
  final int? stallAfterFrames;

  @override
  SampleSource open() => MemorySource(samples, rate, channels, speed: speed, stallAfterFrames: stallAfterFrames);
}

/// What the timing isolate is started with.
class TimingArgs {
  /// Creates the arguments.
  const TimingArgs({required this.port, required this.spec, required this.config, this.token});

  /// Where results go.
  final SendPort port;

  /// The sample source.
  final SourceSpec spec;

  /// The thresholds in force at the start.
  final DetectorConfig config;

  /// Lets this isolate use the plugin's channel; null in tests, where the beep and the tap go to [port] instead.
  final RootIsolateToken? token;
}

/// Name of the timing isolate, reported with every result.
const timingIsolateName = 'trap_audio timing';

/// Isolate entry. Messages out are maps with a `type`: started, error, first, target, reject, level, stats, ack,
/// beep, tap, stopped. Messages in are lists: [config, DetectorConfig], [arm, beep, once], [disarm],
/// [tap, handle or null, ack id], [stop].
void timingMain(TimingArgs args) {
  final out = args.port;
  final source = args.spec.open();
  final failure = source.start();
  if (failure != null) {
    out.send({'type': 'error', 'message': failure});
    return;
  }
  MethodChannel? channel;
  final token = args.token;
  if (token != null) {
    BackgroundIsolateBinaryMessenger.ensureInitialized(token);
    channel = const MethodChannel(AudioChannelNames.methods);
  }
  final sr = source.rate;
  final ch = source.channels;
  final name = Isolate.current.debugName;

  final detector = AudioDetector()
    ..setConfig(args.config)
    ..setup(sr);
  double? shotDb; // the level of the shot `first` is about; the detector reports it just before
  detector.onShotLevel = (db) => shotDb = db;
  detector.onFirstShot = (ms) {
    out.send({'type': 'first', 'ms': ms, 'shotDb': shotDb});
    shotDb = null;
  };
  detector.onTarget = (t1, t2, db) =>
      out.send({'type': 'target', 'first': t1, 'second': t2, 'callDb': db, 'isolate': name});
  detector.onReject = (r) => out.send({'type': 'reject', 'reason': r});
  detector.onLevel = (v, p) => out.send({'type': 'level', 'voice': v, 'peak': p});

  // Round audio: the channel the detector hears, in blocks of 4096 frames, to the Kotlin encoder.
  int? tapHandle;
  final block = Float32List(4096);
  var fill = 0;
  void flushTap() {
    final handle = tapHandle;
    if (handle != null && fill > 0) {
      final samples = Float32List.fromList(Float32List.sublistView(block, 0, fill));
      if (channel != null) {
        // keep timing even if the disk is full
        unawaited(
          channel.invokeMethod<void>('encoderWrite', {'id': handle, 'samples': samples}).catchError((Object _) {}),
        );
      } else {
        out.send({'type': 'tap', 'handle': handle, 'samples': samples});
      }
    }
    fill = 0;
  }

  detector.tap = (data, frames, channels, useCh) {
    if (tapHandle == null) return;
    for (var i = 0; i < frames; i++) {
      block[fill++] = data[i * channels + useCh];
      if (fill == block.length) flushTap();
    }
  };

  // The control port goes first, so an `arm` sent the moment `start` returns is not lost.
  final control = ReceivePort();
  out.send({'type': 'control', 'port': control.sendPort});
  out.send({
    'type': 'started',
    'rate': sr,
    'channels': ch,
    'streamDevice': source.stat(CaptureStat.streamDevice),
    'grantedPreset': source.stat(CaptureStat.grantedPreset),
    'internalRate': source.stat(CaptureStat.internalRate),
    'resampler': source.stat(CaptureStat.resampler),
    'burst': source.stat(CaptureStat.burst),
    'isolate': name,
    'line': source is RingSource ? CaptureLibrary.open().lastLine() : '',
  });

  final clock = Stopwatch()..start();
  final random = math.Random();
  Timer? beepTimer;
  var maxLagMs = 0.0; // the most the isolate was ever behind: frames waiting in the ring when it came to read
  var lastStatsMs = -1000;

  late final Timer poll;
  control.listen((message) {
    final m = message as List<Object?>;
    switch (m[0]) {
      case 'config':
        detector.setConfig(m[1]! as DetectorConfig);
      case 'arm':
        final beep = m[1]! as bool;
        final token = detector.arm(beep: beep, once: m[2]! as bool);
        beepTimer?.cancel();
        if (beep) {
          // Swift: a beep after 1.5 to 3.5 s; timing starts from it.
          final delay = 1.5 + random.nextDouble() * 2.0;
          beepTimer = Timer(Duration(microseconds: (delay * 1e6).round()), () {
            if (!detector.beepFired(token)) return;
            if (channel != null) {
              unawaited(channel.invokeMethod<void>('beep').catchError((Object _) {}));
            } else {
              out.send({'type': 'beep'});
            }
          });
        }
      case 'disarm':
        beepTimer?.cancel();
        detector.disarm();
      case 'tap':
        flushTap();
        tapHandle = m[1] as int?;
        out.send({'type': 'ack', 'id': m[2]});
      case 'stop':
        poll.cancel();
        beepTimer?.cancel();
        flushTap();
        source.stop();
        control.close();
        out.send({'type': 'stopped'});
    }
  });

  poll = Timer.periodic(const Duration(milliseconds: 4), (_) {
    final lag = source.available() / sr * 1000;
    if (lag > maxLagMs) maxLagMs = lag;
    for (;;) {
      final n = source.read();
      if (n == 0) break;
      detector.process(source.scratch, n, ch);
    }
    final ms = clock.elapsedMilliseconds;
    if (ms - lastStatsMs >= 100) {
      lastStatsMs = ms;
      out.send({
        'type': 'stats',
        'buffers': detector.bufferCount,
        'callbacks': source.stat(CaptureStat.callbacks),
        'frames': source.stat(CaptureStat.frames),
        'processed': detector.samplesSeen,
        'lost': source.stat(CaptureStat.lost),
        'xruns': source.stat(CaptureStat.xruns),
        'disconnects': source.stat(CaptureStat.disconnects),
        'streamDevice': source.stat(CaptureStat.streamDevice),
        'maxLagMs': maxLagMs,
        'inputChannels': ch,
        'activeChannel': detector.activeChannel,
      });
    }
  });
}
