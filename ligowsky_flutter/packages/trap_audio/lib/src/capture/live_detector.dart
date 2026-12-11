// The live detector as the UI isolate sees it: it owns the timing isolate, which owns the capture and the Dart
// `AudioDetector`. What `AudioDetector.swift` does with AVAudioEngine and the audio session is here and in
// `capture.c`; the detection itself is `audio_detector.dart`, unchanged.
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show RootIsolateToken;

import '../audio_detector.dart';
import '../engine_interfaces.dart';
import '../timer_types.dart';
import 'sample_source.dart';
import 'timing_isolate.dart';

/// `ShotDetecting` on a phone.
class LiveDetector implements ShotDetecting {
  /// [token] lets the timing isolate reach the plugin (beep, round audio). [source] replaces the microphone in
  /// tests.
  LiveDetector({required this._platform, this._token, this._source});

  final AudioPlatform _platform;
  final RootIsolateToken? _token;
  final SourceSpec Function(int deviceId)? _source;

  /// The capture's "started:" line of the last start (device, mode, rates, formats); "" from a test source.
  String startLine = '';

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

  /// Tests: the beep the timing isolate asked for, when it has no plugin to play it.
  void Function()? debugOnBeep;

  /// Tests: the round audio the timing isolate produced, when it has no plugin to write it.
  void Function(int handle, Float32List samples)? debugOnTap;

  /// Name of the isolate the last result was measured in.
  String? lastDetectionIsolate;

  DetectorConfig _config = DetectorConfig();
  Isolate? _isolate;
  ReceivePort? _port;
  SendPort? _control;
  Completer<void>? _started;
  Completer<void>? _stopped;
  final Map<int, Completer<void>> _acks = {};
  int _nextAck = 0;
  bool _dead = false;
  int _frozenCount = 0;
  Map<String, Object?> _stats = const {};

  double _sr = 48000;
  int _channels = 0;
  int _activeChannel = 0;
  String _routeId = '';
  int _preset = -1;

  @override
  double get sr => _sr;

  @override
  int get inputChannels => _channels;

  @override
  int get activeChannel => _activeChannel;

  @override
  String get routeId => _routeId;

  @override
  int get grantedPreset => _preset;

  @override
  int get lostSamples => (_stats['lost'] as int?) ?? 0;

  @override
  double get maxLagMs => (_stats['maxLagMs'] as double?) ?? 0;

  /// The last counters the timing isolate sent (ten times a second): buffers, callbacks, frames, processed, lost,
  /// xruns, disconnects, streamDevice, maxLagMs.
  Map<String, Object?> get stats => _stats;

  /// The device the detector opens for [preferred]: that device when it is in [inputs]; else the first external
  /// input (a plugged-in receiver over the phone mic); else 0, the system default. The rule of
  /// `AudioDetector.start(preferredInput:)` in Swift.
  static int resolveDeviceId(String preferred, List<AudioInput> inputs) {
    if (preferred.isNotEmpty) {
      for (final input in inputs) {
        if (input.id == preferred) return int.tryParse(input.id) ?? 0;
      }
    }
    for (final input in inputs) {
      if (input.isExternal) return int.tryParse(input.id) ?? 0;
    }
    return 0;
  }

  @override
  void setConfig(DetectorConfig c) {
    _config = c;
    _control?.send(['config', c]);
  }

  @override
  Future<void> start({required String preferredInput}) async {
    if (_isolate != null) await stop();
    final system = await _platform.system();
    final deviceId = resolveDeviceId(preferredInput, system.inputs);
    final port = ReceivePort();
    final started = Completer<void>();
    _port = port;
    _started = started;
    _dead = false;
    _stats = const {};
    port.listen(_onMessage);
    final spec = _source?.call(deviceId) ?? RingSpec(deviceId);
    final isolate = await Isolate.spawn(
      timingMain,
      TimingArgs(port: port.sendPort, spec: spec, config: _config, token: _token),
      debugName: timingIsolateName,
    );
    _isolate = isolate;
    isolate.addOnExitListener(port.sendPort, response: const {'type': 'exited'});
    try {
      await started.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      _teardown();
      throw const CaptureFailure('the audio system did not answer');
    } on CaptureFailure {
      _teardown();
      rethrow;
    }
  }

