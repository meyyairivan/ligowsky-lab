// LIGOWSKY A0 spike (throwaway; deleted in A4). One screen that shows what the capture path really delivers:
// input device, sample rate, channel count, input preset granted, lost samples, level, and the times the Dart
// detector measures. Plain Material on purpose: the design system starts in A1.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'capture/timing_isolate.dart';

void main() => runApp(const MaterialApp(title: 'LIGOWSKY spike', home: SpikeScreen()));

const _presetNames = {1: 'GENERIC', 5: 'CAMCORDER', 6: 'VOICE_RECOGNITION', 7: 'VOICE_COMMUNICATION', 9: 'UNPROCESSED', 10: 'VOICE_PERFORMANCE'};
const _formatNames = {1: 'u8', 2: 's16', 3: 's24', 4: 's32', 5: 'f32'};

class SpikeScreen extends StatefulWidget {
  const SpikeScreen({super.key});
  @override
  State<SpikeScreen> createState() => _SpikeScreenState();
}

class _SpikeScreenState extends State<SpikeScreen> {
  static const _channel = MethodChannel('ligowsky_spike/audio');

  Map<String, dynamic> _system = {};
  List<Map<String, dynamic>> _inputs = [];
  int _deviceId = 0; // 0 = system default
  bool _unprocessed = true;

  Isolate? _isolate;
  SendPort? _control;
  ReceivePort? _port;
  Map<String, dynamic>? _started;
  Map<String, dynamic>? _stats;
  String? _error;
  String _beepLine = '';
  final List<String> _events = [];
  IOSink? _log;
  String _logPath = '';
  int _targets = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _refresh() async {
    final r = Map<String, dynamic>.from(await _channel.invokeMethod('devices') as Map);
    setState(() {
      _system = r;
      _inputs = [for (final d in r['inputs'] as List) Map<String, dynamic>.from(d as Map)];
      if (_deviceId != 0 && !_inputs.any((d) => d['id'] == _deviceId)) _deviceId = 0;
    });
  }

  String _deviceLabel(int id) {
    for (final d in _inputs) {
      if (d['id'] == id) return '${d['name']} · ${d['typeName']} · id $id';
    }
    return id == 0 ? 'System default' : 'id $id';
  }

  void _write(String line) {
    final stamped = '${DateTime.now().toIso8601String()} $line';
    debugPrint('[cn_spike] $line'); // also in logcat: adb logcat -s flutter cn_capture cn_spike
    _log?.writeln(stamped);
    setState(() {
      _events.insert(0, line);
      if (_events.length > 200) _events.removeLast();
    });
  }

  Future<void> _start() async {
    if (_isolate != null) return;
    final ok = await _channel.invokeMethod('permission') as bool;
    if (!ok) {
      setState(() => _error = 'Microphone access is off. Open Settings > Apps > LIGOWSKY spike > Permissions and turn it on.');
      return;
    }
    await _refresh();
    final dir = await _channel.invokeMethod('filesDir') as String;
    _logPath = '$dir/capture-${DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first}.log';
    _log = File(_logPath).openWrite();
    setState(() {
      _error = null;
      _started = null;
      _stats = null;
      _targets = 0;
      _events.clear();
    });
    _write('phone ${_system['model']} · Android SDK ${_system['sdk']} · raw input supported: ${_system['unprocessedSupported']} · '
        'output rate ${_system['outputSampleRate']}');
    for (final d in _inputs) {
      _write('input id ${d['id']}: ${d['name']} · ${d['typeName']} · rates ${d['sampleRates']} · channels ${d['channelCounts']} · encodings ${d['encodings']}');
    }
    _write('asking for ${_deviceLabel(_deviceId)} · preset ${_unprocessed ? 'UNPROCESSED' : 'VOICE_RECOGNITION'}');

    final port = ReceivePort();
    _port = port;
    port.listen(_onMessage);
    _isolate = await Isolate.spawn(timingMain, TimingArgs(port.sendPort, _deviceId, _unprocessed), debugName: 'timing');
    setState(() {});
  }

  void _onMessage(dynamic message) {
    final m = Map<String, dynamic>.from(message as Map);
    switch (m['type']) {
      case 'control':
        _control = m['port'] as SendPort;
      case 'started':
        _started = m;
        _write('started: stream device ${_deviceLabel(m['streamDevice'] as int)} · ${m['rate']} Hz (device ${m['internalRate']} Hz, '
            'miniaudio resampler ${m['resampler'] == 1 ? 'ON' : 'off'}) · ${m['channels']} ch · format ${_formatNames[m['internalFormat']] ?? m['internalFormat']} · '
            'preset granted ${_presetNames[m['grantedPreset']] ?? m['grantedPreset']} (asked ${_presetNames[m['requestedPreset']]}) · burst ${m['burst']}');
      case 'error':
        _write('error: ${m['message']}');
        setState(() => _error = m['message'] as String);
        _cleanup();
      case 'stats':
        setState(() => _stats = m);
      case 'first':
        _write('1st shot ${(m['ms'] as double).toStringAsFixed(1)} ms');
      case 'target':
        _targets += 1;
        final second = m['second'] as double?;
        final db = m['callDb'] as double?;
        _write('target $_targets: first ${(m['first'] as double).toStringAsFixed(3)} ms · second ${second?.toStringAsFixed(3) ?? 'none'} ms · '
            'call ${db?.toStringAsFixed(1) ?? '-'} dB');
      case 'reject':
        _write('rejected: ${m['reason']}');
      case 'log':
        _write(m['line'] as String);
      case 'stopped':
        _cleanup();
    }
  }

