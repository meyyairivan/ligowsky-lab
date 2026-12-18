// Phase A5, gate row 5: a full round of 25 targets recorded end to end in demo mode, on a device or an emulator,
// through the screens only: New round, range data, Start round, then for each target a tap on "12 Seconds" on
// Record (the default, ADR-030; the first tap starts the timer, no visit to the Timer screen), the timer's call and shots (the scripted demo timer, as
// `-demo -uitest` on iOS), a direction and a result.
//
//   cd ligowsky_flutter/app
//   flutter test integration_test -d <device id>
//
// Demo mode never touches the microphone or the real store.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

Finder control(String id) => find.byKey(ValueKey(id));

/// Pumps frames until [finder] finds something, for at most [timeout].
Future<void> pumpUntil(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 10)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for $finder');
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapControl(WidgetTester tester, String id) async {
  await pumpUntil(tester, control(id));
  await tester.ensureVisible(control(id));
  await tester.pumpAndSettle();
  await tester.tap(control(id));
  await tester.pump();
}

/// Opens a place from the bottom nav of a phone or the sidebar of a tablet.
Future<void> open(WidgetTester tester, AppSection section) async {
  final sidebar = control('nav.${section.rawValue}');
  await tester.tap(
    sidebar.evaluate().isNotEmpty
        ? sidebar
        : find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.text(section.title)),
  );
  await tester.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo mode: 25 targets timed and recorded end to end', (tester) async {
    final app = await DemoMode.makeApp(scripted: true);
    final m = app.record;
    await tester.pumpWidget(TrapAppRoot(app: app));
    await tester.pumpAndSettle();

    // Home shows the demo rounds and the round in progress
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('Continue round'), findsOneWidget);
    expect(m.round.id, 'demo14');

    // Record: a new round, its range data, Start round
    await open(tester, AppSection.record);
    await tapControl(tester, 'record.newRound');
    await tester.pumpAndSettle();
    await tester.tap(control('record.newRound.confirm'));
    await tester.pumpAndSettle();
    expect(m.session.phase, RoundPhase.setup);
    final id = m.round.id;
    expect(id, isNot('demo14'));

    await tapControl(tester, 'record.start');
    expect(find.text('Enter Range, Field before you start.'), findsOneWidget);
    await tester.ensureVisible(control('record.range'));
    await tester.enterText(control('record.range'), 'Integration Range');
    await tester.pumpAndSettle();
    await tapControl(tester, 'record.field');
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tapControl(tester, 'record.startStation');
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tapControl(tester, 'record.start');
    await tester.pumpAndSettle();
    expect(
      m.session.phase,
      RoundPhase.recording,
      reason: 'place "${m.round.place}", field ${m.round.field}, start station ${m.round.startStation}',
    );
    expect(m.round.place, 'Integration Range');
    expect(m.round.field, 3);
    expect(m.round.startStation, 3);

    // the timer is off; the first "12 Seconds" on Record starts it
    final split = control('timer.start').evaluate().isNotEmpty; // a wide tablet shows Record and Timer together
    expect(m.isTimerRunning, isFalse);
    expect(control('record.arm'), findsOneWidget);

    // 25 targets: time, direction, result
    final stations = <int>[];
    for (var i = 0; i < Round.targetCount; i++) {
      await pumpUntil(tester, find.text('TARGET ${i + 1} · STATION ${m.round.station(i)}', findRichText: true));
      // "12 Seconds": the timer listens for this one target
      expect(m.flow.phase, i == 0 ? TimingPhase.off : TimingPhase.idle, reason: 'target ${i + 1} waits for its tap');
      await tapControl(tester, 'record.arm');
      await pumpUntil(tester, find.byWidgetPredicate((_) => m.isTimerRunning && m.flow.phase != TimingPhase.idle));
      expect(control('record.arm'), findsNothing, reason: 'listening: no second tap');
      // the call and the shots of this target arrive from the timer; the screen shows them less the timing offset
      // (612 / 1034 ms after the call, 149 ms timing offset, ADR-026)
      await pumpUntil(tester, find.text('1st 0.463 s · 2nd 0.885 s'));
      expect(m.flow.phase, TimingPhase.entry, reason: 'target ${i + 1} waits for its entry');
      expect(m.session.index, i);
      stations.add(m.round.station(i));
      // each station gets right, right, straight, left, left over its five visits
      final direction = const [
        Direction.right,
        Direction.right,
        Direction.straight,
        Direction.left,
        Direction.left,
      ][i ~/ Round.stationCount];
      final result = i % 6 == 5 ? TargetResult.lost : (i.isEven ? TargetResult.hitFirst : TargetResult.hitSecond);
      await tapControl(tester, 'record.direction.${direction.displayName.toLowerCase()}');
      expect(m.round.directions[i], direction);
      expect(m.session.index, i, reason: 'a direction alone does not move on');
      await tapControl(tester, 'record.result.${result.name}');
      expect(m.round.results[i], result);
      expect(m.error, isNull);
      if (i < Round.targetCount - 1) {
        expect(m.session.index, i + 1);
        expect(m.flow.phase, TimingPhase.idle, reason: 'target ${i + 2} waits for its own tap');
      }
    }
    await tester.pumpAndSettle();

    // the round is complete, on screen and in the store
    expect(m.session.phase, RoundPhase.complete);
    expect(m.flow.phase, TimingPhase.done);
    await pumpUntil(tester, control('record.done'));
    expect(stations.take(5), [3, 4, 5, 1, 2]);
    final c = m.round.counts;
    expect([c.hitFirst, c.hitSecond, c.lost], [13, 8, 4]);
    expect(find.text('21 / 25'), findsOneWidget);
    expect(find.text('13 first barrel · 8 second barrel · 4 lost'), findsOneWidget);
    await m.saved;
    final stored = await app.repository.fetch(id);
    expect(stored, isNotNull);
    expect(stored!.isComplete, isTrue);
    expect(stored.score, 21);
    expect(stored.firstShot, List.filled(Round.targetCount, 0.612));
    expect(stored.secondShot, List.filled(Round.targetCount, 1.034));
    expect(stored.callLevel, List.filled(Round.targetCount, 91.0));
    expect(stored.timerMic, List.filled(Round.targetCount, 'DJI MIC MINI'));
    for (var s = 0; s < Round.stationCount; s++) {
      final counts = stored.stationCounts(s);
      expect([counts.right, counts.straight, counts.left], [2, 1, 2], reason: 'station ${s + 1}');
    }
    expect(Validation.issues(stored), isEmpty);
    expect(await app.repository.count(), 16, reason: 'the 15 demo rounds and this one');

    // the timer says so, and stops
    if (!split) await open(tester, AppSection.timer);
    expect(find.text('ROUND DONE'), findsOneWidget);
    await tapControl(tester, 'timer.stop');
    await tester.pumpAndSettle();
    expect(m.isTimerRunning, isFalse);

    // Home counts it: the newest full round is this one
    await open(tester, AppSection.home);
    await pumpUntil(tester, find.text('Start training'));
    expect(find.text('Integration Range'), findsOneWidget);
    // ignore: avoid_print
    print('A5 row 5: 25 targets recorded, score ${stored.score} of 25, stations ${stations.join(' ')}');
    await tester.pump(DemoTimer.answerAfter * 2); // no scripted answer is left in flight
  });
}
