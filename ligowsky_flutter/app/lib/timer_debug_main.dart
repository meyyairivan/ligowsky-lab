// Gate A4 on a phone: the timer engine with a bare screen (the Record and Timer screens are phase A5).
// Not the app: a second entry point, built only when it is named.
//
//   cd ligowsky_flutter/app
//   flutter run --release -t lib/timer_debug_main.dart          (timing is only measured on a release build)
//   adb logcat -s flutter trap_audio                            (every line of the screen's log starts "A4")
//
// What each gate row needs from this screen is written in docs/android/gates/A4.md, "To close the gate".

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_design/trap_design.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      title: 'LIGOWSKY timer check',
      debugShowCheckedModeBanner: false,
      theme: bwThemeData(Brightness.light),
      darkTheme: bwThemeData(Brightness.dark),
      home: const TimerDebugScreen(),
    ),
  );
}

/// The debug screen of gate A4.
class TimerDebugScreen extends StatefulWidget {
  /// Creates the screen.
  const TimerDebugScreen({super.key});

  @override
  State<TimerDebugScreen> createState() => _TimerDebugScreenState();
}

class _TimerDebugScreenState extends State<TimerDebugScreen> {
  static const _screen = MethodChannel('ligowsky/screen');

  final LiveTimer _timer = LiveTimer();
  final List<String> _log = [];
  final List<TimedTarget> _live = [];
  AudioInput _input = AudioInput.systemDefault;
  bool _record = true;
  bool _beepStart = false;
  bool _stall = false;
  int _targets = 0;
  int _minute = 0;
  Timer? _minutes;
  Stopwatch? _clock;

  TimerSession get _session => _timer.session;

  @override
  void initState() {
    super.initState();
    _session
      ..onEvent = _onEvent
      ..addListener(_changed);
    unawaited(_session.refreshInputs());
  }

  Future<void> _keepScreenOn(bool on) async {
    await _screen.invokeMethod<void>('keepScreenOn', on);
  }

