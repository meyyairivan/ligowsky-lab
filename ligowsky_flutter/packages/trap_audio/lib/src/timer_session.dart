// Port of Packages/ShotTimer/Sources/ShotTimer/TimerSession.swift.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:trap_io/trap_io.dart';

import 'engine_interfaces.dart';
import 'performance_marks.dart';
import 'timer_types.dart';

/// When the watchdog acts. The numbers are those of phase A4 (build item 5, gate row 7): a stall of 0.5 s restarts
/// the capture, so a restart comes within 1 s; three restarts, then the shooter is told. Swift waits 1.5 s.
class WatchdogPolicy {
  /// The Android values.
  const WatchdogPolicy({
    this.tickSeconds = 0.5,
    this.stallSeconds = 0.5,
    this.maxRestarts = 3,
    this.healthySeconds = 5,
    this.settleSeconds = 0.3,
  });

  /// How often the buffer count is read.
  final double tickSeconds;

  /// No new buffer for this long is a stall.
  final double stallSeconds;

  /// Restarts before giving up.
  final int maxRestarts;

  /// Audio flowing this long clears the restart count.
  final double healthySeconds;

  /// Wait after a plug or unplug before building the capture again, so the route has settled.
  final double settleSeconds;
}

/// The shot timer as the app sees it. A port of 7.0.7's `MicBridge`: it starts and stops the microphone,
/// restarts it after hardware changes or silence, records round audio, and publishes results.
/// Rule kept from the original: the audio configuration is set once, in start. Nothing re-applies it while timing
/// runs. All state changes happen on the UI isolate; the detector runs in the timing isolate and delivers its
/// callbacks here. Keeping the screen awake is the app's job, driven by [isRunning].
class TimerSession extends ChangeNotifier implements ShotTimerControlling {
  /// Tests inject fakes here; the app uses `TimerSession.live()` (live_session.dart).
  TimerSession({
    required ShotDetecting detector,
    required this._recorder,
    required this._platform,
    this.policy = const WatchdogPolicy(),
    this.marks = const TimelineMarks(),
  }) : _detector = detector {
    double? shotDb; // reported just before the first shot it belongs to
    detector.onShotLevel = (db) => shotDb = db.isFinite ? db : null;
    detector.onFirstShot = (ms) {
      final level = shotDb;
      shotDb = null;
      _emit(TimerFirstShot(ms, shotDb: level));
    };
    detector.onTarget = (t1, t2, db) => _emit(TimerTargetTimed(TimedTarget(firstMs: t1, secondMs: t2, callDb: db)));
    detector.onReject = (r) => _emit(TimerRejected(RejectReason.fromWire(r.wire) ?? RejectReason.noCall));
    detector.onLevel = (v, p) {
      _endStartMark(); // the first level reading ends `timer.start`
      _voiceDb = v.isFinite ? v : null;
      _peakDb = p.isFinite ? p : null;
      _emit(TimerLevel(voiceDb: _voiceDb, peakDb: _peakDb));
    };
  }

  /// When the watchdog acts.
  final WatchdogPolicy policy;

  /// Where `timer.start` and `timer.restart` are reported (docs/performance.md budgets).
  final PerformanceMarks marks;

  /// Ends the open `timer.start` interval, if one is open.
  void Function()? _startMark;

  void _endStartMark() {
    _startMark?.call();
    _startMark = null;
  }

  // MARK: observable state

  @override
  bool get isRunning => _isRunning;
  bool _isRunning = false;

  @override
  List<AudioInput> get inputs => _inputs;
  List<AudioInput> _inputs = const [];

  @override
  AudioRoute get route => _route;
  AudioRoute _route = AudioRoute.noInput;

  @override
  double get sampleRate => _sampleRate;
  double _sampleRate = 0;

  @override
  AudioDiagnostics get diagnostics => _diagnostics;
  AudioDiagnostics _diagnostics = AudioDiagnostics();

  @override
  double? get voiceDb => _voiceDb;
  double? _voiceDb;

  @override
  double? get peakDb => _peakDb;
  double? _peakDb;

  @override
  String? get lastError => _lastError;
  String? _lastError;

  @override
  String? get lastNote => _lastNote;
  String? _lastNote;

