// The shot gate and the gate from target 1 in the Record model. Not in the Swift app yet: no Swift twin.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/record_model.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';

import 'support/scripted_timer.dart';

/// Times three targets of the athlete: calls at 104, 101, 106 dB, shots at 118, 117, 119 dB.
Future<void> threeTargets(RecordModel m, ScriptedTimer timer) async {
  for (final (call, shot) in [(104.0, 118.0), (101.0, 117.0), (106.0, 119.0)]) {
    timer.send(TimerFirstShot(600, shotDb: shot));
    timer.target(600, callDb: call);
    await m.record(direction: Direction.right, result: TargetResult.hitFirst);
  }
}

void main() {
  test('the shot gate learns the athlete\'s shot and drops a quieter one', () async {
    final (m, timer) = await recording();
    expect(m.shotGateStatus, 'Shot gate starts after 3 timed targets.');
    await threeTargets(m, timer);
    expect(m.shotGateStatus, 'Shot gate: 108 dB.'); // median 118 − 10
    expect(m.flow.phase, TimingPhase.armed);
    timer.commands.clear();

    // the next shooter: call loud enough to pass, gun further away
    timer.send(const TimerFirstShot(640, shotDb: 101));
    expect(m.rejected[RejectReason.quietShot], 1);
    expect(RejectReason.quietShot.text, 'Shot below gate (next shooter)');
    expect(timer.commands, ['arm'], reason: 'armed again, so the detector forgets the neighbour\'s target');
    expect(m.flow.phase, TimingPhase.armed);
    // shown less the timing offset: 0.600 − 0.149 (ADR-026)
    expect(m.readout?.first, closeTo(0.451, 1e-9), reason: 'the readout keeps the athlete\'s last time');
    timer.target(640, callDb: 100); // should the target still arrive, it is dropped
    expect(m.round.firstShot[3], isNull);
    expect(m.session.index, 3);

    // the athlete
    timer.send(const TimerFirstShot(580, shotDb: 118));
    timer.target(580, callDb: 104);
    expect(m.round.firstShot[3], 0.58);
    expect(m.rejected[RejectReason.quietShot], 1);
  });

  test('tap arming is armed once more after a dropped shot', () async {
    final (m, timer) = await recording(change: (s) => s.timing.arming = Arming.tap);
    for (final shot in [118.0, 117.0, 119.0]) {
      m.armTapped();
      timer.send(TimerFirstShot(600, shotDb: shot));
      timer.target(600, callDb: 104);
      await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    }
    m.armTapped();
    timer.commands.clear();
    timer.send(const TimerFirstShot(640, shotDb: 101));
    expect(timer.commands, ['arm-once']);
  });

  test('no shot gate with the switch off, a beep start, or shots without a level', () async {
    final (m, timer) = await recording(change: (s) => s.timer.shotGate = false);
    await threeTargets(m, timer);
    expect(m.shotGateStatus, 'Shot gate off.');
    timer.send(const TimerFirstShot(640, shotDb: 101));
    timer.target(640, callDb: 104);
    expect(m.round.firstShot[3], 0.64);
    expect(m.rejected[RejectReason.quietShot], isNull);

    // a beep start left in older settings is ignored: the shot gate stays on (ADR-036)
    final (b, _) = await recording(change: (s) => s.timing.startSignal = StartSignal.beep);
    expect(b.shotGateStatus, isNot('Shot gate off.'));

    final (n, t) = await recording();
    for (var i = 0; i < 4; i++) {
      t.send(const TimerFirstShot(600));
      t.target(600, callDb: 104);
      await n.record(direction: Direction.right, result: TargetResult.hitFirst);
    }
    expect(n.round.firstShot[3], 0.6);
    expect(n.shotGateStatus, 'Shot gate starts after 3 timed targets.');
  });

  test('both gates work from target 1 of the next round on the same microphone', () async {
    final (m, timer, store) = await makeModel();
    await fillSetup(m);
    await m.start();
    await m.startTimer(input: AudioInput.systemDefault);
    expect(timer.settings.gateDb, isNull);
    await threeTargets(m, timer);
    expect(jsonDecode(store.string(AppState.gateMemoryKey)!), {
      'mic': 'External microphone',
      'callDb': 104.0,
      'shotDb': 118.0,
    });

    await m.newRound();
    await fillSetup(m);
    await m.start();
    expect(timer.settings.gateDb, 95); // 104 − 6 − 3
    expect(m.gateStatus, 'Call gate: 95 dB (from your last round, until 3 targets are timed).');
    expect(m.shotGateStatus, 'Shot gate: 105 dB.'); // 118 − 10 − 3
    timer.send(const TimerFirstShot(640, shotDb: 101));
    expect(m.rejected[RejectReason.quietShot], 1);

    // a new launch reads it back
    final (again, timer2, _) = await makeModel(defaults: store, repo: InMemoryRoundRepository());
    expect(timer2.settings.gateDb, 95);
    expect(again.shotGateStatus, 'Shot gate: 105 dB.');

    // another microphone starts again
    timer2.route = const AudioRoute(id: 'mic', label: 'Phone microphone', isExternal: false);
    again.apply(again.settings);
    expect(timer2.settings.gateDb, isNull);
    expect(again.shotGateStatus, 'Shot gate starts after 3 timed targets.');
  });

  test('Erase all data forgets the remembered levels', () async {
    final (m, timer, store) = await makeModel();
    await fillSetup(m);
    await m.start();
    await m.startTimer(input: AudioInput.systemDefault);
    await threeTargets(m, timer);
    expect(store.string(AppState.gateMemoryKey), isNotNull);
    await m.reset();
    expect(store.string(AppState.gateMemoryKey), isNull);
    expect(timer.settings.gateDb, isNull);
  });
}