  @override
  void dispose() {
    _minutes?.cancel();
    _session.removeListener(_changed);
    unawaited(_session.stop());
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _write(String line) {
    debugPrint('A4 $line');
    _log.insert(0, line);
    if (_log.length > 300) _log.removeLast();
    _changed();
  }

  String _ms(double? v) => v == null ? 'none' : v.toStringAsFixed(3);

  void _onEvent(TimerEvent event) {
    switch (event) {
      case TimerStarted(:final route, :final sampleRate, :final recording):
        _write(
          'started: ${route.label} (${route.kind}, id ${route.id}) · ${sampleRate.toInt()} Hz · recording $recording',
        );
        _writeCaptureLine();
        _arm();
      case TimerInputs(:final inputs):
        _write('inputs: ${[for (final i in inputs) '${i.label} [${i.kind}, id ${i.id}]'].join(' · ')}');
      case TimerRouteChanged(:final route):
        _write('route: ${route.label} (${route.kind}, id ${route.id})');
      case TimerRestarted(:final route, :final sampleRate, :final reason):
        _write('restarted ($reason): ${route.label} · ${sampleRate.toInt()} Hz');
        _writeCaptureLine();
        _arm(); // a rebuilt capture comes up disarmed, as on iOS
      case TimerError(:final message):
        _write('error: $message');
        _stopMinutes();
      case TimerNote(:final message):
        _write('note: $message');
      case TimerFirstShot(:final ms):
        _write('1st shot ${_ms(ms)} ms');
      case TimerTargetTimed(:final target):
        _targets += 1;
        _live.add(target);
        _write(
          'target $_targets: first ${_ms(target.firstMs)} ms · second ${_ms(target.secondMs)} ms · '
          'call ${target.callDb?.toStringAsFixed(1) ?? '-'} dB',
        );
        if (_beepStart) _arm();
      case TimerRejected(:final reason):
        _write('rejected: ${reason.text}');
      case TimerRecordingSaved(:final name, :final seconds, :final megabytes):
        _write('saved: $name · ${seconds.toStringAsFixed(1)} s · ${megabytes.toStringAsFixed(2)} MB');
      case TimerLevel() || TimerDiagnostics():
        break;
    }
  }

  /// The C capture's own "started:" line: device, mode, rates, formats.
  void _writeCaptureLine() {
    final line = _timer.detector.startLine;
    if (line.isNotEmpty) _write('capture $line');
  }

  void _arm() => _session.arm(beep: _beepStart, once: _beepStart);

  Future<void> _start() async {
    _targets = 0;
    _live.clear();
    await _keepScreenOn(true);
    await _session.start(input: _input, record: _record, sessionName: 'a4-check');
    if (!_session.isRunning) return;
    _clock = Stopwatch()..start();
    _minute = 0;
    _minutes?.cancel();
    _minutes = Timer.periodic(const Duration(seconds: 1), (_) {
      final minute = (_clock?.elapsed.inSeconds ?? 0) ~/ 60;
      if (minute == _minute) return;
      _minute = minute;
      _write('minute $minute: ${_counters()}');
    });
  }

  String _counters() {
    final s = _timer.detector.stats;
    return 'frames ${s['frames']} processed ${s['processed']} lost ${s['lost']} xruns ${s['xruns']} '
        'disconnects ${s['disconnects']} lag max ${(s['maxLagMs'] as double? ?? 0).toStringAsFixed(1)} ms '
        'restarts ${_session.diagnostics.restarts} targets $_targets';
  }

  void _stopMinutes() {
    _minutes?.cancel();
    _minutes = null;
    unawaited(_keepScreenOn(false));
  }

  Future<void> _stop() async {
    if (_session.isRunning) _write('stopping after ${_clock?.elapsed.inSeconds ?? 0} s: ${_counters()}');
    _stopMinutes();
    await _session.stop();
  }

  void _nextInput() {
    final all = [AudioInput.systemDefault, ..._session.inputs];
    setState(() => _input = all[(all.indexOf(_input) + 1) % all.length]);
  }

  /// Gate row 9: the file just recorded, through `FileAnalyzer`, beside the live times.
  Future<void> _timeRecording() async {
    final path = _session.recordingToShare();
    if (path == null) return;
    _write('timing $path');
    try {
      final r = await _timer.timeRecording(path, settings: _session.settings);
      _write(
        'file: ${r.sampleRate.toInt()} Hz · ${r.channels} ch · ${r.seconds.toStringAsFixed(1)} s · ${r.targets.length} targets',
      );
      var worst = 0.0;
      for (var i = 0; i < r.targets.length || i < _live.length; i++) {
        final f = i < r.targets.length ? r.targets[i] : null, l = i < _live.length ? _live[i] : null;
        final d1 = f != null && l != null ? (f.firstMs - l.firstMs).abs() : null;
        final d2 = f?.secondMs != null && l?.secondMs != null ? (f!.secondMs! - l!.secondMs!).abs() : null;
        if (d1 != null && d1 > worst) worst = d1;
        if (d2 != null && d2 > worst) worst = d2;
        _write(
          'file target ${i + 1}: file ${_ms(f?.firstMs)} / ${_ms(f?.secondMs)} · live ${_ms(l?.firstMs)} / '
          '${_ms(l?.secondMs)} · diff ${_ms(d1)} / ${_ms(d2)}',
        );
      }
      _write('file against live: ${r.targets.length} and ${_live.length} targets, largest difference ${_ms(worst)} ms');
    } on FileAnalyzerFailure catch (e) {
      _write('file: could not be timed ($e)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final running = _session.isRunning;
    final d = _session.diagnostics;
    final body = BWFont.inter(BWTextSize.footnote).copyWith(color: bw.text);
    Widget gap() => const SizedBox(height: BWMetrics.s3);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(BWMetrics.gutter),
          children: [
            BWCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const BWSectionLabel('Timer check (gate A4)'),
                  gap(),
                  Text(running ? d.line : 'Audio in: not started', style: body),
                  gap(),
                  Text(
                    'Level: voice ${_session.voiceDb?.toStringAsFixed(0) ?? '-'} dB · peak '
                    '${_session.peakDb?.toStringAsFixed(0) ?? '-'} dB · lost samples ${d.lostSamples} · '
                    'behind at most ${d.maxLagMs.toStringAsFixed(1)} ms · targets $_targets',
                    style: body,
                  ),
                  if (_session.lastError != null) ...[gap(), Text(_session.lastError!, style: body)],
                  gap(),
                  BWPrimaryButton(
                    label: running ? 'Stop timer' : 'Start timer',
                    onPressed: () => unawaited(running ? _stop() : _start()),
                  ),
                  gap(),
                  BWSecondaryButton(label: 'Input: ${_input.label}', onPressed: running ? null : _nextInput),
                  gap(),
                  BWSecondaryButton(
                    label: 'Round audio: ${_record ? 'on' : 'off'}',
                    onPressed: running ? null : () => setState(() => _record = !_record),
                  ),
                  gap(),
                  BWSecondaryButton(
                    label: 'Start by: ${_beepStart ? 'beep' : 'call'}',
                    onPressed: () {
                      setState(() => _beepStart = !_beepStart);
                      if (running) _arm();
                    },
                  ),
                  gap(),
                  BWSecondaryButton(
                    label: 'Beep now (speaker)',
                    onPressed: () => unawaited(_timer.beep().then(_write)),
                  ),
                  gap(),
                  BWSecondaryButton(
                    label: 'Time the last recording',
                    onPressed: running ? null : () => unawaited(_timeRecording()),
                  ),
                  gap(),
                  BWSecondaryButton(
                    label: _stall ? 'Dead input: on (tap to end)' : 'Play a dead input (watchdog)',
                    onPressed: () {
                      setState(() => _stall = !_stall);
                      _timer.detector.debugStall(on: _stall);
                      _write('dead input ${_stall ? 'on' : 'off'}');
                    },
                  ),
                  gap(),
                  BWSecondaryButton(label: 'Refresh inputs', onPressed: () => unawaited(_session.refreshInputs())),
                ],
              ),
            ),
            gap(),
            BWCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const BWSectionLabel('Log'),
                  for (final line in _log)
                    Padding(
                      padding: const EdgeInsets.only(top: BWMetrics.s2),
                      child: Text(line, style: body),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
