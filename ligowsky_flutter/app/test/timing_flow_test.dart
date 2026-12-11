// Dart-only tests of the range flow (Swift has no TimingFlow test file of its own; its flow is tested through
// RecordFlowTests, whose twins are in record_flow_test.dart). The groups are named after the gate rows of phase A5
// they are the proof of.

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';

import 'support/scripted_timer.dart';

/// A direction the station of the target on screen can still take, in the order R, R, S, L, L.
Direction openDirection(Round r, int i) =>
    [Direction.right, Direction.straight, Direction.left].firstWhere((d) => !r.isFull(i, d));

/// The 7.0.7 page's clock: times from the call, no release delay. These tests check the range flow against the
/// page; the release-time display (ADR-026) has its own test at the end.
void _page(AppSettings s) => s.breakDistance.releaseDelayMs = 0;

void main() {
  group('gate A5 row 2: the range flow', () {
    test('call and shots, then direction and result, then the next target is armed at 0.000', () async {
      final (m, timer) = await recording(change: _page);
      for (var i = 0; i < Round.targetCount; i++) {
        expect(m.session.index, i);
        expect(m.flow.phase, TimingPhase.armed, reason: 'target ${i + 1} is armed');
        expect(m.flow.status, 'Target ${i + 1} · Station ${m.round.station(i)}. Listening for the call.');
        expect(timer.commands.last, 'arm');
        expect(m.readout, i == 0 ? isNull : isNotNull, reason: 'the last time stays up until the next call');

        timer.send(TimerFirstShot(600.0 + i));
        expect(m.flow.phase, TimingPhase.timing);
        expect(m.readout, (first: (600.0 + i) / 1000, second: null));
        timer.target(600.0 + i, secondMs: i.isEven ? 980.0 + i : null, callDb: 100);
        expect(m.flow.phase, TimingPhase.entry);
        expect(timer.commands.last, 'disarm', reason: 'the timer does not listen during the entry');
        expect(m.round.firstShot[i], (600 + i) / 1000);

        await m.record(direction: openDirection(m.round, i));
        expect(m.flow.phase, TimingPhase.entry, reason: 'a direction alone does not move on');
        await m.record(result: i % 5 == 4 ? TargetResult.lost : TargetResult.hitFirst);
      }
      expect(m.session.phase, RoundPhase.complete);
      expect(m.flow.phase, TimingPhase.done);
      expect(m.flow.status, 'All 25 targets recorded.');
      expect(timer.commands.last, 'disarm');
      expect(m.round.firstShot.every((t) => t != null), isTrue);
      expect(m.round.score, 20);
      expect(m.message, 'Round complete: 20 of 25.');
    });

    test('the readout goes back to 0.000 when the next target is armed by a new call', () async {
      final (m, timer) = await recording(change: _page);
      timer.send(const TimerFirstShot(612));
      timer.target(612, secondMs: 1034);
      expect(m.readout, (first: 0.612, second: 1.034));
      await m.record(direction: Direction.right, result: TargetResult.hitSecond);
      expect(m.flow.phase, TimingPhase.armed);
      // NO TARGET and Re-time clear the readout: the screen shows 0.000 again
      await m.noTarget();
      expect(m.readout, isNull);
    });

    test('shots while a result is being entered are ignored, however many', () async {
      final (m, timer) = await recording(change: _page);
      timer.target(612.7, secondMs: 1034, callDb: 91);
      final saved = m.round.copy();
      for (var k = 0; k < 5; k++) {
        timer.send(TimerFirstShot(400.0 + k));
        timer.target(400.0 + k, secondMs: 800);
      }
      expect(m.round.firstShot, saved.firstShot, reason: 'no time was written to any target');
      expect(m.round.secondShot, saved.secondShot);
      expect(m.round.callLevel, saved.callLevel);
      expect(m.session.undoStack.length, 1, reason: 'only the one timing can be undone');
      // the flow never armed for them: the detector was disarmed after the target, and stays so
      expect(timer.commands.where((c) => c.startsWith('arm')).length, 1);
    });

    test('a shot after direction but before the result is ignored too', () async {
      final (m, timer) = await recording(change: _page);
      timer.target(612);
      await m.record(direction: Direction.left);
      timer.target(455);
      expect(m.round.firstShot[0], 0.612);
      expect(m.round.firstShot[1], isNull);
      expect(m.flow.phase, TimingPhase.entry);
    });

    test('entering the target before its shots arrive: the time still goes to that target', () async {
      final (m, timer) = await recording(change: _page);
      timer.send(const TimerFirstShot(590));
      expect(m.flow.timingFor, 0);
      await m.record(direction: Direction.right, result: TargetResult.hitFirst); // the scorer is faster
      expect(m.session.index, 1);
      expect(m.flow.phase, TimingPhase.timing, reason: 'the result of target 1 arrives next');
      timer.target(590);
      expect(m.round.firstShot[0], 0.59);
      expect(m.round.firstShot[1], isNull);
      expect(m.flow.phase, TimingPhase.armed);
      expect(m.flow.status, 'Target 1: 0.590 s. Target 2 · Station 2. Listening for the call.');
    });

    test('before the round is started the timer waits and writes nothing', () async {
      final (m, timer, _) = await makeModel();
      await m.startTimer(input: AudioInput.systemDefault);
      expect(m.flow.phase, TimingPhase.wait);
      expect(m.flow.status, 'Start the round. Timing begins at the first call.');
      expect(timer.commands.last, 'disarm');
      timer.target(600);
      expect(m.round.firstShot[0], isNull);
      await fillSetup(m);
      await m.start();
      expect(m.flow.phase, TimingPhase.armed);
    });

    test('the times are rounded as the page rounds them', () {
      final flow = TimingFlow();
      final session = RoundSession(round: Round.create()..place = 'x')
        ..updateSetup((r) => r.field = 1)
        ..start();
      final (p, command) = flow.target(firstMs: 612.5, secondMs: 1034.49, callDb: 91.25, session: session);
      expect(p, const Placement(index: 0, firstShot: 0.613, secondShot: 1.034, callLevel: 91.3));
      expect(command, TimerCommand.disarm);
      final (q, _) = flow.target(firstMs: 600, secondMs: null, callDb: double.nan, session: session);
      expect(q?.callLevel, isNull, reason: 'a level that is not a number is no level');
    });

    test('a rebuilt capture is armed again, also between call and shot', () async {
      final (m, timer) = await recording(change: _page);
      const rebuilt = TimerRestarted(
        route: AudioRoute(id: 'mic', label: 'Phone microphone', isExternal: false),
        sampleRate: 48000,
        reason: 'hardware change',
      );
      final arms = timer.commands.where((c) => c == 'arm').length;
      timer.send(rebuilt);
      expect(timer.commands.where((c) => c == 'arm').length, arms + 1, reason: 'armed: arm again');
      expect(m.flow.phase, TimingPhase.armed);

      timer.send(const TimerFirstShot(600)); // the receiver is pulled out before the result
      expect(m.flow.phase, TimingPhase.timing);
      timer.send(rebuilt);
      expect(m.flow.phase, TimingPhase.armed, reason: 'the lost target is listened for again');
      expect(timer.commands.last, 'arm');
      expect(m.round.firstShot[0], isNull);

      timer.target(640);
      expect(m.flow.phase, TimingPhase.entry);
      final commands = timer.commands.length;
      timer.send(rebuilt);
      expect(timer.commands.length, commands, reason: 'during an entry the timer stays disarmed');
      expect(m.flow.phase, TimingPhase.entry);
    });

    test('an error from the timer stops the flow and is shown; the round is kept', () async {
      final (m, timer) = await recording(change: _page);
      timer.target(612);
      timer.send(const TimerError('The microphone could not start (a call or another app is using the audio).'));
      expect(m.flow.phase, TimingPhase.off);
      expect(m.error?.message, 'The microphone could not start (a call or another app is using the audio).');
      expect(m.round.firstShot[0], 0.612);
      await m.saved;
      expect((await m.repository.fetch(m.round.id))?.firstShot[0], 0.612);
    });
  });

  group('gate A5 row 3: Skip, Re-time, Undo and NO TARGET as in 7.0.7, named after the page', () {
    // The page: `x.skip[s] = true; ...; x.det.disarm(); x.phase = "entry";
    // say("Target n: no time. Enter direction and result.")`
    test('skip', () async {
      final (m, timer) = await recording(change: _page);
      m.skip();
      expect(m.session.skipped, {0});
      expect(m.flow.phase, TimingPhase.entry);
      expect(m.flow.status, 'Target 1: no time. Enter direction and result.');
      expect(timer.commands.last, 'disarm');
      expect(m.flow.slot(m.session), isNull, reason: 'a skipped target takes no time');
      timer.target(600);
      expect(m.round.firstShot[0], isNull, reason: 'a shot after Skip is not counted');

      m.skip(); // nothing to skip: the page returns at `if (s < 0) return`
      expect(m.session.undoStack.length, 1);

      await m.record(direction: Direction.right, result: TargetResult.hitFirst);
      expect(m.round.firstShot[0], isNull);
      expect(m.session.index, 1);
      expect(m.flow.phase, TimingPhase.armed, reason: 'the next target is armed');
      expect(m.flow.status, 'Target 2 · Station 2. Listening for the call.');
    });

    // The page: `delete x.skip[idx]; if (cur.t1[idx] != null) { clear t1, t2, call, tmic }; x.force = idx; after(true)`
    test('here', () async {
      final (m, timer) = await recording(change: _page);
      timer.target(700, secondMs: 1100, callDb: 88);
      await m.record(direction: Direction.left, result: TargetResult.lost);
      m.select(0);
      expect(m.flow.phase, TimingPhase.review);
      expect(m.flow.status, 'Target 1 is complete. Tap Time T1 to time it again, or go to an open target.');

      await m.retime();
      expect(m.round.firstShot[0], isNull);
      expect(m.round.secondShot[0], isNull);
      expect(m.round.callLevel[0], isNull);
      expect(m.round.timerMic[0], '');
      expect(m.round.directions[0], Direction.left, reason: 'direction and result stay');
      expect(m.round.results[0], TargetResult.lost);
      expect(m.flow.forced, 0);
      expect(m.flow.phase, TimingPhase.armed, reason: 'a complete target is timed again');
      expect(m.flow.status, 'Target 1 · Station 1. Listening for the call.');
      expect(m.readout, isNull);

      timer.target(655.4);
      expect(m.round.firstShot[0], 0.655);
      expect(m.flow.forced, isNull);
      expect(m.flow.phase, TimingPhase.review);
      expect(m.flow.status, 'Target 1: 0.655 s. Go to the next open target.');

      // a skipped target comes back into the queue
      m.select(1);
      m.skip();
      expect(m.session.skipped, {1});
      await m.retime();
      expect(m.session.skipped, isEmpty);
      expect(m.flow.phase, TimingPhase.armed);

      // with tap arming, Time T# is the tap: the page calls `after(true)`
      final (tap, tapTimer) = await recording(change: (s) => _page(s..timing.arming = Arming.tap));
      expect(tap.flow.phase, TimingPhase.idle);
      await tap.retime();
      expect(tap.flow.phase, TimingPhase.armed);
      expect(tapTimer.commands.last, 'arm-once');
    });

    // The page: pops the last step. "t": clears the time, "Time removed from target n."; "s": back in the queue;
    // "nt": the snapshot back, "No target undone. Target n is back as it was."; empty: "Nothing to undo."
    test('undo', () async {
      final (m, timer) = await recording(change: _page);
      await m.undo();
      expect(m.error?.message, 'Nothing to undo.');

      timer.target(700, callDb: 88);
      await m.undo();
      expect(m.error, isNull);
      expect(m.message, 'Time removed from target 1.');
      expect(m.round.firstShot[0], isNull);
      expect(m.round.callLevel[0], isNull);
      expect(m.flow.phase, TimingPhase.armed, reason: 'the target takes a time again');

      m.skip();
      await m.undo();
      expect(m.message, 'Target 1 is back in the timing queue.');
      expect(m.session.skipped, isEmpty);
      expect(m.flow.phase, TimingPhase.armed);

      timer.target(640);
      await m.record(direction: Direction.right, result: TargetResult.hitFirst);
      expect(m.session.index, 1);
      await m.undo();
      expect(m.message, 'Target 1 is back as it was.');
      expect(m.session.index, 0, reason: 'undo of an entry goes back to its target');
      expect(m.round.directions[0], isNull);
      expect(m.round.results[0], isNull);
      expect(m.round.firstShot[0], 0.64, reason: 'the time is its own step');
      expect(m.flow.phase, TimingPhase.entry);

      // undo is saved like any entry
      await m.saved;
      final stored = await m.repository.fetch(m.round.id);
      expect(stored?.results[0], isNull);
      expect(stored?.firstShot[0], 0.64);
    });

    // The page: the target keeps its number and station; direction, result and times clear; `nt[i]` counts the
    // press; the detector is dropped and re-armed for the same target; events within 400 ms are dropped;
    // "No target. Target n stays at station s. Timer reset. …"
    test('noTarget', () async {
      final (m, timer) = await recording(startStation: 3, change: _page);
      timer.target(700, secondMs: 1090, callDb: 88);
      await m.record(direction: Direction.right);
      await m.noTarget();
      expect(m.session.index, 0, reason: 'the target keeps its number');
      expect(m.round.station(0), 3, reason: 'and its station');
      expect(m.round.directions[0], isNull);
      expect(m.round.results[0], isNull);
      expect(m.round.firstShot[0], isNull);
      expect(m.round.secondShot[0], isNull);
      expect(m.round.callLevel[0], isNull);
      expect(m.round.timerMic[0], '');
      expect(m.round.noTarget[0], 1);
      expect(m.readout, isNull);
      expect(m.flow.phase, TimingPhase.armed);
      expect(
        m.message,
        'No target. Target 1 stays at station 3. Timer reset. Target 1 · Station 3. Listening for the call.',
      );
      expect(timer.commands.last, 'arm');

      timer.send(const TimerFirstShot(640));
      timer.target(640);
      expect(m.round.firstShot[0], isNull, reason: 'within 400 ms the events belong to the cleared clay');
      expect(m.flow.phase, TimingPhase.armed);

      await m.noTarget();
      expect(m.round.noTarget[0], 2, reason: 'each press is counted');
      await m.undo();
      expect(m.round.noTarget[0], 1);
      await m.undo();
      expect(m.message, 'No target undone. Target 1 is back as it was.');
      expect(m.round.noTarget[0], 0);
      expect(m.round.directions[0], Direction.right);
      expect(m.round.firstShot[0], 0.7);
      expect(m.round.secondShot[0], 1.09);
      expect(m.round.callLevel[0], 88);
      expect(m.round.timerMic[0], 'DJI MIC MINI');

      // with the timer off the line says what to do instead
      final (off, _, _) = await makeModel();
      await fillSetup(off);
      await off.start();
      await off.noTarget();
      expect(off.message, 'No target. Target 1 stays at station 1. Record it when the clay is thrown.');

      // on a complete round NO TARGET reopens it
      final (full, fullTimer) = await recording(change: _page);
      for (var i = 0; i < Round.targetCount; i++) {
        fullTimer.target(600);
        await full.record(direction: openDirection(full.round, i), result: TargetResult.hitFirst);
      }
      expect(full.session.phase, RoundPhase.complete);
      full.select(24);
      full.clock = () => DateTime.now().add(const Duration(seconds: 1));
      await full.noTarget();
      expect(full.session.phase, RoundPhase.recording);
      expect(full.round.recorded, 24);
      expect(full.flow.phase, TimingPhase.armed);
    });
  });

  group('gate A5 row 4: station order and the 2 right, 1 straight, 2 left of each station', () {
    test('the round runs 3-4-5-1-2 from station 3, and in that order from any start station', () async {
      for (var start = 1; start <= Round.stationCount; start++) {
        final (m, timer) = await recording(startStation: start, change: _page);
        final seen = <int>[];
        for (var i = 0; i < Round.targetCount; i++) {
          final station = m.round.station(i);
          seen.add(station);
          expect(m.flow.status, 'Target ${i + 1} · Station $station. Listening for the call.');
          timer.target(600);
          await m.record(direction: openDirection(m.round, i), result: TargetResult.hitFirst);
        }
        final order = [for (var k = 0; k < Round.stationCount; k++) (start - 1 + k) % Round.stationCount + 1];
        expect(seen, [for (var lap = 0; lap < 5; lap++) ...order], reason: 'start station $start');
        if (start == 3) expect(seen.take(5), [3, 4, 5, 1, 2]);
        expect(m.session.phase, RoundPhase.complete);
        for (var s = 0; s < Round.stationCount; s++) {
          final c = m.round.stationCounts(s);
          expect([c.right, c.straight, c.left], [2, 1, 2], reason: 'start $start, station ${s + 1}');
        }
      }
    });

    test('a third right, a second straight or a third left at a station is refused and changes nothing', () async {
      for (final (direction, quota) in [(Direction.right, 2), (Direction.straight, 1), (Direction.left, 2)]) {
        final (m, _) = await recording(startStation: 3, change: _page);
        // targets 1, 6, 11, ... are all at station 3
        for (var k = 0; k < quota; k++) {
          m.select(k * Round.stationCount);
          await m.record(direction: direction, result: TargetResult.hitFirst);
          expect(m.error, isNull);
        }
        m.select(quota * Round.stationCount);
        final before = m.round.copy();
        final undo = m.session.undoStack.length;
        await m.record(direction: direction);
        expect(
          m.error?.message,
          'Wrong entry. Station 3 already has $quota ${direction.displayName.toLowerCase()}. '
          'Each station gets 2 right, 1 straight and 2 left.',
        );
        expect(m.error?.recovery, 'Check the arrow on your scorecard, or fix an earlier target at this station.');
        expect(m.round, before, reason: 'nothing was written');
        expect(m.session.undoStack.length, undo);
        expect(m.session.index, quota * Round.stationCount);
        expect(m.round.directionOdds(m.session.index)[direction], 0, reason: 'the button is greyed out');
        // the same direction at the next station is fine
        m.select(quota * Round.stationCount + 1);
        await m.record(direction: direction);
        expect(m.error, isNull);
      }
    });

    test('a start station changed afterwards relabels the stations and keeps the rule', () async {
      final (m, _) = await recording(change: _page);
      await m.record(direction: Direction.right, result: TargetResult.hitFirst);
      m.select(5);
      await m.record(direction: Direction.right, result: TargetResult.hitFirst);
      await m.updateSetup((r) => r.startStation = 4);
      expect(m.round.station(0), 4);
      expect(m.round.station(5), 4);
      m.select(10);
      await m.record(direction: Direction.right);
      expect(m.error?.message, startsWith('Wrong entry. Station 4 already has 2 right.'));
    });
  });

  group('ADR-026: times are shown from clay release', () {
    test(
      'with the 150 ms default the readout and the status line show release times; the round keeps call times',
      () async {
        final (m, timer) = await recording();
        timer.send(const TimerFirstShot(612.7));
        expect(m.flow.status, 'Target 1: 1st shot 0.463 s. Waiting for a 2nd shot.');
        timer.target(612.7, secondMs: 1034, callDb: 91);
        expect(m.round.firstShot[0], 0.613);
        expect(m.round.secondShot[0], 1.034);
        expect(m.readout!.first, closeTo(0.463, 1e-9));
        expect(m.readout!.second, closeTo(0.884, 1e-9));
        expect(m.flow.status, 'Target 1: 0.463 s, 2nd 0.884 s. Enter direction and result.');
      },
    );
  });
}
