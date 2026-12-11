// Port of Packages/ShotTimer/Sources/ShotTimer/TimerTypes.swift. Pure Dart: no Flutter import, so the regression
// runner (`dart run tool/regress.dart`) can use it.
import 'audio_detector.dart';
import 'tested_phones.dart';

/// Call gate setting.
enum CallGateMode {
  /// Learns the athlete's call from the round (`CallGate`).
  auto,

  /// The shooter's own value in `gateDb`.
  fixed,

  /// No gate.
  off,
}

/// Timer settings as the shooter sets them (Timer tab > Timer settings). Same keys as the 7.x page config.
class TimerSettings {
  /// The app's defaults.
  TimerSettings();

  /// Tolerant: settings saved before the auto gate load with it on, or as fixed when they held a gate value.
  factory TimerSettings.fromJson(Map<String, Object?> j) {
    final s = TimerSettings();
    double? d(String k) => (j[k] as num?)?.toDouble();
    s.callDb = d('callDb') ?? s.callDb;
    s.shotDb = d('shotDb') ?? s.shotDb;
    s.echoMs = d('echoMs') ?? s.echoMs;
    s.offset = d('offset') ?? s.offset;
    s.minCallMs = d('minCallMs') ?? s.minCallMs;
    s.secondWinMs = d('secondWinMs') ?? s.secondWinMs;
    s.gateDb = d('gateDb');
    final m = j['gateMode'] as String?;
    s.gateMode = m == null
        ? (s.gateDb == null ? CallGateMode.auto : CallGateMode.fixed)
        : CallGateMode.values.firstWhere((e) => e.name == m);
    s.gateMargin = d('gateMargin') ?? s.gateMargin;
    if (j['shotGate'] is bool) s.shotGate = j['shotGate']! as bool;
    s.shotGateMargin = d('shotGateMargin') ?? s.shotGateMargin;
    return s;
  }

  /// Call threshold, dB.
  double callDb = 85;

  /// Shot threshold, dB.
  double shotDb = 112;

  /// Shortest gap between two shots, ms.
  double echoMs = 120;

  /// dB SPL at digital full scale (calibration).
  double offset = 120;

  /// Shortest call, ms.
  double minCallMs = 80;

  /// Window for a 2nd shot after the 1st, ms.
  double secondWinMs = 1000;

  /// The gate handed to the detector: calls quieter than this are ignored. With `gateMode` fixed it is the shooter's
  /// value; with auto, `CallGate.resolved` fills it in from the round before the settings reach the timer.
  double? gateDb;

  /// How the call gate is set. Auto is the 7.0.7 default.
  CallGateMode gateMode = CallGateMode.auto;

  /// Auto gate: dB below the athlete's median call (7.0.7 "Gate margin", 3 to 15).
  double gateMargin = 6;

  /// Shot gate (`ShotGate`): a 1st shot quieter than the athlete's own shots is the next shooter's and is dropped.
  /// Not in 7.0.7 or the Swift app.
  bool shotGate = true;

  /// Shot gate: dB below the athlete's median shot level (3 to 20).
  double shotGateMargin = 10;

  /// The keys Swift's `Codable` writes; `gateDb` is left out when there is none.
  Map<String, Object?> toJson() => {
    'callDb': callDb,
    'shotDb': shotDb,
    'echoMs': echoMs,
    'offset': offset,
    'minCallMs': minCallMs,
    'secondWinMs': secondWinMs,
    if (gateDb != null) 'gateDb': gateDb,
    'gateMode': gateMode.name,
    'gateMargin': gateMargin,
    'shotGate': shotGate,
    'shotGateMargin': shotGateMargin,
  };

  /// A separate value with the same fields.
  TimerSettings copy() => TimerSettings.fromJson(toJson());

  /// What the detector receives; `gateDb` as it stands (`CallGate.resolved` sets it before this is read).
  DetectorConfig get detectorConfig => DetectorConfig(
    callDb: callDb,
    shotDb: shotDb,
    echoMs: echoMs,
    offset: offset,
    minCallMs: minCallMs,
    secondWinMs: secondWinMs,
    gateDb: gateDb,
  );

  @override
  bool operator ==(Object other) =>
      other is TimerSettings &&
      other.callDb == callDb &&
      other.shotDb == shotDb &&
      other.echoMs == echoMs &&
      other.offset == offset &&
      other.minCallMs == minCallMs &&
      other.secondWinMs == secondWinMs &&
      other.gateDb == gateDb &&
      other.gateMode == gateMode &&
      other.gateMargin == gateMargin &&
      other.shotGate == shotGate &&
      other.shotGateMargin == shotGateMargin;

