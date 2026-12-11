// The timing isolate: reads the C ring buffer through dart:ffi and runs the Dart detector. Nothing here touches
// Flutter; the UI isolate only receives `Map` messages.
import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import '../detector/audio_detector.dart';
import '../detector/timer_types.dart';

typedef _StartC = Int32 Function(Int32, Int32);
typedef _StartD = int Function(int, int);
typedef _VoidC = Void Function();
typedef _VoidD = void Function();
typedef _IntC = Int32 Function();
typedef _IntD = int Function();
typedef _BufC = Pointer<Float> Function();
typedef _StatC = Int64 Function(Int32);
typedef _StatD = int Function(int);

/// Indexes of `cn_stat` (capture.c).
abstract final class Stat {
  static const lost = 0, frames = 1, callbacks = 2, rate = 3, channels = 4, internalRate = 5, internalChannels = 6;
  static const internalFormat = 7, grantedPreset = 8, streamDevice = 9, xruns = 10, burst = 11, maxBlock = 12;
  static const resampler = 13, requestedPreset = 14, running = 15;
}

class TimingArgs {
  const TimingArgs(this.port, this.deviceId, this.unprocessed);
  final SendPort port;
  final int deviceId;
  final bool unprocessed;
}

/// Isolate entry. Messages out: {type: started|error|stats|first|target|reject|log}. Message in: 'stop'.
void timingMain(TimingArgs args) {
  final out = args.port;
  final lib = DynamicLibrary.open('libcn_capture.so');
  final start = lib.lookupFunction<_StartC, _StartD>('cn_start');
  final stop = lib.lookupFunction<_VoidC, _VoidD>('cn_stop');
  final available = lib.lookupFunction<_IntC, _IntD>('cn_available');
  final read = lib.lookupFunction<_IntC, _IntD>('cn_read');
  final buffer = lib.lookupFunction<_BufC, _BufC>('cn_buffer');
  final stat = lib.lookupFunction<_StatC, _StatD>('cn_stat');

  final rc = start(args.deviceId, args.unprocessed ? 1 : 0);
  if (rc != 0) {
    out.send({'type': 'error', 'message': 'The microphone could not start (miniaudio error $rc).'});
    return;
  }
  final sr = stat(Stat.rate).toDouble();
  final ch = stat(Stat.channels);
  final scratch = buffer().asTypedList(4096 * ch);

  final detector = AudioDetector()
    ..setConfig(TimerSettings().detectorConfig)
    ..setup(sr);
  double? voiceDb, peakDb;
  detector.onFirstShot = (ms) => out.send({'type': 'first', 'ms': ms});
  detector.onTarget = (t1, t2, db) => out.send({'type': 'target', 'first': t1, 'second': t2, 'callDb': db});
  detector.onReject = (r) => out.send({'type': 'reject', 'reason': r.wire});
  detector.onLevel = (v, p) {
    voiceDb = v.isFinite ? v : null;
    peakDb = p.isFinite ? p : null;
  };
  detector.arm(beep: false, once: false); // the spike stays armed: every call and shots it hears is a target

  Map<String, Object?> info() => {
        'rate': stat(Stat.rate),
        'channels': ch,
        'internalRate': stat(Stat.internalRate),
        'internalChannels': stat(Stat.internalChannels),
        'internalFormat': stat(Stat.internalFormat),
        'grantedPreset': stat(Stat.grantedPreset),
        'requestedPreset': stat(Stat.requestedPreset),
        'streamDevice': stat(Stat.streamDevice),
        'burst': stat(Stat.burst),
        'resampler': stat(Stat.resampler),
      };
  out.send({'type': 'started', ...info()});

  final clock = Stopwatch()..start();
  var maxLagMs = 0.0; // most the isolate was ever behind: frames waiting in the ring when it came to read
  var windowLagMs = 0.0; // the same over the last log minute
  var maxGapMs = 0.0; // longest pause between two polls
  var lastPollUs = 0;
  var lastStatsMs = 0;
  var lastLogMin = 0;

  final control = ReceivePort();
  out.send({'type': 'control', 'port': control.sendPort});
  late final Timer timer;
  control.listen((m) {
    if (m == 'stop') {
      timer.cancel();
      stop();
      control.close();
      out.send({'type': 'stopped'});
    }
  });

  timer = Timer.periodic(const Duration(milliseconds: 4), (_) {
    final nowUs = clock.elapsedMicroseconds;
    if (lastPollUs != 0) {
      final gap = (nowUs - lastPollUs) / 1000;
      if (gap > maxGapMs) maxGapMs = gap;
    }
    lastPollUs = nowUs;
    final lag = available() / sr * 1000;
    if (lag > maxLagMs) maxLagMs = lag;
    if (lag > windowLagMs) windowLagMs = lag;
    for (;;) {
      final n = read();
      if (n == 0) break;
      detector.process(scratch, n, ch);
    }
    final ms = clock.elapsedMilliseconds;
    if (ms - lastStatsMs >= 200) {
      lastStatsMs = ms;
      out.send({
        'type': 'stats',
        'seconds': ms / 1000,
        'lost': stat(Stat.lost),
        'frames': stat(Stat.frames),
        'processed': detector.samplesSeen,
        'callbacks': stat(Stat.callbacks),
        'xruns': stat(Stat.xruns),
        'maxBlock': stat(Stat.maxBlock),
        'maxLagMs': maxLagMs,
        'maxGapMs': maxGapMs,
        'voiceDb': voiceDb,
        'peakDb': peakDb,
        'activeChannel': detector.activeChannel + 1,
        'running': stat(Stat.running),
        'streamDevice': stat(Stat.streamDevice),
      });
    }
    final minute = ms ~/ 60000;
    if (minute != lastLogMin) {
      lastLogMin = minute;
      out.send({
        'type': 'log',
        'line': 'minute $minute: frames ${stat(Stat.frames)} processed ${detector.samplesSeen} lost ${stat(Stat.lost)} '
            'xruns ${stat(Stat.xruns)} lag max ${maxLagMs.toStringAsFixed(1)} ms (this minute ${windowLagMs.toStringAsFixed(1)} ms) '
            'poll gap max ${maxGapMs.toStringAsFixed(1)} ms rate ${stat(Stat.rate)} channel ${detector.activeChannel + 1}/$ch',
      });
      windowLagMs = 0;
    }
  });
}