  void _stop() {
    final s = _stats;
    if (s != null && _isolate != null) {
      _write('stopped after ${(s['seconds'] as double).toStringAsFixed(1)} s: frames ${s['frames']} processed ${s['processed']} lost ${s['lost']} '
          'xruns ${s['xruns']} lag max ${(s['maxLagMs'] as double).toStringAsFixed(1)} ms poll gap max ${(s['maxGapMs'] as double).toStringAsFixed(1)} ms');
    }
    _control?.send('stop');
    if (_control == null) _cleanup();
  }

  void _cleanup() {
    _isolate?.kill(priority: Isolate.beforeNextEvent);
    _isolate = null;
    _control = null;
    _port?.close();
    _port = null;
    _log?.close();
    _log = null;
    if (mounted) setState(() {});
  }

  Future<void> _beep() async {
    final r = Map<String, dynamic>.from(await _channel.invokeMethod('beep') as Map);
    _write(r['line'] as String);
    setState(() => _beepLine = r['line'] as String);
  }

  Widget _row(String label, String value, {bool bad = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 132, child: Text(label, style: const TextStyle(color: Colors.black54))),
          Expanded(child: Text(value, style: TextStyle(fontWeight: FontWeight.w600, color: bad ? Colors.red.shade800 : Colors.black))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final running = _isolate != null;
    final st = _started, s = _stats;
    final lost = (s?['lost'] as int?) ?? 0;
    final lag = (s?['maxLagMs'] as double?) ?? 0;
    final voice = s?['voiceDb'] as double?, peak = s?['peakDb'] as double?;
    return Scaffold(
      appBar: AppBar(title: const Text('LIGOWSKY audio spike (A0)')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          DropdownButtonFormField<int>(
            initialValue: _deviceId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Input (chosen by device id)'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('System default')),
              for (final d in _inputs) DropdownMenuItem(value: d['id'] as int, child: Text(_deviceLabel(d['id'] as int), overflow: TextOverflow.ellipsis)),
            ],
            onChanged: running ? null : (v) => setState(() => _deviceId = v ?? 0),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Unprocessed input preset'),
            subtitle: Text('Phone reports raw input supported: ${_system['unprocessedSupported'] ?? '?'}'),
            value: _unprocessed,
            onChanged: running ? null : (v) => setState(() => _unprocessed = v),
          ),
          Wrap(spacing: 12, children: [
            FilledButton(onPressed: running ? _stop : _start, child: Text(running ? 'Stop' : 'Start')),
            OutlinedButton(onPressed: running ? null : _refresh, child: const Text('Refresh inputs')),
            OutlinedButton(onPressed: _beep, child: const Text('Beep (speaker)')),
          ]),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Colors.red.shade800))),
          if (_beepLine.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_beepLine)),
          const Divider(height: 28),
          _row('Phone', '${_system['model'] ?? '?'} · SDK ${_system['sdk'] ?? '?'}'),
          _row('Input device', st == null ? '-' : _deviceLabel((s?['streamDevice'] ?? st['streamDevice']) as int)),
          _row('Sample rate', st == null ? '-' : '${st['rate']} Hz · device ${st['internalRate']} Hz · resampler ${st['resampler'] == 1 ? 'ON' : 'off'}',
              bad: st != null && (st['rate'] != 48000 || st['resampler'] == 1)),
          _row('Channels', st == null ? '-' : '${st['channels']} · using channel ${s?['activeChannel'] ?? 1} · ${_formatNames[st['internalFormat']] ?? '?'}'),
          _row('Preset granted', st == null ? '-' : '${_presetNames[st['grantedPreset']] ?? 'unknown (${st['grantedPreset']})'} · asked ${_presetNames[st['requestedPreset']]}',
              bad: st != null && st['grantedPreset'] != st['requestedPreset']),
          _row('Lost samples', s == null ? '-' : '$lost · xruns ${s['xruns']}', bad: lost > 0),
          _row('Isolate behind', s == null ? '-' : 'max ${lag.toStringAsFixed(1)} ms · poll gap max ${(s['maxGapMs'] as double).toStringAsFixed(1)} ms', bad: lag > 100),
          _row('Running', s == null ? '-' : '${(s['seconds'] as double).toStringAsFixed(0)} s · ${s['frames']} frames in · ${s['processed']} timed'),
          _row('Level', 'voice ${voice?.toStringAsFixed(0) ?? '-'} dB · peak ${peak?.toStringAsFixed(0) ?? '-'} dB'),
          LinearProgressIndicator(value: peak == null ? 0 : ((peak - 40) / 80).clamp(0.0, 1.0), minHeight: 8),
          if (_logPath.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText('Log: $_logPath', style: const TextStyle(fontSize: 12))),
          const Divider(height: 28),
          for (final e in _events) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: SelectableText(e, style: const TextStyle(fontSize: 13))),
        ]),
      ),
    );
  }
}