  @override
  int get hashCode => Object.hash(
    callDb,
    shotDb,
    echoMs,
    offset,
    minCallMs,
    secondWinMs,
    gateDb,
    gateMode,
    gateMargin,
    shotGate,
    shotGateMargin,
  );
}

/// The receiver the timer is tuned and tested with: a DJI Mic Mini 2, transmitter on the shooter, receiver plugged
/// into the phone. Recognised by the maker's name the receiver itself reports over USB ("DJI …"), which the Android
/// plugin reads for every USB input, so no list of brands or vendor numbers is kept here. Where the platform gives
/// no maker name, only a device name containing "DJI" counts. "Wireless Mic Rx", the product name the receiver
/// gave the owner's phones (24 Nov and 1 Dec 2026), is not a rule: other makers' receivers use the same words, and
/// one of them must never be shown as the DJI or as tested. Any DJI receiver counts; the model is not told apart.
/// Preference lives here and in `TimerSession`, never in `AudioDetector`.
abstract final class ReferenceReceiver {
  /// The name shown to the shooter.
  static const name = 'DJI Mic Mini 2';

  /// The brand, in lower case, looked for in the maker's name and in the device name.
  static const brand = 'dji';

  /// True for an external input made by DJI. A known [maker] decides alone; with no maker name the device name
  /// must itself contain "DJI", in any case. A product name alone ("Wireless Mic Rx") is never enough.
  static bool matches({required String label, required bool isExternal, String maker = ''}) {
    if (!isExternal) return false;
    if (maker.trim().isNotEmpty) return maker.toLowerCase().contains(brand);
    return label.toLowerCase().contains(brand);
  }

  /// The name to show for an input: the maker's name before the device name, unless the device name has it.
  static String displayName({required String label, required String maker}) {
    final by = maker.trim();
    if (by.isEmpty || label.toLowerCase().contains(by.toLowerCase())) return label;
    return '$by $label';
  }

  /// The input id to hand the detector. An input the shooter picked is always honoured. Under System default a
  /// connected DJI receiver wins over other external inputs; with none, "" keeps the detector's own rule
  /// (first external input, else the phone mic).
  static String inputId(AudioInput choice, {required List<AudioInput> among}) {
    if (choice.id.isNotEmpty) return choice.id;
    for (final input in among) {
      if (input.isReferenceReceiver) return input.id;
    }
    return '';
  }
}

/// A microphone or receiver the session can use.
class AudioInput {
  /// Creates an input. [kind] is the Android device type in words ("USB device"); it is not in the Swift type.
  const AudioInput({required this.id, required this.label, required this.isExternal, this.kind = '', this.maker = ''});

  /// On Android the `AudioDeviceInfo` id as text; "" is System default.
  final String id;

  /// The device's name.
  final String label;

  /// True for anything but the built-in microphone (DJI, Lark, wired).
  final bool isExternal;

  /// The device type in words, for the audio check line.
  final String kind;

  /// The maker's name the device reports over USB ("DJI Technology Co., Ltd."); "" when the platform does not tell.
  final String maker;

  /// The name to show: the maker's name and the device name.
  String get displayName => ReferenceReceiver.displayName(label: label, maker: maker);

  /// A DJI receiver (`ReferenceReceiver`).
  bool get isReferenceReceiver => ReferenceReceiver.matches(label: label, isExternal: isExternal, maker: maker);

  /// "System default": a plugged-in DJI receiver first, then any other receiver, then the phone mic.
  static const systemDefault = AudioInput(id: '', label: 'System default', isExternal: false);

  @override
  bool operator ==(Object other) =>
      other is AudioInput &&
      other.id == id &&
      other.label == label &&
      other.isExternal == isExternal &&
      other.kind == kind &&
      other.maker == maker;

  @override
  int get hashCode => Object.hash(id, label, isExternal, kind, maker);

  @override
  String toString() => 'AudioInput($id, $label, ${isExternal ? 'external' : 'built-in'})';
}

/// The input currently carrying audio.
class AudioRoute {
  /// Creates a route.
  const AudioRoute({required this.id, required this.label, required this.isExternal, this.kind = '', this.maker = ''});

  /// The device id as text.
  final String id;

  /// The device's name.
  final String label;

  /// True for anything but the built-in microphone.
  final bool isExternal;

  /// The device type in words, for the audio check line.
  final String kind;

  /// The maker's name the device reports over USB ("DJI Technology Co., Ltd."); "" when the platform does not tell.
  final String maker;

  /// The name to show: the maker's name and the device name.
  String get displayName => ReferenceReceiver.displayName(label: label, maker: maker);

