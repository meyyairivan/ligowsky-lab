// Gate A4 row 11: detection never runs on the UI isolate, and a UI stall of 500 ms changes no time.
// The real `LiveDetector` and the real timing isolate, fed from memory instead of the C ring buffer.
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/src/capture/timing_isolate.dart';
import 'package:trap_audio/trap_audio.dart';

import 'support/fakes.dart';
import 'support/synth.dart';

/// Keeps this isolate busy, as a janking UI does: no event is handled while it runs.
void stallThisIsolate(Duration time) {
  final clock = Stopwatch()..start();
  var x = 0.0;
  while (clock.elapsed < time) {
    x += clock.elapsedMicroseconds % 7;
  }
  expect(x, greaterThan(0));
}

Future<List<TimedTarget>> timeLive(
  Float32List samples,
  int channels, {
  Duration? stall,
  LiveDetector? use,
  int count = 2,
}) async {
  final detector =
      use ?? LiveDetector(platform: FakePlatform(), source: (_) => MemorySpec(samples, 48000, channels, speed: 4));
  final got = <TimedTarget>[];
  final done = Completer<void>();
  detector.onTarget = (t1, t2, db) {
    got.add(TimedTarget(firstMs: t1, secondMs: t2, callDb: db));
    if (got.length == count && !done.isCompleted) done.complete();
  };
  await detector.start(preferredInput: '');
  detector.arm(beep: false, once: false);
  if (stall != null) {
    await Future<void>.delayed(const Duration(milliseconds: 350)); // inside the first target
    stallThisIsolate(stall);
  }
  await done.future.timeout(const Duration(seconds: 20));
  await detector.stop();
  return got;
}

void main() {
  final samples = synth([(0.600, 0.400), (0.750, null)]);
  final expected = FileAnalyzer.timeSamples(samples, 48000, 1).targets;

  test('the live path gives the times of the file path, measured in the timing isolate', () async {
    final detector = LiveDetector(platform: FakePlatform(), source: (_) => MemorySpec(samples, 48000, 1, speed: 4));
    final got = await timeLive(samples, 1, use: detector);
    expect(got, expected);
    expect(detector.lastDetectionIsolate, timingIsolateName);
    expect(detector.lastDetectionIsolate, isNot(Isolate.current.debugName));
    expect(detector.sr, 48000);
    expect(detector.inputChannels, 1);
  });

  test('a 500 ms stall of the UI isolate changes no time', () async {
    final got = await timeLive(samples, 1, stall: const Duration(milliseconds: 500));
    expect(got, expected, reason: 'the same doubles, not nearly the same');
  });

  test('settings applied before the start reach the detector in the isolate', () async {
    final detector = LiveDetector(platform: FakePlatform(), source: (_) => MemorySpec(samples, 48000, 1, speed: 4))
      ..setConfig((TimerSettings()..secondWinMs = 300).detectorConfig); // the 2nd shot at 400 ms falls outside
    final got = await timeLive(samples, 1, use: detector);
    expect(got.first.secondMs, isNull);
    expect(got.first.firstMs, expected.first.firstMs);
  });

  test('round audio is the channel the detector hears, sample for sample', () async {
    final stereo = synth([(0.600, 0.400), (0.750, null)], channels: 2, liveChannel: 1);
    final detector = LiveDetector(platform: FakePlatform(), source: (_) => MemorySpec(stereo, 48000, 2, speed: 4));
    final taped = <double>[];
    detector.debugOnTap = (handle, block) {
      expect(handle, 7);
      taped.addAll(block);
    };
    await detector.start(preferredInput: '');
    await detector.setTap(7);
    detector.arm(beep: false, once: false);
    final done = Completer<void>();
    detector.onTarget = (_, _, _) {
      if (!done.isCompleted) done.complete();
    };
    await done.future.timeout(const Duration(seconds: 20));
    expect(detector.activeChannel, 1, reason: 'the transmitter is on the second channel');
    await detector.setTap(null); // flushes what is left
    final count = taped.length;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(taped.length, count, reason: 'nothing arrives after the tap is removed');
    await detector.stop();

    // Find where the tape starts in the source, then compare every sample with the two channels there. The
    // detector starts on channel 0 and moves to channel 1 when that one is 10 dB stronger.
    final left = [for (var i = 0; i < stereo.length; i += 2) stereo[i]];
    final right = [for (var i = 1; i < stereo.length; i += 2) stereo[i]];
    bool startsAt(List<double> channel, int o) =>
        channel[o] == taped[0] && channel[o + 1] == taped[1] && channel[o + 2] == taped[2];
    var offset = -1;
    for (var o = 0; o < 96000 && offset < 0; o++) {
      if (startsAt(left, o) || startsAt(right, o)) offset = o;
    }
    expect(offset, greaterThanOrEqualTo(0), reason: 'the tape starts somewhere in the source');
    var fromRight = 0;
    for (var i = 0; i < taped.length && offset + i < left.length; i++) {
      final isLeft = taped[i] == left[offset + i], isRight = taped[i] == right[offset + i];
      expect(isLeft || isRight, isTrue, reason: 'sample $i is neither channel of the source');
      if (isRight && !isLeft) fromRight++;
    }
    expect(fromRight, greaterThan(24000), reason: 'the tape follows the live channel');
  });

  test('beep start: the beep is asked for 1.5 to 3.5 s after arming, from the timing isolate', () async {
    final detector = LiveDetector(platform: FakePlatform(), source: (_) => MemorySpec(Float32List(48000), 48000, 1));
    await detector.start(preferredInput: '');
    final clock = Stopwatch()..start();
    final beeped = Completer<Duration>();
    detector.debugOnBeep = () => beeped.complete(clock.elapsed);
    detector.arm(beep: true, once: false);
    final after = await beeped.future.timeout(const Duration(seconds: 5));
    expect(after.inMilliseconds, inInclusiveRange(1450, 3900));
    await detector.stop();
  });

  test('disarm cancels a beep that has not sounded', () async {
    final detector = LiveDetector(platform: FakePlatform(), source: (_) => MemorySpec(Float32List(48000), 48000, 1));
    await detector.start(preferredInput: '');
    var beeps = 0;
    detector.debugOnBeep = () => beeps++;
    detector
      ..arm(beep: true, once: false)
      ..disarm();
    await Future<void>.delayed(const Duration(milliseconds: 3700));
    expect(beeps, 0);
    await detector.stop();
  });

  test('a dead input stops the buffer count, which is what the watchdog reads', () async {
    final detector = LiveDetector(
      platform: FakePlatform(),
      source: (_) => MemorySpec(Float32List(48000), 48000, 1, speed: 1, stallAfterFrames: 9600),
    );
    await detector.start(preferredInput: '');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final n = detector.bufferCount();
    expect(n, greaterThan(0));
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(detector.bufferCount(), n, reason: 'no buffer after the input died at 0.2 s');
    await detector.rebuild(preferredInput: '');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(detector.bufferCount(), greaterThan(0), reason: 'a rebuilt capture counts again');
    await detector.stop();
    expect(detector.bufferCount(), greaterThan(0), reason: 'the count is kept after the stop');
  });

  test('a source that cannot start is a CaptureFailure', () async {
    final detector = LiveDetector(platform: FakePlatform(), source: (_) => const FailingSpec());
    await expectLater(
      detector.start(preferredInput: ''),
      throwsA(isA<CaptureFailure>().having((e) => e.message, 'message', 'No microphone input found.')),
    );
    await detector.stop();
  });
}
