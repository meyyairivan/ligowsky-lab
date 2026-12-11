/// Timer engine: Dart detector, C capture, Kotlin plugin, recorder, file analyser, TimerSession.
///
/// Mirrors the Swift package `ShotTimer` (phase A4 of `docs/android/phases.md`). The detector, the call gate, the
/// fixtures and the file analyser are pure Dart (`lib/src/*.dart` without a Flutter import), so
/// `dart run tool/regress.dart` runs them on any machine.
library;

export 'src/audio_detector.dart' show DetectorConfig, Reject;
export 'src/call_gate.dart';
export 'src/detector_fixture.dart';
export 'src/engine_interfaces.dart' show AudioPlatform, AudioPlatformEvent, AudioSystemInfo, CaptureFailure;
export 'src/file_analyzer.dart';
export 'src/native_audio.dart' if (dart.library.js_interop) 'src/web_unavailable.dart';
export 'src/performance_marks.dart';
export 'src/platform/audio_channel.dart' show AudioChannel;
export 'src/round_recorder.dart';
export 'src/tested_phones.dart';
export 'src/timer_session.dart';
export 'src/timer_types.dart';