  /// A DJI receiver (`ReferenceReceiver`).
  bool get isReferenceReceiver => ReferenceReceiver.matches(label: label, isExternal: isExternal, maker: maker);

  /// Nothing is carrying audio.
  static const noInput = AudioRoute(id: '', label: 'No input', isExternal: false);

  @override
  bool operator ==(Object other) =>
      other is AudioRoute &&
      other.id == id &&
      other.label == label &&
      other.isExternal == isExternal &&
      other.kind == kind &&
      other.maker == maker;

  @override
  int get hashCode => Object.hash(id, label, isExternal, kind, maker);

  @override
  String toString() => 'AudioRoute($id, $label, ${isExternal ? 'external' : 'built-in'})';
}

/// Why a sound was not counted.
enum RejectReason {
  /// A shot with no call before it.
  noCall('nocall', 'Shot with no call before it'),

  /// Too short for a call.
  click('click', 'Click, too short for a call'),

  /// A call below the gate.
  quietCall('quiet', 'Call below gate (next shooter)'),

  /// A 1st shot below the shot gate (`ShotGate`). Counted by the Record model, never sent by the detector.
  quietShot('quietshot', 'Shot below gate (next shooter)'),

  /// A loud sound without shot character.
  loudVoice('loudvoice', 'Loud sound without shot character');

  const RejectReason(this.wire, this.text);

  /// The Swift raw value, the same as `Reject.wire`.
  final String wire;

  /// The line for the shooter.
  final String text;

  /// The reason with this raw value, or null.
  static RejectReason? fromWire(String wire) {
    for (final r in values) {
      if (r.wire == wire) return r;
    }
    return null;
  }
}

/// The phones the timing promise covers (fixed decision 3 of docs/android/phases.md): a phone that passed the
/// device certification of phase A8, with the USB-C DJI Mic Mini 2. The list itself is the reviewed data file
/// `tested_phones.dart` ([TestedPhoneList]); every phone off it reads "This phone is not tested for timing".
abstract final class TestedPhones {
  /// `Build.MANUFACTURER MODEL` of each certified phone, as the plugin reports it.
  static final models = {for (final p in TestedPhoneList.phones) p.model};

  /// True when [model] is certified and the input is the reference receiver.
  static bool isTested({required String model, required bool isReferenceReceiver}) =>
      isReferenceReceiver && models.contains(model);
}

/// The input mode in words, from the AAudio input preset the stream was granted.
abstract final class InputMode {
  /// `AAUDIO_INPUT_PRESET_UNPROCESSED`.
  static const unprocessed = 9;

  /// `AAUDIO_INPUT_PRESET_VOICE_RECOGNITION`.
  static const voiceRecognition = 6;

  /// "raw input" for the unprocessed preset; anything else is named so the shooter sees it is not raw.
  static String text(int grantedPreset) => switch (grantedPreset) {
    unprocessed => 'raw input',
    voiceRecognition => 'voice recognition input (not raw)',
    < 0 => 'input mode unknown',
    _ => 'input preset $grantedPreset (not raw)',
  };
}

/// The audio check line on the Timer tab.
class AudioDiagnostics {
  /// Everything at its "no input" value.
  AudioDiagnostics();

  /// The device's name.
  String label = 'No input';

  /// The kind of port: on iOS the session port type, on Android the device type in words.
  String portType = '';

  /// Android only: the maker's name the input reports over USB; "" leaves it off the line.
  String maker = '';

  /// The hardware's own sample rate, Hz.
  double hardwareRate = 0;

  /// The rate the detector runs at, Hz.
  double rate = 0;

  /// Channels the input delivers.
  int channels = 0;

  /// The channel being timed, from 1.
  int activeChannel = 1;

  /// Input buffers received so far.
  int buffers = 0;

  /// Audio arrived since the last check.
  bool flowing = false;

  /// Watchdog restarts since audio last flowed for five seconds.
  int restarts = 0;

  /// The input is the DJI Mic Mini 2 receiver.
  bool isReferenceReceiver = false;

  /// Android only: the input mode in words (`InputMode.text`); "" leaves it off the line.
  String mode = '';

  /// Android only: whether this phone with this input is certified for timing; null leaves it off the line.
  bool? tested;

  /// What the "tested" text calls the device.
  String device = 'phone';

  /// Android only: frames the capture ring had to drop because the timing isolate was behind. Must stay 0.
  int lostSamples = 0;

  /// Android only: the most the timing isolate was ever behind the microphone, ms.
  double maxLagMs = 0;