  @override
  bool get isRecording => _isRecording;
  bool _isRecording = false;

  @override
  String? get lastRecordingPath => _lastRecordingPath;
  String? _lastRecordingPath;

  @override
  TimerSettings get settings => _settings;
  TimerSettings _settings = TimerSettings();

  /// Every event, in order. Screens that need more than the state above subscribe here.
  @override
  void Function(TimerEvent event)? onEvent;

  // MARK: private

  final ShotDetecting _detector;
  final RoundRecording _recorder;
  final AudioPlatform _platform;
  String _recordName = '';
  AudioInput _choice = AudioInput.systemDefault;
  String _model = '';
  String _deviceNoun = 'phone';
  StreamSubscription<AudioPlatformEvent>? _observer;
  bool _disposed = false;
  // every start, stop and restart runs after the one before it
  Future<void> _queue = Future<void>.value();
  // watchdog: restarts the capture when no audio arrives
  Timer? _watchdog;
  bool _tickQueued = false;
  int _lastCount = -1;
  double _stalledFor = 0;
  double _flowingFor = 0;
  int _restarts = 0;
  bool _reportedDead = false;
  Timer? _pendingRestart;

  @override
  void dispose() {
    _disposed = true;
    _watchdog?.cancel();
    _pendingRestart?.cancel();
    unawaited(_observer?.cancel());
    super.dispose();
  }