  @override
  Future<void> rebuild({required String preferredInput}) async {
    await stop();
    await start(preferredInput: preferredInput);
  }

  @override
  Future<void> stop() async {
    final control = _control;
    if (_isolate == null) return;
    if (control != null && !_dead) {
      final stopped = Completer<void>();
      _stopped = stopped;
      control.send(['stop']);
      await stopped.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    }
    _teardown();
  }

  void _teardown() {
    _frozenCount = bufferCount();
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _control = null;
    _port?.close();
    _port = null;
    _started = null;
    _stopped = null;
    for (final ack in _acks.values) {
      if (!ack.isCompleted) ack.complete();
    }
    _acks.clear();
  }

  @override
  void arm({required bool beep, required bool once}) => _control?.send(['arm', beep, once]);

  @override
  void disarm() => _control?.send(['disarm']);

  /// The capture's own callback counter, read straight from C so a busy UI isolate cannot make flowing audio look
  /// stalled. It stops rising when the device stops delivering, and is frozen when the timing isolate has died.
  @override
  int bufferCount() {
    if (_isolate == null || _dead) return _frozenCount;
    if (_source != null) return (_stats['callbacks'] as int?) ?? 0;
    return CaptureLibrary.open().stat(CaptureStat.callbacks);
  }

  /// Debug (gate A4 row 7): makes the capture behave as an input that went dead, until turned off again.
  void debugStall({required bool on}) => CaptureLibrary.open().debugStall(on ? 1 : 0);

  @override
  Future<void> setTap(int? recorderHandle) async {
    final control = _control;
    if (control == null || _dead) return;
    final id = _nextAck++;
    final ack = Completer<void>();
    _acks[id] = ack;
    control.send(['tap', recorderHandle, id]);
    await ack.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    _acks.remove(id);
  }

  void _onMessage(Object? message) {
    final m = message! as Map<Object?, Object?>;
    switch (m['type']) {
      case 'control':
        _control = m['port']! as SendPort;
        _control!.send(['config', _config]); // a setConfig that came while the isolate was starting
      case 'started':
        _sr = m['rate']! as double;
        _channels = m['channels']! as int;
        _activeChannel = 0;
        final device = m['streamDevice']! as int;
        _routeId = device > 0 ? '$device' : '';
        _preset = m['grantedPreset']! as int;
        startLine = m['line'] as String? ?? '';
        _started?.complete();
      case 'error':
        _started?.completeError(CaptureFailure(m['message']! as String));
      case 'first':
        final shotDb = m['shotDb'] as double?;
        if (shotDb != null) onShotLevel?.call(shotDb);
        onFirstShot?.call(m['ms']! as double);
      case 'target':
        lastDetectionIsolate = m['isolate'] as String?;
        onTarget?.call(m['first']! as double, m['second'] as double?, m['callDb'] as double?);
      case 'reject':
        onReject?.call(m['reason']! as Reject);
      case 'level':
        onLevel?.call(m['voice']! as double, m['peak']! as double);
      case 'stats':
        _stats = m.cast<String, Object?>();
        _activeChannel = m['activeChannel']! as int;
        _channels = m['inputChannels']! as int;
        final device = m['streamDevice']! as int;
        if (device > 0) _routeId = '$device';
      case 'ack':
        _acks[m['id']]?.complete();
      case 'beep':
        debugOnBeep?.call();
      case 'tap':
        debugOnTap?.call(m['handle']! as int, m['samples']! as Float32List);
      case 'stopped':
        _stopped?.complete();
      case 'exited':
        // The isolate ended without being asked to: freeze the count so the watchdog rebuilds the capture.
        if (_stopped == null && _isolate != null) {
          _frozenCount = bufferCount();
          _dead = true;
          final started = _started;
          if (started != null && !started.isCompleted) {
            started.completeError(const CaptureFailure('the audio system did not answer'));
          }
        }
    }
  }
}