  /// The audio check line, worded as the 7.0.7 page's `diag` handler, with the DJI receiver named as such:
  /// "Audio in: DJI Mic Mini 2 receiver (USBAudio) · 48 kHz · 2 ch, using ch 1 · receiving". On Android the mode
  /// and "tested or not" follow (fixed decision 3), and a known maker's name stands beside the kind:
  /// "(USB device, by DJI Technology Co., Ltd.)".
  String get line {
    const prefix = 'AVAudioSessionPort';
    final kind = portType.startsWith(prefix) ? portType.substring(prefix.length) : portType;
    final name = isReferenceReceiver ? '${ReferenceReceiver.name} receiver' : (label.isEmpty ? 'input' : label);
    final khz = (rate / 100).round() / 10; // Math.round(rate / 100) / 10
    final rateText = khz == khz.roundToDouble() ? khz.toInt().toString() : khz.toString();
    final testedText = switch (tested) {
      null => '',
      true => ' · tested $device',
      false => ' · This $device is not tested for timing',
    };
    final by = maker.trim().isEmpty ? '' : 'by ${maker.trim()}';
    final port = [kind, by].where((part) => part.isNotEmpty).join(', ');
    return 'Audio in: $name${port.isEmpty ? '' : ' ($port)'} · $rateText kHz · $channels ch'
        '${channels > 1 ? ', using ch $activeChannel' : ''} · ${flowing ? 'receiving' : 'NO AUDIO'}'
        '${restarts > 0 ? ' · restarted ${restarts}x' : ''}'
        '${mode.isEmpty ? '' : ' · $mode'}$testedText';
  }

  List<Object?> get _fields => [
    label,
    portType,
    maker,
    hardwareRate,
    rate,
    channels,
    activeChannel,
    buffers,
    flowing,
    restarts,
    isReferenceReceiver,
    mode,
    tested,
    device,
    lostSamples,
    maxLagMs,
  ];

  @override
  bool operator ==(Object other) => other is AudioDiagnostics && _sameList(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// Result of one timed target.
class TimedTarget {
  /// Creates the value.
  const TimedTarget({required this.firstMs, this.secondMs, this.callDb});

  /// Call to 1st shot, ms.
  final double firstMs;

  /// Call to 2nd shot, ms, when fired inside the window.
  final double? secondMs;

  /// Call peak, dB.
  final double? callDb;

  @override
  bool operator ==(Object other) =>
      other is TimedTarget && other.firstMs == firstMs && other.secondMs == secondMs && other.callDb == callDb;

  @override
  int get hashCode => Object.hash(firstMs, secondMs, callDb);

  @override
  String toString() => 'TimedTarget($firstMs, $secondMs, $callDb)';
}

bool _sameList(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i], y = b[i];
    if (x is List<Object?> && y is List<Object?>) {
      if (!_sameList(x, y)) return false;
    } else if (x != y) {
      return false;
    }
  }
  return true;
}

/// Everything the session reports, in the order the page received it from MicBridge. The Swift enum `TimerEvent`;
/// each case is a class here.
sealed class TimerEvent {
  const TimerEvent();

  List<Object?> get _fields;

  @override
  bool operator ==(Object other) =>
      other is TimerEvent && other.runtimeType == runtimeType && _sameList(other._fields, _fields);

  @override
  int get hashCode => Object.hash(runtimeType, Object.hashAll(_fields));

  @override
  String toString() => '$runtimeType$_fields';
}

/// `.started`: the microphone runs.
final class TimerStarted extends TimerEvent {
  /// Creates the event.
  const TimerStarted({required this.route, required this.sampleRate, this.recording});

  /// The input in use.
  final AudioRoute route;

  /// Hz.
  final double sampleRate;

  /// File name of the round audio, when it is being recorded.
  final String? recording;

  @override
  List<Object?> get _fields => [route, sampleRate, recording];
}

/// `.inputs`: the list of inputs was read.
final class TimerInputs extends TimerEvent {
  /// Creates the event.
  const TimerInputs(this.inputs);

  /// Every input the shooter can pick.
  final List<AudioInput> inputs;

  @override
  List<Object?> get _fields => [inputs];
}

/// `.route`: a receiver was plugged in or pulled out.
final class TimerRouteChanged extends TimerEvent {
  /// Creates the event.
  const TimerRouteChanged(this.route);

  /// The input in use now.
  final AudioRoute route;

  @override
  List<Object?> get _fields => [route];
}

/// `.restarted`: the capture was built again (hardware change, or no audio).
final class TimerRestarted extends TimerEvent {
  /// Creates the event.
  const TimerRestarted({required this.route, required this.sampleRate, required this.reason});

