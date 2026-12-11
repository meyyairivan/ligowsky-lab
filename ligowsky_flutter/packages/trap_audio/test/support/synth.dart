// Synthetic recording for the tests and for trying the runner without a range recording (the Swift tests' `Synth`).
import 'dart:math' as math;
import 'dart:typed_data';

/// A 48 kHz signal with a voice-band call and broadband shots at the given offsets (seconds from the call onset
/// to the 1st shot, and from the 1st shot to the 2nd). Levels against the default thresholds (call 85 dB, shot
/// 112 dB, offset 120 dB at full scale): call about 0.06 full scale, shot about 0.9, background noise about 0.0005.
/// Seeded, so a failure repeats. With more than one channel, only `liveChannel` carries the sound.
Float32List synth(List<(double first, double? second)> targets, {int seed = 7, int channels = 1, int liveChannel = 0}) {
  const sr = 48000.0;
  final rng = math.Random(seed);
  final out = <double>[];
  double r(double a) => (rng.nextDouble() * 2 - 1) * a;
  void noise(double seconds) {
    for (var i = 0; i < (seconds * sr).toInt(); i++) {
      out.add(r(0.0005));
    }
  }

  void call(double seconds) {
    final n = (seconds * sr).toInt();
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      final env = math.min(1.0, i / (0.01 * sr)) * math.min(1.0, (n - i) / (0.01 * sr));
      final v =
          0.06 *
          env *
          (math.sin(2 * math.pi * 220 * t) +
              0.6 * math.sin(2 * math.pi * 440 * t) +
              0.4 * math.sin(2 * math.pi * 660 * t)) /
          2;
      out.add(v + r(0.0005));
    }
  }

  void shot() {
    final n = (0.030 * sr).toInt();
    final full = (0.010 * sr).toInt();
    for (var i = 0; i < n; i++) {
      final env = i < full ? 1.0 : math.exp(-(i - full) / (0.006 * sr));
      out.add(0.9 * env * r(1));
    }
  }

  noise(1.0); // let the background floor settle
  for (final t in targets) {
    const callLen = 0.200;
    call(callLen);
    noise(t.$1 - callLen); // first is measured from the call onset
    shot();
    if (t.$2 != null) {
      noise(t.$2! - 0.030);
      shot();
    }
    noise(2.5); // longer than the 2nd shot window; next target
  }
  if (channels == 1) return Float32List.fromList(out);
  final inter = Float32List(out.length * channels);
  for (var i = 0; i < out.length; i++) {
    for (var c = 0; c < channels; c++) {
      inter[i * channels + c] = c == liveChannel ? out[i] : r(0.00001);
    }
  }
  return inter;
}
