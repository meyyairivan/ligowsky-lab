// The Swift `ScriptedTimer` of RecordFlowTests.swift: a timer driven by the test. It records what the model asked
// of it and lets the test send events.

import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/record_model.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_data/trap_data.dart';

/// A timer driven by the test.
final class ScriptedTimer implements ShotTimerControlling {
  @override
  bool isRunning = false;

  @override
  bool isRecording = false;

  @override
  List<AudioInput> inputs = [];

  @override
  AudioRoute route = const AudioRoute(id: 'ext-mic', label: 'External microphone', isExternal: true);

  @override
  double sampleRate = 48000;

  @override
  AudioDiagnostics diagnostics = AudioDiagnostics();

  @override
  double? voiceDb;

  @override
  double? peakDb;

  @override
  String? lastError;

  @override
  String? lastNote;

  @override
  String? lastRecordingPath;

  @override
  TimerSettings settings = TimerSettings();

  @override
  void Function(TimerEvent event)? onEvent;

  /// What the model asked for, in order: "arm", "arm-once", "beep", "disarm", "stop".
  final List<String> commands = [];

  /// The name the last start was given.
  String? sessionName;

  /// Whether the last start asked for the audio to be saved.
  bool? startedWithRecord;

  @override
  Future<void> start({
    AudioInput input = AudioInput.systemDefault,
    bool record = false,
    String sessionName = '',
  }) async {
    isRunning = true;
    startedWithRecord = record;
    this.sessionName = sessionName;
    onEvent?.call(TimerStarted(route: route, sampleRate: sampleRate));
  }

  @override
  Future<void> stop() async {
    isRunning = false;
    commands.add('stop');
  }

  @override
  void apply(TimerSettings settings) => this.settings = settings;

  @override
  void arm({required bool beep, required bool once}) => commands.add(
    beep
        ? 'beep'
        : once
        ? 'arm-once'
        : 'arm',
  );

  @override
  void disarm() => commands.add('disarm');

  @override
  Future<void> refreshInputs() async {}

  @override
  String? recordingToShare() => null;

  /// An event from the detector.
  void send(TimerEvent e) => onEvent?.call(e);

  /// One timed target.
  void target(double firstMs, {double? secondMs, double? callDb}) =>
      send(TimerTargetTimed(TimedTarget(firstMs: firstMs, secondMs: secondMs, callDb: callDb)));
}

/// The Swift `makeModel`: a Record model on an in-memory store with the shooter "Mohammad Tajudeen".
Future<(RecordModel, ScriptedTimer, MemoryKeyValueStore)> makeModel({
  InMemoryRoundRepository? repo,
  MemoryKeyValueStore? defaults,
  void Function(AppSettings settings)? change,
}) async {
  final timer = ScriptedTimer();
  final d = defaults ?? MemoryKeyValueStore();
  // Automatic arming unless a test asks otherwise: the 7.0.7 range flow these tests follow arms by itself. The
  // default, "12 Seconds" on Record (ADR-030), has its own tests in record_flow_test.dart.
  final s = AppSettings()
    ..profile.name = 'Mohammad Tajudeen'
    ..timing.arming = Arming.auto;
  change?.call(s);
  final m = await RecordModel.open(
    repository: repo ?? InMemoryRoundRepository(),
    timer: timer,
    settings: s,
    defaults: d,
  );
  return (m, timer, d);
}

/// The Swift `fillSetup`.
Future<void> fillSetup(RecordModel m, {int startStation = 1}) => m.updateSetup(
  (r) => r
    ..place = 'Al Ain'
    ..field = 2
    ..sky = 'sun'
    ..temperature = 31
    ..humidity = 40
    ..startStation = startStation,
);

/// Setup filled, round started, timer started.
Future<(RecordModel, ScriptedTimer)> recording({
  int startStation = 1,
  void Function(AppSettings settings)? change,
}) async {
  final (m, timer, _) = await makeModel(change: change);
  await fillSetup(m, startStation: startStation);
  await m.start();
  await m.startTimer(input: AudioInput.systemDefault);
  return (m, timer);
}
