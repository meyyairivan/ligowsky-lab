// The real timer, put together: the Swift `TimerSession.init()`.
import 'dart:ui' show RootIsolateToken;

import 'capture/live_detector.dart';
import 'file_analyzer.dart';
import 'platform/audio_channel.dart';
import 'round_recorder.dart';
import 'timer_session.dart';
import 'timer_types.dart';

/// The timer on a phone: microphone through the C capture, detector in the timing isolate, round audio and the
/// beep through the Kotlin plugin.
class LiveTimer {
  LiveTimer._(this.channel, this.detector, this.session);

  /// Creates the session. Call from the UI isolate, after `WidgetsFlutterBinding.ensureInitialized()`.
  factory LiveTimer() {
    final channel = AudioChannel();
    final detector = LiveDetector(platform: channel, token: RootIsolateToken.instance);
    return LiveTimer._(
      channel,
      detector,
      TimerSession(detector: detector, recorder: RoundRecorder(channel), platform: channel),
    );
  }

  /// The plugin (Android).
  final AudioChannel channel;

  /// The capture and its counters.
  final LiveDetector detector;

  /// What screens use.
  final TimerSession session;

  /// Plays the start beep now; returns the line saying where it went.
  Future<String> beep() => channel.beep();

  /// "Time a recording": `.m4a` through Android's decoder, then the same detector, on a background isolate.
  Future<AnalysisResult> timeRecording(String path, {TimerSettings? settings}) =>
      FileAnalyzer.time(path, settings: settings, decoder: channel.decodeToWav);
}