  Future<void> _serial(Future<void> Function() body) {
    final done = _queue.then((_) => body());
    _queue = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  // MARK: control

  @override
  void apply(TimerSettings settings) {
    _settings = settings;
    _detector.setConfig(settings.detectorConfig);
  }

  @override
  void arm({required bool beep, required bool once}) {
    if (!_isRunning) return;
    _detector.arm(beep: beep, once: once);
  }

  @override
  void disarm() => _detector.disarm();

  /// The last round audio file, for a share sheet. Null when none was saved.
  @override
  String? recordingToShare() {
    final path = _lastRecordingPath;
    if (path == null || !File(path).existsSync()) {
      _fail('No round audio saved yet. Turn on Round audio, then start and stop the timer.');
      return null;
    }
    return path;
  }

  @override
  Future<void> start({
    AudioInput input = AudioInput.systemDefault,
    bool record = false,
    String sessionName = 'round',
  }) => _serial(() async {
    final granted = await _platform.requestPermission();
    await _begin(granted: granted, input: input, record: record, name: sessionName);
  });

  Future<void> _begin({
    required bool granted,
    required AudioInput input,
    required bool record,
    required String name,
  }) async {
    if (!granted) {
      _fail('Microphone access is off. Open Settings > Apps > LIGOWSKY LAB > Permissions and turn Microphone on.');
      return;
    }
    if (_isRunning) await _stopNow(); // closes an open recording and cancels a pending restart
    // From here (the permission dialog left out) to the first level reading: the `timer.start` budget.
    _endStartMark();
    _startMark = marks.begin('timer.start');
    if (_inputs.isEmpty) await _readInputs(); // System default needs the list to find the External microphone
    try {
      _choice = input;
      await _platform.beginSession();
      await _detector.start(preferredInput: ReferenceReceiver.inputId(input, among: _inputs));
      _isRunning = true;
      _lastError = null;
      _observe();
      _route = _routeInfo();
      _sampleRate = _detector.sr;
      _recordName = name;
      String? recording;
      if (record) recording = await _beginRecording();
      _emit(TimerStarted(route: _route, sampleRate: _sampleRate, recording: recording));
      await _readInputs();
      _startWatchdog();
    } on Object catch (error) {
      await _detector.stop();
      _removeObservers();
      await _platform.endSession();
      _fail('The microphone could not start (${_describe(error)}).');
    }
  }

  @override
  Future<void> stop() => _serial(_stopNow);

  Future<void> _stopNow() async {
    _endStartMark();
    if (!_isRunning) return;
    _isRunning = false;
    _watchdog?.cancel();
    _watchdog = null;
    _pendingRestart?.cancel();
    _pendingRestart = null;
    await _detector.setTap(null); // before the capture closes: the tap lives in the timing isolate
    await _detector.stop();
    _removeObservers();
    await _platform.endSession();
    await _endRecording();
    notifyListeners();
  }

  // MARK: round audio

  Future<String?> _beginRecording() async {
    final meta = <String, Object?>{
      'app': 'LIGOWSKY-LAB',
      'session': _recordName,
      'mic': _route.displayName,
      'timer': <String, Object?>{
        'callDb': _settings.callDb,
        'shotDb': _settings.shotDb,
        'echoMs': _settings.echoMs,
        'offset': _settings.offset,
        'minCallMs': _settings.minCallMs,
        'secondWinMs': _settings.secondWinMs,
        'gateDb': _settings.gateDb,
        'gateMode': _settings.gateMode.name,
        'gateMargin': _settings.gateMargin,
        'shotGate': _settings.shotGate,
        'shotGateMargin': _settings.shotGateMargin,
      },
    };
    try {
      final path = await _recorder.begin(name: _recordName, sampleRate: _detector.sr, meta: meta);
      await _detector.setTap(_recorder.tapHandle);
      _isRecording = true;
      return path.split(RegExp(r'[\\/]')).last;
    } on Object catch (error) {
      await _detector.setTap(null);
      _note('Round audio could not start (${_describe(error)}). Timing continues.');
      return null;
    }
  }

  Future<void> _endRecording() async {
    await _detector.setTap(null);
    if (!_recorder.isRecording) return;
    _isRecording = false;
    final saved = await _recorder.finish();
    final path = saved.path;
    if (path == null) return;
    _lastRecordingPath = path;
    _emit(
      TimerRecordingSaved(name: path.split(RegExp(r'[\\/]')).last, seconds: saved.seconds, megabytes: saved.megabytes),
    );
  }

  // MARK: inputs and route

  /// Lists inputs. Nothing about the audio configuration is touched, running or not.
  @override
  Future<void> refreshInputs() => _serial(_readInputs);

  Future<void> _readInputs() async {
    final system = await _platform.system();
    _inputs = List.unmodifiable(system.inputs);
    _model = system.model;
    _deviceNoun = system.deviceNoun;
    _emit(TimerInputs(_inputs));
  }

  AudioRoute _routeInfo() {
    final id = _detector.routeId;
    for (final input in _inputs) {
      if (input.id == id) {
        return AudioRoute(
          id: input.id,
          label: input.label,
          isExternal: input.isExternal,
          kind: input.kind,
          maker: input.maker,
        );
      }
    }
    return AudioRoute.noInput;
  }

  void _observe() {
    if (_observer != null) return;
    _observer = _platform.events.listen((event) {
      switch (event) {
        // Only real plug and unplug events count: the list of input ids has to differ.
        case AudioPlatformEvent.devicesChanged:
          unawaited(_serial(_devicesChanged));
        case AudioPlatformEvent.interrupted:
          unawaited(_serial(() => _stopBecause('Timing stopped by a call or alarm. Start the timer again.')));
        // ADR-010: no microphone while the app is not on the screen. The words are the Swift Timer screen's.
        case AudioPlatformEvent.background:
          unawaited(
            _serial(() => _stopBecause('Timing stopped when the app left the screen. Start the timer to go on.')),
          );
      }
    });
  }

  void _removeObservers() {
    unawaited(_observer?.cancel());
    _observer = null;
  }

  Future<void> _stopBecause(String message) async {
    if (!_isRunning) return;
    await _stopNow();
    _fail(message);
  }

  /// A receiver was plugged in or pulled out. Android does not move an open stream to the new device by itself
  /// (and the capture is told not to), so wait for the route to settle, then build a fresh capture on it.
  Future<void> _devicesChanged() async {
    if (!_isRunning) return;
    final before = {for (final i in _inputs) i.id};
    await _readInputs();
    final after = {for (final i in _inputs) i.id};
    if (before.length == after.length && before.containsAll(after)) return;
    _scheduleRestart(after: policy.settleSeconds, reason: 'hardware change');
  }

  // MARK: restart and watchdog

  void _scheduleRestart({required double after, required String reason}) {
    _pendingRestart?.cancel();
    _pendingRestart = Timer(Duration(microseconds: (after * 1e6).round()), () {
      _pendingRestart = null;
      unawaited(_serial(() => _restart(reason)));
    });
  }

  Future<void> _restart(String reason) async {
    if (!_isRunning) return;
    final endMark = marks.begin('timer.restart'); // the rebuild, after the route settled (the budget's 500 ms)
    try {
      final wasRecording = _recorder.isRecording;
      final oldRate = _recorder.sampleRate;
      final oldRoute = _route;
      if (wasRecording) await _detector.setTap(null);
      await _detector.rebuild(preferredInput: ReferenceReceiver.inputId(_choice, among: _inputs));
      if (wasRecording && oldRate != _detector.sr) {
        await _endRecording();
        await _beginRecording();
      } else if (wasRecording) {
        await _detector.setTap(_recorder.tapHandle);
      }
      _route = _routeInfo();
      _sampleRate = _detector.sr;
      _stalledFor = 0;
      _lastCount = -1; // the new capture counts from 0
      if (_route != oldRoute) _emit(TimerRouteChanged(_route));
      _emit(TimerRestarted(route: _route, sampleRate: _sampleRate, reason: reason));
    } on Object catch (error) {
      await _stopNow();
      _fail('The microphone stopped (${_describe(error)}). Start the timer again.');
    } finally {
      endMark();
    }
  }

  void _startWatchdog() {
    _watchdog?.cancel();
    _lastCount = -1;
    _stalledFor = 0;
    _flowingFor = 0;
    _restarts = 0;
    _reportedDead = false;
    _watchdog = Timer.periodic(Duration(microseconds: (policy.tickSeconds * 1e6).round()), (_) {
      if (_tickQueued) return; // a restart is still under way
      _tickQueued = true;
      unawaited(_serial(tick).whenComplete(() => _tickQueued = false));
    });
  }

  /// One watchdog check. The timer calls it twice a second; tests call it directly.
  @visibleForTesting
  Future<void> tick() async {
    if (!_isRunning) return;
    final n = _detector.bufferCount();
    if (n == _lastCount) {
      _stalledFor += policy.tickSeconds;
      _flowingFor = 0;
    } else {
      _lastCount = n;
      _stalledFor = 0;
      _flowingFor += policy.tickSeconds;
    }
    if (_flowingFor >= policy.healthySeconds) {
      _restarts = 0;
      _reportedDead = false;
    }
    if (_stalledFor >= policy.stallSeconds) {
      if (_restarts < policy.maxRestarts) {
        _restarts += 1;
        _stalledFor = 0;
        await _restart('no audio, restart $_restarts of ${policy.maxRestarts}');
        if (!_isRunning) return;
      } else if (!_reportedDead) {
        _reportedDead = true;
        _note(
          'No audio is arriving from ${_route.isExternal ? 'the external microphone' : (_route.label.isEmpty ? 'the microphone' : _route.label)}. '
          'Unplug and replug the receiver, check the transmitter is on, then start the timer again.',
        );
      }
    }
    final port = _routeInfo();
    final d = AudioDiagnostics()
      ..label = port.label
      ..portType = port.kind
      ..maker = port.maker
      ..hardwareRate = _detector.sr
      ..rate = _detector.sr
      ..channels = _detector.inputChannels
      ..activeChannel = _detector.activeChannel + 1
      ..buffers = n
      ..flowing = _stalledFor == 0 && n > 0
      ..restarts = _restarts
      ..isReferenceReceiver = port.isReferenceReceiver
      ..isExternal = port.isExternal
      ..mode = InputMode.text(_detector.grantedPreset)
      ..tested = TestedPhones.isTested(model: _model, isReferenceReceiver: port.isReferenceReceiver)
      ..device = _deviceNoun
      ..lostSamples = _detector.lostSamples
      ..maxLagMs = _detector.maxLagMs;
    _diagnostics = d;
    _emit(TimerDiagnostics(d));
  }

  // MARK: events

  static String _describe(Object error) => error is CaptureFailure ? error.message : 'the audio system refused it';

  void _fail(String message) {
    _endStartMark();
    _lastError = message;
    _emit(TimerError(message));
  }

  void _note(String message) {
    _lastNote = message;
    _emit(TimerNote(message));
  }

  void _emit(TimerEvent e) {
    if (_disposed) return;
    onEvent?.call(e);
    notifyListeners();
  }
}
