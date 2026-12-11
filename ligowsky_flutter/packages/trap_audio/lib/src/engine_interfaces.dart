// The seams of `TimerSession`: the detector, the recorder and Android. The Swift protocols `ShotDetecting` and
// `RoundRecording` (TimerTypes.swift), plus `AudioPlatform` for what `AVAudioSession` and `NotificationCenter` do
// on iOS. Tests inject fakes. Pure Dart.
import 'audio_detector.dart';
import 'timer_types.dart';

/// The parts of the live detector the session uses. On Android the detector runs in the timing isolate, so the
/// calls that open or close the capture are futures; Swift's are plain throwing calls.
abstract interface class ShotDetecting {
  /// Call to 1st shot, ms.
  void Function(double ms)? onFirstShot;

  /// Level of that 1st shot, dB, just before [onFirstShot].
  void Function(double shotDb)? onShotLevel;

  /// One timed target.
  void Function(double t1, double? t2, double? callDb)? onTarget;

  /// A sound that was not counted.
  void Function(Reject reason)? onReject;

  /// Level meter.
  void Function(double voiceDb, double peakDb)? onLevel;

  /// Sample rate of the stream, Hz.
  double get sr;

  /// Channels the input delivers.
  int get inputChannels;

  /// The channel being timed, from 0.
  int get activeChannel;

  /// Android: id of the device the stream is on, as text; "" when unknown.
  String get routeId;

  /// Android: the AAudio input preset the stream was granted (`InputMode`), -1 when unknown.
  int get grantedPreset;

  /// Android: frames the capture ring dropped. Must stay 0.
  int get lostSamples;

  /// Android: the most the timing isolate was ever behind the microphone, ms.
  double get maxLagMs;

  /// New thresholds.
  void setConfig(DetectorConfig c);

  /// Opens the capture and starts detecting. [preferredInput] is a device id, or "" for the detector's own rule:
  /// the first external input, else the phone microphone. Throws [CaptureFailure].
  Future<void> start({required String preferredInput});

  /// Throws away the capture and builds a new one (hardware change, or no audio). The audio configuration is the
  /// one `start` set. Throws [CaptureFailure].
  Future<void> rebuild({required String preferredInput});

  /// Closes the capture.
  Future<void> stop();

  /// Arms the next target.
  void arm({required bool beep, required bool once});

  /// Stops timing targets.
  void disarm();

  /// Number of input buffers received so far (the watchdog checks that it keeps rising).
  int bufferCount();

  /// Sends the channel in use to the recorder with this handle, or stops sending with null. Completes when the
  /// timing isolate has switched, so nothing is written after a `null` completes. The Swift `tap`.
  Future<void> setTap(int? recorderHandle);
}

/// The capture could not start or stopped. The message is for the shooter, inside "The microphone could not start
/// (…)." as Swift puts `localizedDescription` there.
class CaptureFailure implements Exception {
  /// Creates the failure.
  const CaptureFailure(this.message);

  /// In plain words.
  final String message;

  @override
  String toString() => message;
}

/// The parts of `RoundRecorder` the session uses.
abstract interface class RoundRecording {
  /// A file is open.
  bool get isRecording;

  /// Rate of the open file, Hz.
  double get sampleRate;

  /// The handle the detector's tap writes to, while a file is open.
  int? get tapHandle;

  /// Opens a new `.m4a` and writes its `.json` beside it. Returns the path.
  Future<String> begin({required String name, required double sampleRate, required Map<String, Object?> meta});

  /// Closes the file: path (null when none was open), seconds, megabytes.
  Future<({String? path, double seconds, double megabytes})> finish();
}

/// What Android says about its inputs.
class AudioSystemInfo {
  /// Creates the value.
  const AudioSystemInfo({
    required this.inputs,
    this.model = '',
    this.sdk = 0,
    this.unprocessedSupported = false,
    this.deviceNoun = 'phone',
  });

  /// Microphones and receivers, in the system's order.
  final List<AudioInput> inputs;

  /// `Build.MANUFACTURER MODEL`.
  final String model;

  /// `Build.VERSION.SDK_INT`.
  final int sdk;

  /// The phone says it has a raw (unprocessed) input path.
  final bool unprocessedSupported;

  /// What the audio check line calls this device.
  final String deviceNoun;
}

/// What happened outside the app while timing.
enum AudioPlatformEvent {
  /// An input was plugged in or pulled out.
  devicesChanged,

  /// A phone call or an alarm took the audio focus.
  interrupted,

  /// The app is no longer visible (ADR-010: no microphone in the background).
  background,
}

/// The Android side of the session: permission, the device list, and the three notifications.
abstract interface class AudioPlatform {
  /// Asks for the microphone; true when granted.
  Future<bool> requestPermission();

  /// Inputs and the phone's name.
  Future<AudioSystemInfo> system();

  /// Plug and unplug, audio-focus loss, background.
  Stream<AudioPlatformEvent> get events;

  /// Takes the audio focus and starts the notifications. Called once in `start`; nothing is re-applied while
  /// timing runs.
  Future<void> beginSession();

  /// Gives the focus back.
  Future<void> endSession();
}