  /// The input in use now.
  final AudioRoute route;

  /// Hz.
  final double sampleRate;

  /// "hardware change" or "no audio, restart n of 3".
  final String reason;

  @override
  List<Object?> get _fields => [route, sampleRate, reason];
}

/// `.error`: timing is not running; the text says why and what to do.
final class TimerError extends TimerEvent {
  /// Creates the event.
  const TimerError(this.message);

  /// For the shooter.
  final String message;

  @override
  List<Object?> get _fields => [message];
}

/// `.note`: something to tell the shooter while timing continues.
final class TimerNote extends TimerEvent {
  /// Creates the event.
  const TimerNote(this.message);

  /// For the shooter.
  final String message;

  @override
  List<Object?> get _fields => [message];
}

/// `.firstShot`: the 1st shot of a target, as soon as it is confirmed.
final class TimerFirstShot extends TimerEvent {
  /// Creates the event.
  const TimerFirstShot(this.ms, {this.shotDb});

  /// Call to 1st shot, ms.
  final double ms;

  /// Level of the shot, dB (RMS of its first 5 ms), or null when the detector gave none.
  final double? shotDb;

  @override
  List<Object?> get _fields => [ms, shotDb];
}

/// `.target`: one timed target.
final class TimerTargetTimed extends TimerEvent {
  /// Creates the event.
  const TimerTargetTimed(this.target);

  /// The times.
  final TimedTarget target;

  @override
  List<Object?> get _fields => [target];
}

/// `.rejected`: a sound that was not counted.
final class TimerRejected extends TimerEvent {
  /// Creates the event.
  const TimerRejected(this.reason);

  /// Why.
  final RejectReason reason;

  @override
  List<Object?> get _fields => [reason];
}

/// `.level`: the level meter.
final class TimerLevel extends TimerEvent {
  /// Creates the event.
  const TimerLevel({this.voiceDb, this.peakDb});

  /// Voice-band peak, dB; null in silence.
  final double? voiceDb;

  /// Broadband peak, dB; null in silence.
  final double? peakDb;

  @override
  List<Object?> get _fields => [voiceDb, peakDb];
}

/// `.diagnostics`: the audio check line, twice a second.
final class TimerDiagnostics extends TimerEvent {
  /// Creates the event.
  const TimerDiagnostics(this.diagnostics);

  /// The values behind the line.
  final AudioDiagnostics diagnostics;

  @override
  List<Object?> get _fields => [diagnostics];
}

/// `.recordingSaved`: the round audio file is closed.
final class TimerRecordingSaved extends TimerEvent {
  /// Creates the event.
  const TimerRecordingSaved({required this.name, required this.seconds, required this.megabytes});

  /// File name.
  final String name;

  /// Length.
  final double seconds;

  /// Size.
  final double megabytes;

  @override
  List<Object?> get _fields => [name, seconds, megabytes];
}

/// Everything a screen needs from a shot timer. `TimerSession` is the real one; a scripted timer for previews and
/// UI tests implements it too, so no screen ever downcasts. Starting and stopping cross to the timing isolate and
/// to Android, so they are futures here where Swift's are plain calls.
abstract interface class ShotTimerControlling {
  /// The microphone runs.
  bool get isRunning;

  /// Round audio is being written.
  bool get isRecording;

  /// The inputs the shooter can pick.
  List<AudioInput> get inputs;

  /// The input in use.
  AudioRoute get route;

  /// Hz.
  double get sampleRate;

  /// The values behind the audio check line.
  AudioDiagnostics get diagnostics;

  /// Level meter, voice band.
  double? get voiceDb;

  /// Level meter, broadband.
  double? get peakDb;

  /// The last error, until the next start.
  String? get lastError;

  /// The last note.
  String? get lastNote;

  /// Path of the last round audio file.
  String? get lastRecordingPath;

  /// The settings in force.
  TimerSettings get settings;

  /// Every event, in order.
  void Function(TimerEvent event)? onEvent;

  /// Asks for the microphone, then starts timing on [input].
  Future<void> start({AudioInput input, bool record, String sessionName});

  /// Stops the microphone and closes the recording.
  Future<void> stop();

  /// New settings; they reach the detector with the next buffer.
  void apply(TimerSettings settings);

  /// Arms the next target.
  void arm({required bool beep, required bool once});

  /// Stops timing targets; the microphone keeps running.
  void disarm();

  /// Reads the input list.
  Future<void> refreshInputs();

  /// The last round audio file, for a share sheet. Null when none was saved.
  String? recordingToShare();
}
