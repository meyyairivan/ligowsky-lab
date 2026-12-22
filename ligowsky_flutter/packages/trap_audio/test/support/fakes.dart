// The fakes of ShotTimerTests.swift (`FakeDetector`, `FakeRecorder`), and one for Android.
import 'dart:async';

import 'dart:typed_data';

import 'package:trap_audio/src/audio_detector.dart';
import 'package:trap_audio/src/capture/sample_source.dart';
import 'package:trap_audio/src/capture/timing_isolate.dart';
import 'package:trap_audio/src/engine_interfaces.dart';
import 'package:trap_audio/src/timer_types.dart';

/// A detector that does nothing with audio; the test fires its callbacks.
class FakeDetector implements ShotDetecting {
  @override
  void Function(double ms)? onFirstShot;
  @override
  void Function(double shotDb)? onShotLevel;
  @override
  void Function(double t1, double? t2, double? callDb)? onTarget;
  @override
  void Function(Reject reason)? onReject;
  @override
  void Function(double voiceDb, double peakDb)? onLevel;

  @override
  double sr = 48000;
  @override
  int inputChannels = 1;
  @override
  int activeChannel = 0;
  @override
  String routeId = '';
  @override
  int grantedPreset = InputMode.unprocessed;
  @override
  int lostSamples = 0;
  @override
  double maxLagMs = 0;

  DetectorConfig config = DetectorConfig();
  int started = 0, stopped = 0, rebuilt = 0, buffers = 0;
  final List<(bool, bool)> armed = [];
  final List<String> preferred = [];
  final List<int?> taps = [];
  bool failStart = false, failRebuild = false;

  /// Which device a start or rebuild lands on: the preferred id, or this when the preferred is "".
  String defaultRoute = '';

  /// The rate the next rebuild comes up with.
  double? rateAfterRebuild;

  @override
  void setConfig(DetectorConfig c) => config = c;

  @override
  Future<void> start({required String preferredInput}) async {
    if (failStart) throw const CaptureFailure('No microphone input found.');
    preferred.add(preferredInput);
    routeId = preferredInput.isEmpty ? defaultRoute : preferredInput;
    started += 1;
  }

  @override
  Future<void> rebuild({required String preferredInput}) async {
    if (failRebuild) throw const CaptureFailure('audio system error -3');
    preferred.add(preferredInput);
    routeId = preferredInput.isEmpty ? defaultRoute : preferredInput;
    if (rateAfterRebuild != null) sr = rateAfterRebuild!;
    rebuilt += 1;
  }

  @override
  Future<void> stop() async => stopped += 1;

  @override
  void arm({required bool beep, required bool once}) => armed.add((beep, once));

  @override
  void disarm() {}

  @override
  int bufferCount() => buffers;

  @override
  Future<void> setTap(int? recorderHandle) async => taps.add(recorderHandle);
}

/// A recorder that writes nothing.
class FakeRecorder implements RoundRecording {
  @override
  bool isRecording = false;
  @override
  double sampleRate = 0;
  @override
  int? tapHandle;

  int begun = 0, finished = 0;
  bool failBegin = false;
  Map<String, Object?> meta = const {};

  /// What the detector's tap list looked like when `finish` was called.
  List<int?> tapsAtFinish = const [];
  FakeDetector? detector;

  @override
  Future<String> begin({required String name, required double sampleRate, required Map<String, Object?> meta}) async {
    if (failBegin) throw const CaptureFailure('the audio file could not be opened');
    isRecording = true;
    this.sampleRate = sampleRate;
    this.meta = meta;
    begun += 1;
    tapHandle = 40 + begun;
    return '/tmp/$name.m4a';
  }

  @override
  Future<({String? path, double seconds, double megabytes})> finish() async {
    isRecording = false;
    tapHandle = null;
    finished += 1;
    tapsAtFinish = List.of(detector?.taps ?? const []);
    return (path: '/tmp/round.m4a', seconds: 12.0, megabytes: 0.2);
  }
}

/// Android as the test sets it up.
class FakePlatform implements AudioPlatform {
  bool granted = true;
  List<AudioInput> inputs = [];
  String model = 'Test Phone';
  int began = 0, ended = 0, asked = 0;
  // ignore: close_sinks, lives as long as the test
  final StreamController<AudioPlatformEvent> controller = StreamController.broadcast(sync: true);

  @override
  Future<bool> requestPermission() async {
    asked += 1;
    return granted;
  }

  @override
  Future<AudioSystemInfo> system() async =>
      AudioSystemInfo(inputs: List.of(inputs), model: model, sdk: 36, unprocessedSupported: true);

  @override
  Stream<AudioPlatformEvent> get events => controller.stream;

  @override
  Future<void> beginSession() async => began += 1;

  @override
  Future<void> endSession() async => ended += 1;
}

const phone = AudioInput(id: '3', label: 'Phone microphone', isExternal: false, kind: 'built-in mic');
const lark = AudioInput(id: '21', label: 'LARK M2', isExternal: true, kind: 'USB device');
const extMic = AudioInput(id: '27', label: 'External microphone', isExternal: true, kind: 'USB device');

/// A source that cannot open, as a phone without a microphone input.
class FailingSpec extends SourceSpec {
  const FailingSpec();

  @override
  SampleSource open() => _FailingSource();
}

class _FailingSource implements SampleSource {
  @override
  String? start() => 'No microphone input found.';
  @override
  double get rate => 0;
  @override
  int get channels => 0;
  @override
  Float32List get scratch => Float32List(0);
  @override
  int available() => 0;
  @override
  int read() => 0;
  @override
  int stat(int which) => 0;
  @override
  void stop() {}
}
