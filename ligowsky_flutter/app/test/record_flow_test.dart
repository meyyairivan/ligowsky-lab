// Twin of Packages/TrapApp/Tests/TrapAppTests/RecordFlowTests.swift: the same fourteen tests under the same names
// (test/gate_test.dart checks the names against the Swift file).

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';

import 'support/scripted_timer.dart';

void main() {
  // Owner's decision, 21 Dec 2026: Settings has no "New rounds" card; a new round starts like the one before it.
  test('testANewRoundTakesTheSchemeAndTypeOfTheRoundBeforeIt', () async {
    final (m, _, _) = await makeModel();
    expect(m.round.scheme, Schemes.defaultScheme); // no round yet
    expect(m.round.type, 'Training');
    await m.newRound();
    await m.updateSetup((r) {
      r.scheme = 7;
      r.type = 'Competition';
    });
    await m.newRound();
    expect(m.round.scheme, 7);
    expect(m.round.type, 'Competition');
  });

  test('testStartNeedsTheRangeData', () async {
    final (m, _, _) = await makeModel();
    await m.start();
    expect(m.session.phase, RoundPhase.setup);
    expect(m.error?.message, 'Enter Range, Field before you start.');
    await fillSetup(m);
    await m.start();
    expect(m.session.phase, RoundPhase.recording);
    expect(m.error, isNull);
    expect(m.round.sessionId, endsWith('-MT'));
  });

  test('testResultWaitsForTheDirection', () async {
    final (m, _, _) = await makeModel();
    await fillSetup(m);
    await m.start();
    expect(m.canEnterResult, isFalse);
    await m.record(result: TargetResult.hitFirst);
    expect(m.round.results[0], isNull);
    expect(m.session.index, 0);
    expect(m.showsDirectionHint, isTrue);
    expect(m.directionHintTicket, 1);
    expect(m.message, isNull); // the tip, not the message line under the buttons
    await m.record(direction: Direction.right);
    expect(m.canEnterResult, isTrue);
    expect(m.showsDirectionHint, isFalse);
    await m.record(result: TargetResult.hitFirst);
    expect(m.round.results[0], TargetResult.hitFirst);
    expect(m.session.index, 1);
    expect(m.canEnterResult, isFalse);
  });

  // 7.0.7 auto call gate: after 3 timed targets the detector gets the median call of the athlete minus 6 dB, so the
  // quieter call of the next shooter is rejected; it follows undo and is off with a beep start.
  test('testAutoCallGateLearnsTheAthletesCall', () async {
    final (m, timer) = await recording();
    expect(timer.settings.gateDb, isNull);
    expect(m.gateStatus, 'Call gate starts after 3 timed targets.');
    for (final db in [104.0, 101.0, 106.0]) {
      timer.send(const TimerFirstShot(600));
      timer.target(600, callDb: db);
      await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    }
    expect(timer.settings.gateDb, 98); // median 104 − 6
    expect(m.gateStatus, 'Call gate: 98 dB (athlete call 104 dB).');

    timer.send(const TimerRejected(RejectReason.quietCall));
    expect(m.rejected[RejectReason.quietCall], 1);
    expect(RejectReason.quietCall.text, 'Call below gate (next shooter)');

    await m.undo(); // the entry,
    await m.undo(); // then the time of target 3
    expect(m.round.callLevel[2], isNull);
    // Not in the Swift test: the level learned above is remembered (GateMemory), so under 3 call levels the gate
    // no longer drops away; it runs 3 dB wider on the remembered 104 dB.
    expect(timer.settings.gateDb, 95, reason: 'back under 3 call levels: the remembered call, 104 − 6 − 3');

    // a beep start left in older settings changes nothing: there is no beep start (ADR-036)
    final before = m.gateStatus;
    m.apply(m.settings.copy()..timing.startSignal = StartSignal.beep);
    expect(timer.settings.gateDb, 95);
    expect(m.gateStatus, before);
  });

  test('testRangeFlowTimesEntersAndArmsTheNextTarget', () async {
    final (m, timer) = await recording();
    expect(m.flow.phase, TimingPhase.armed);
    expect(m.flow.status, 'Target 1 · Station 1. Listening for the call.');
    expect(timer.commands.last, 'arm');

    timer.send(const TimerFirstShot(612.7));
    expect(m.flow.phase, TimingPhase.timing);
    timer.target(612.7, secondMs: 1034.0, callDb: 91.24);
    expect(m.round.firstShot[0], 0.613);
    expect(m.round.secondShot[0], 1.034);
    expect(m.round.callLevel[0], 91.2);
    expect(m.round.timerMic[0], 'External microphone', reason: "saved without the maker's name");
    expect(m.flow.phase, TimingPhase.entry);
    expect(timer.commands.last, 'disarm');

    // a shot while the result is being entered is not counted
    timer.target(480);
    expect(m.round.firstShot[0], 0.613);
    expect(m.round.firstShot[1], isNull);
    expect(m.flow.phase, TimingPhase.entry);

    await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    expect(m.session.index, 1);
    expect(m.flow.phase, TimingPhase.armed);
    expect(m.flow.status, 'Target 2 · Station 2. Listening for the call.');
    expect(timer.commands.last, 'arm');
  });

  test('testNoTargetSkipRetimeAndUndo', () async {
    final (m, timer) = await recording();
    timer.target(700, callDb: 88);
    expect(m.round.firstShot[0], 0.7);

    await m.noTarget();
    expect(m.round.firstShot[0], isNull, reason: 'NO TARGET clears the target');
    expect(m.round.noTarget[0], 1);
    expect(m.flow.phase, TimingPhase.armed, reason: 're-armed for the same target');
    expect(m.flow.status, startsWith('No target. Target 1 stays at station 1. Timer reset.'));
    await m.undo();
    expect(m.round.firstShot[0], 0.7, reason: 'undo puts the time back');
    expect(m.round.noTarget[0], 0);

    await m.record(direction: Direction.left, result: TargetResult.lost); // target 1 done, on to target 2
    m.skip();
    expect(m.session.skipped, contains(1));
    expect(m.flow.phase, TimingPhase.entry);
    expect(timer.commands.last, 'disarm');
    await m.record(direction: Direction.straight, result: TargetResult.hitSecond);
    expect(m.session.index, 2);

    m.select(0);
    expect(m.flow.phase, TimingPhase.review);
    // the range moves on: past the 400 ms NO TARGET guard
    m.clock = () => DateTime.now().add(const Duration(seconds: 1));
    await m.retime();
    expect(m.round.firstShot[0], isNull);
    expect(m.flow.phase, TimingPhase.armed, reason: 'a complete target can be timed again');
    timer.target(655.4);
    expect(m.round.firstShot[0], 0.655);
    expect(m.round.results[0], TargetResult.lost, reason: 're-timing keeps the result');
  });

  test('testEventsRightAfterNoTargetAreDropped', () async {
    final (m, timer) = await recording();
    await m.noTarget();
    timer.target(640);
    expect(m.round.firstShot[0], isNull, reason: 'within 400 ms the shot belongs to the cleared clay');
    m.clock = () => DateTime.now().add(const Duration(seconds: 1));
    timer.target(640);
    expect(m.round.firstShot[0], 0.64);
  });

  test('testTapArmingAndBeep', () async {
    final (m, timer, _) = await makeModel();
    final s = m.settings.copy()..timing.arming = Arming.tap;
    m.apply(s);
    await fillSetup(m);
    await m.start();
    await m.startTimer(input: AudioInput.systemDefault);
    expect(m.flow.phase, TimingPhase.idle);
    expect(timer.commands.last, 'disarm');
    m.armTapped();
    expect(timer.commands.last, 'arm-once');
    m.apply(s.copy()..timing.startSignal = StartSignal.beep); // from older settings: ignored (ADR-036)
    m.armTapped();
    expect(timer.commands.last, 'arm-once');
    expect(timer.commands, isNot(contains('beep')));
  });

  // ADR-030: "12 Seconds" is the default, the timer listens for 12 s after the tap, and a round is shot with one
  // tap per target.
  test('testTwelveSecondsIsTheDefaultAndListensForTwelveSeconds', () async {
    expect(AppSettings().timing.arming, Arming.tap);
    expect(TimingPreferences.listenWindow, const Duration(seconds: 12));
    final (m, timer, _) = await makeModel(change: (s) => s.timing.arming = AppSettings().timing.arming);
    addTearDown(m.dispose);
    final t0 = DateTime.utc(2026, 12, 9, 9);
    m.clock = () => t0;
    await fillSetup(m);
    await m.start();
    await m.startTimer(input: AudioInput.systemDefault);
    expect(m.flow.phase, TimingPhase.idle, reason: 'Start timer does not listen yet');
    expect(timer.commands.last, 'disarm');

    // tap, nothing heard: after 11.9 s still listening, after 12 s back to the button
    m.armTapped();
    expect(m.flow.phase, TimingPhase.armed);
    expect(timer.commands.last, 'arm-once');
    expect(m.flow.listenUntil, t0.add(const Duration(seconds: 12)));
    m.clock = () => t0.add(const Duration(milliseconds: 11900));
    m.listenWindowElapsed();
    expect(m.flow.phase, TimingPhase.armed, reason: '11.9 s: still listening');
    m.clock = () => t0.add(const Duration(seconds: 12));
    m.listenWindowElapsed();
    expect(m.flow.phase, TimingPhase.idle, reason: '12 s without a shot: stop listening');
    expect(timer.commands.last, 'disarm');
    expect(m.flow.listenUntil, isNull);
    expect(m.message, 'No shot in 12 s. Tap 12 Seconds again.');
    expect(m.round.firstShot[0], isNull);

    // tap again, 1st shot at 5 s: the window no longer applies while the target is timed
    final t1 = t0.add(const Duration(seconds: 20));
    m.clock = () => t1;
    m.armTapped();
    expect(m.message, isNull);
    m.clock = () => t1.add(const Duration(seconds: 5));
    timer.send(const TimerFirstShot(590));
    expect(m.flow.phase, TimingPhase.timing);
    expect(m.flow.listenUntil, isNull);
    m.clock = () => t1.add(const Duration(seconds: 30));
    m.listenWindowElapsed();
    expect(m.flow.phase, TimingPhase.timing, reason: 'a target being timed is not cut off');
    timer.target(590);
    expect(m.round.firstShot[0], 0.59);
    expect(m.flow.phase, TimingPhase.entry);

    // direction and result: the next target waits for its own tap
    await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    expect(m.session.index, 1);
    expect(m.flow.phase, TimingPhase.idle);
    expect(timer.commands.last, 'disarm');
  });

  // ADR-030: with the timer off, "12 Seconds" starts it and listens at once; no visit to the Timer screen.
  test('testTwelveSecondsStartsTheTimerByItself', () async {
    final (m, timer, _) = await makeModel(change: (s) => s.timing.arming = Arming.tap);
    addTearDown(m.dispose);
    expect(m.showsTwelveSeconds, isFalse, reason: 'not before the round is started');
    await fillSetup(m);
    await m.start();
    expect(timer.isRunning, isFalse);
    expect(m.showsTwelveSeconds, isTrue, reason: 'timer off, target 1 can take a time');

    m.armTapped();
    await pumpEventQueue();
    expect(timer.isRunning, isTrue, reason: 'the tap started the timer');
    expect(m.flow.phase, TimingPhase.armed, reason: 'and it listens at once');
    expect(timer.commands.last, 'arm-once');
    expect(m.flow.listenUntil, isNotNull);
    expect(m.showsTwelveSeconds, isFalse);

    // the next target: the timer is running, the tap only arms
    timer.target(590);
    await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    expect(m.flow.phase, TimingPhase.idle);
    expect(m.showsTwelveSeconds, isTrue);

    // stopped (as after the background): the button is still there and starts it again
    await m.stopTimer();
    expect(m.flow.phase, TimingPhase.off);
    expect(m.showsTwelveSeconds, isTrue);
    m.armTapped();
    await pumpEventQueue();
    expect(timer.isRunning, isTrue);
    expect(m.flow.phase, TimingPhase.armed);

    // Start timer on the Timer screen does not listen by itself
    await m.stopTimer();
    await m.startTimer(input: AudioInput.systemDefault);
    expect(m.flow.phase, TimingPhase.idle);

    // Automatic arming: no "12 Seconds" while the timer is off
    final (a, _, _) = await makeModel();
    await fillSetup(a);
    await a.start();
    expect(a.showsTwelveSeconds, isFalse);
  });

  // ADR-031: a target armed with a tap keeps the time from the tap to the call, for the 12 Seconds report.
  test('testTwelveSecondsSavesTheTapToCallTime', () async {
    final (m, timer, _) = await makeModel(change: (s) => s.timing.arming = Arming.tap);
    addTearDown(m.dispose);
    final t0 = DateTime.utc(2026, 12, 9, 10);
    m.clock = () => t0;
    await fillSetup(m);
    await m.start();
    m.armTapped(); // the tap, at t0
    await pumpEventQueue();
    m.clock = () => t0.add(const Duration(milliseconds: 5234)); // the 1st shot is heard 5.234 s later,
    timer.send(const TimerFirstShot(612)); // 0.612 s after the call
    timer.target(612, callDb: 91);
    expect(m.round.firstShot[0], 0.612);
    expect(m.round.readyTime[0], 4.62, reason: '5.234 − 0.612, to two decimals');
    await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    expect(TwelveSeconds.report([m.round]).targets, 1);

    // Re-time clears it; the new tap gives a new time
    m.select(0);
    await pumpEventQueue();
    await m.retime();
    expect(m.round.readyTime[0], isNull);
    m.clock = () => t0.add(const Duration(seconds: 8)); // Re-time was the tap, 5.234 s after t0
    timer.send(const TimerFirstShot(600));
    timer.target(600);
    expect(m.round.readyTime[0], closeTo(2.17, 1e-9));

    // Automatic arming has no such time
    final (a, aTimer) = await recording();
    aTimer.send(const TimerFirstShot(612));
    aTimer.target(612);
    expect(a.round.firstShot[0], 0.612);
    expect(a.round.readyTime[0], isNull);
  });

  // Automatic arming has no time limit, also for Re-time.
  test('testAutomaticArmingHasNoWindow', () async {
    final (m, timer) = await recording();
    expect(m.flow.phase, TimingPhase.armed);
    expect(m.flow.listenUntil, isNull);
    m.clock = () => DateTime.now().add(const Duration(seconds: 60));
    m.listenWindowElapsed();
    expect(m.flow.phase, TimingPhase.armed);
    expect(timer.commands.last, 'arm');
  });

  test('testKillAndResumeReopensTheRound', () async {
    final repo = InMemoryRoundRepository();
    final (m, timer, d) = await makeModel(repo: repo);
    await fillSetup(m);
    await m.start();
    await m.startTimer(input: AudioInput.systemDefault);
    timer.target(590);
    await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    final id = m.round.id;

    final (again, _, _) = await makeModel(repo: repo, defaults: d);
    expect(again.round.id, id);
    expect(again.round.firstShot[0], 0.59);
    expect(again.round.results[0], TargetResult.hitFirst);
    expect(again.session.index, 1);
    expect(again.session.phase, RoundPhase.recording);
  });

  test('testBackgroundStopsTheTimerAndKeepsTheRound', () async {
    final (m, timer) = await recording();
    await m.enteredBackground();
    expect(timer.isRunning, isFalse);
    expect(m.stoppedInBackground, isTrue);
    expect(m.flow.phase, TimingPhase.off);
    expect((await m.repository.fetch(m.round.id))?.place, 'Al Ain');
  });
}
