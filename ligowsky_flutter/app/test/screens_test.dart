// The shell, Home, Record and Timer as widgets: the sizes of gate A5 row 8 (a layout overflow anywhere fails the
// test), the range flow through the buttons, the labels a screen reader gets (row 9), and what the app asks of the
// phone (screen awake only while timing, haptics, the lifecycle).

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/record_model.dart';
import 'package:ligowsky/screens/timer_screen.dart';
import 'package:ligowsky/timing_flow.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_audio/trap_audio.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_platform/trap_platform.dart';

import 'support/pump.dart';
import 'support/reports.dart';
import 'support/scripted_timer.dart';
import 'timing_flow_test.dart' show openDirection;

/// The window sizes of gate A5 row 8, in dp: a 360 dp phone, the same phone on its side, a 600 dp tablet upright and
/// on its side, and 1100 dp.
const sizes = {
  'phone 360 x 800': Size(360, 800),
  'phone landscape 800 x 360': Size(800, 360),
  'tablet 600 x 960': Size(600, 960),
  'tablet landscape 960 x 600': Size(960, 600),
  'tablet 1100 x 800': Size(1100, 800),
};

/// An app on an in-memory store with a timer the test drives; nothing recorded yet.
Future<(AppModel, ScriptedTimer, NoScreenAwake, NoHaptics)> emptyApp({List<Round> rounds = const []}) async {
  final timer = ScriptedTimer()
    ..inputs = const [
      AudioInput(id: '3', label: 'Phone microphone', isExternal: false, kind: 'built-in mic'),
      AudioInput(id: '9', label: 'DJI MIC MINI', isExternal: true, kind: 'USB device'),
    ];
  final screen = NoScreenAwake();
  final haptics = NoHaptics();
  final app = await AppModel.open(
    repository: InMemoryRoundRepository(rounds),
    finalsStore: InMemoryFinalsStore(),
    timer: timer,
    defaults: MemoryKeyValueStore(),
    screen: screen,
    haptics: haptics,
    sharing: RecordingFileSharing(),
    picker: ScriptedFilePicking(),
    reports: testReports(),
    // the 7.0.7 page's clock (times from the call): these screens are checked against it; offset times (ADR-026)
    // are tested in timing_flow_test.dart
    settings: AppSettings()
      ..profile.name = 'Mohammad Tajudeen'
      ..timing.arming = Arming.auto
      ..breakDistance.timingOffsetMs = 0,
    // signed in, so the shell opens (phase A7)
    authService: await DemoMode.inMemoryAuth(),
    account: Account(id: 'test', fullName: 'Mohammad Tajudeen', email: 'test@example.com'),
  );
  return (app, timer, screen, haptics);
}

/// Range data entered and the round started, through the model.
Future<void> startRound(RecordModel m, {int startStation = 3}) async {
  await m.updateSetup(
    (r) => r
      ..place = 'Kongunadu Rifle Club, Coimbatore'
      ..field = 2
      ..startStation = startStation,
  );
  await m.start();
}

/// All 25 targets entered, through the model.
Future<void> completeRound(RecordModel m, ScriptedTimer timer) async {
  for (var i = m.session.index; !m.round.isComplete; i = m.session.index) {
    timer.target(612, secondMs: i.isEven ? 1034 : null, callDb: 96);
    await m.record(direction: openDirection(m.round, i), result: TargetResult.values[i % 3]);
  }
}

/// What the timer reports while it runs, as the real session does.
void feedTimer(ScriptedTimer timer) {
  timer
    ..voiceDb = 104
    ..peakDb = 131
    ..diagnostics = (AudioDiagnostics()
      ..label = 'DJI MIC MINI'
      ..portType = 'USB device'
      ..rate = 48000
      ..hardwareRate = 48000
      ..channels = 2
      ..flowing = true
      ..isReferenceReceiver = true
      ..mode = 'raw input'
      ..tested = false)
    ..send(const TimerLevel(voiceDb: 104, peakDb: 131))
    ..send(TimerDiagnostics(timer.diagnostics))
    ..send(const TimerRejected(RejectReason.noCall))
    ..send(const TimerRejected(RejectReason.quietCall));
}

void main() {
  setUpAll(loadFonts);

  group('gate A5 row 8: every screen at every size, light and dark, at 100 % and 200 % text', () {
    for (final MapEntry(key: name, value: size) in sizes.entries) {
      for (final brightness in Brightness.values) {
        for (final textScale in [1.0, 2.0]) {
          testWidgets('$name, ${brightness.name}, text ${(textScale * 100).round()} %', (tester) async {
            Future<void> show(AppModel app, AppSection section) =>
                pumpApp(tester, app, size: size, brightness: brightness, textScale: textScale, section: section);

            // Home with fourteen rounds and one in progress, then every other place of the nav
            final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
            await show(demo, AppSection.home);
            expect(find.text('HOME'), findsOneWidget);
            expect(find.text('Continue round'), findsOneWidget);
            for (final s in AppSection.more) {
              await show(demo, s);
              expect(find.text(s.title.toUpperCase()), findsWidgets);
            }
            // Record in the middle of a round, with the direction tip up
            await show(demo, AppSection.record);
            await tapControl(tester, 'record.result.lost');
            expect(find.text(RecordModel.directionFirst), findsOneWidget);
            await tester.pumpAndSettle();

            // Home with nothing recorded, Record on the range data form, with its error
            final (app, timer, _, _) = await emptyApp();
            await show(app, AppSection.home);
            expect(find.text('No rounds yet. Start training to see your scores here.'), findsOneWidget);
            await show(app, AppSection.record);
            await tapControl(tester, 'record.start');
            expect(find.text('Enter Range, Field before you start.'), findsOneWidget);
            await show(app, AppSection.timer);
            expect(find.text('Start the round on Record first.'), findsOneWidget);

            // timing: the Timer screen with the audio check line, the meter and the rejected sounds
            await startRound(app.record);
            await app.record.startTimer(input: AudioInput.systemDefault);
            feedTimer(timer);
            timer.send(const TimerFirstShot(612));
            timer.target(612, secondMs: 1034, callDb: 96);
            await show(app, AppSection.timer);
            expect(find.text('0.612'), findsOneWidget);
            expect(control('timer.audioCheck'), findsOneWidget);
            await show(app, AppSection.record);
            await app.record.record(direction: Direction.right);
            await app.record.record(direction: Direction.right, result: TargetResult.hitFirst);
            app.record.select(5);
            await app.record.record(direction: Direction.right, result: TargetResult.lost);
            app.record.select(10); // station 3 has its two rights: the button is greyed out, an error is shown
            await app.record.record(direction: Direction.right);
            await app.record.noTarget();
            await tester.pumpAndSettle();
            expect(find.textContaining('No target ×1'), findsOneWidget);

            // tap arming, and an error from the timer
            app.update((s) => s.timing.arming = Arming.tap);
            app.record.select(1);
            await show(app, AppSection.timer);
            expect(control('timer.arm'), findsNothing, reason: 'the Timer screen only starts and stops (ADR-030)');
            expect(control('timer.stop'), findsOneWidget);
            // "12 Seconds" is on Record only, also with the Timer beside it on a wide window
            await show(app, AppSection.record);
            expect(control('record.arm'), findsOneWidget);
            expect(control('timer.arm'), findsNothing);
            expect(find.text('12 Seconds'), findsOneWidget);
            timer.commands.clear();
            await tapControl(tester, 'record.arm');
            expect(timer.commands, ['arm-once'], reason: 'armed for this one target');
            expect(control('record.arm'), findsNothing, reason: 'listening: no second tap');
            // 12 s without a shot: the button is back
            await tester.pump(const Duration(seconds: 12));
            await tester.pumpAndSettle();
            expect(timer.commands.last, 'disarm');
            expect(control('record.arm'), findsOneWidget, reason: 'the 12 s are over');
            await show(app, AppSection.timer);
            timer.send(const TimerError('The microphone could not start (a call or another app is using the audio).'));
            await tester.pumpAndSettle();

            // the done card
            app.update((s) => s.timing.arming = Arming.auto);
            await completeRound(app.record, timer);
            await show(app, AppSection.record);
            expect(control('record.done'), findsOneWidget);
          });
        }
      }
    }

    testWidgets('a phone has the bottom nav, a tablet the sidebar; Record and Timer share a wide window', (
      tester,
    ) async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      await pumpApp(tester, demo, section: AppSection.record);
      expect(find.byType(BWBottomNav<AppSection>), findsOneWidget);
      expect(control('nav.home'), findsNothing);
      expect(control('timer.start'), findsNothing, reason: 'the Timer is its own place on a phone');
      for (final s in AppSection.main) {
        expect(find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.text(s.title)), findsOneWidget);
      }
      expect(find.descendant(of: find.byType(BWBottomNav<AppSection>), matching: find.text('More')), findsOneWidget);

      await pumpApp(tester, demo, size: const Size(600, 960), section: AppSection.record);
      expect(find.byType(BWBottomNav<AppSection>), findsNothing);
      for (final s in AppSection.values) {
        expect(control('nav.${s.rawValue}'), findsOneWidget);
      }
      expect(control('timer.start'), findsNothing, reason: 'the content column is narrower than two phones');
      // at 200 % text the names in the sidebar stay on one line each
      await pumpApp(tester, demo, size: const Size(600, 960), textScale: 2, section: AppSection.record);
      for (final s in AppSection.values) {
        final name = find.descendant(of: control('nav.${s.rawValue}'), matching: find.text(s.title));
        expect(tester.getSize(name).height, lessThan(BWMetrics.controlHeight), reason: s.title);
      }

      await pumpApp(tester, demo, size: const Size(1376, 900), section: AppSection.record);
      expect(control('record.noTarget'), findsOneWidget);
      expect(control('timer.start'), findsOneWidget, reason: 'list and detail side by side');
      await openSection(tester, AppSection.home);
      expect(find.text('Continue round'), findsOneWidget);
    });

    testWidgets('the tablet sidebar starts under the status bar, so the clock stays readable', (tester) async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      // pumpApp draws at one pixel per dp, so this is a 24 dp status bar
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.resetPadding);
      await pumpApp(tester, demo, size: const Size(600, 960), section: AppSection.home);
      expect(tester.getTopLeft(control('nav.sidebar')), const Offset(0, 24));
    });

    testWidgets('the Timer page of a tablet has the bigger readout; a phone and the Timer beside Record do not', (
      tester,
    ) async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      double readoutSize() => tester.widget<BWFixedText>(control('timer.readout')).style.fontSize!;
      await pumpApp(tester, demo, section: AppSection.timer);
      expect(readoutSize(), BWFont.readout().fontSize);
      await pumpApp(tester, demo, size: const Size(600, 960), section: AppSection.timer);
      expect(readoutSize(), BWFont.readout(BWFont.readoutLargeSize).fontSize);
      // scaled down to the panel: the figure is never wider than the page
      expect(tester.getRect(control('timer.readout')).right, lessThan(600));
      await pumpApp(tester, demo, size: const Size(1376, 900), section: AppSection.record);
      expect(readoutSize(), BWFont.readout().fontSize, reason: 'beside Record the column is a phone wide');
    });

    testWidgets('every control on Home, Record and Timer is at least 48 dp high and wide', (tester) async {
      final (app, timer, _, _) = await emptyApp(rounds: DemoMode.sampleRounds(now: demoNow));
      await startRound(app.record);
      await app.record.startTimer(input: AudioInput.systemDefault);
      feedTimer(timer);
      for (final section in [AppSection.home, AppSection.record, AppSection.timer]) {
        await pumpApp(tester, app, section: section);
        final targets = find.byWidgetPredicate((w) => w is BWPressable || w is PopupMenuButton || w is Switch);
        expect(targets, findsWidgets);
        for (final element in targets.evaluate()) {
          final size = tester.getSize(find.byElementPredicate((e) => e == element));
          expect(size.height, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '$section ${element.widget}');
          if (element.widget is! Switch) {
            expect(size.width, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '$section ${element.widget}');
          }
        }
        // the score strip: 25 tiles across, each a full touch target high
        if (section == AppSection.record) {
          expect(
            tester.getSize(find.bySemanticsLabel(RegExp(r'^Target 1, no direction')).first).height,
            BWMetrics.minTapTarget,
          );
        }
      }
    });
  });

  group('gate A5 row 2 on the screens: the range flow through the buttons', () {
    testWidgets('time, direction, result, and the next target is armed at 0.000', (tester) async {
      final (app, timer, screen, haptics) = await emptyApp();
      final m = app.record;
      await pumpApp(tester, app, section: AppSection.record);

      // range data, then Start round
      await tester.enterText(control('record.range'), 'Al Ain');
      await tester.pump();
      await tester.ensureVisible(control('record.field'));
      await tester.tap(control('record.field'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2').last);
      await tester.pumpAndSettle();
      expect(m.round.place, 'Al Ain');
      expect(m.round.field, 2);
      await tapControl(tester, 'record.start');
      expect(m.session.phase, RoundPhase.recording);
      expect(find.text('TARGET 1 · STATION 1', findRichText: true), findsOneWidget);

      // Timer: Start timer arms target 1
      await openSection(tester, AppSection.timer);
      expect(find.text('0.000'), findsOneWidget);
      expect(find.text('TIMER OFF'), findsOneWidget);
      await tapControl(tester, 'timer.start');
      await tester.pumpAndSettle();
      expect(timer.isRunning, isTrue);
      expect(timer.sessionName, m.round.displayTitle);
      expect(screen.calls, [true], reason: 'the screen stays on while timing');
      expect(find.text('LISTENING'), findsOneWidget);
      expect(find.text('Target 1 · Station 1. Listening for the call.'), findsOneWidget);
      expect(control('timer.start'), findsNothing);

      timer.send(const TimerFirstShot(612.4));
      await tester.pump();
      expect(find.text('TIMING'), findsOneWidget);
      expect(find.text('0.612'), findsOneWidget);
      timer.target(612.4, secondMs: 1034, callDb: 96);
      await tester.pump();
      expect(find.text('ENTER RESULT'), findsOneWidget);
      expect(find.text('2nd 1.034 s'), findsOneWidget);
      expect(find.text('Target 1: 0.612 s, 2nd 1.034 s. Enter direction and result.'), findsOneWidget);

      // a shot now is not counted
      timer.target(480);
      await tester.pump();
      expect(find.text('0.612'), findsOneWidget);
      expect(m.round.firstShot[1], isNull);

      // Record: a result before the direction shows the tip and changes nothing
      await openSection(tester, AppSection.record);
      expect(find.text('1st 0.612 s · 2nd 1.034 s'), findsOneWidget);
      await tapControl(tester, 'record.result.hitFirst');
      expect(m.round.results[0], isNull);
      expect(find.text(RecordModel.directionFirst), findsOneWidget);
      expect(haptics.warnings, 1);
      await tester.pump(const Duration(seconds: 5));
      expect(find.text(RecordModel.directionFirst), findsNothing, reason: 'the tip leaves after 4 s');

      await tapControl(tester, 'record.direction.right');
      expect(m.round.directions[0], Direction.right);
      expect(m.session.index, 0);
      await tapControl(tester, 'record.result.hitSecond');
      expect(m.round.results[0], TargetResult.hitSecond);
      expect(haptics.lights, 1);
      expect(find.text('TARGET 2 · STATION 2', findRichText: true), findsOneWidget);
      expect(m.flow.phase, TimingPhase.armed);
      expect(timer.commands.last, 'arm');

      // the next target: armed, and its readout starts again from the new time
      await openSection(tester, AppSection.timer);
      expect(find.text('LISTENING'), findsOneWidget);
      expect(find.text('Target 2 · Station 2. Listening for the call.'), findsOneWidget);

      // Stop timer lets the screen sleep again
      await tapControl(tester, 'timer.stop');
      await tester.pumpAndSettle();
      expect(timer.isRunning, isFalse);
      expect(screen.calls, [true, false]);
      expect(find.text('Shot timer off.'), findsOneWidget);
      expect(control('timer.start'), findsOneWidget);
    });

    testWidgets('Skip, Undo and NO TARGET from their buttons; no Time T# button', (tester) async {
      final (app, timer, _, _) = await emptyApp();
      final m = app.record;
      await startRound(m, startStation: 1);
      await m.startTimer(input: AudioInput.systemDefault);
      await pumpApp(tester, app, section: AppSection.record);

      await tapControl(tester, 'record.skip');
      expect(m.session.skipped, {0});
      expect(find.text('No time for this target.'), findsOneWidget);
      await tapControl(tester, 'record.undo');
      expect(m.session.skipped, isEmpty);
      expect(find.text('Target 1 is back in the timing queue.'), findsOneWidget);

      timer.target(700);
      await tester.pump();
      expect(find.text('1st 0.700 s'), findsOneWidget);
      await tapControl(tester, 'record.noTarget');
      expect(m.round.firstShot[0], isNull);
      expect(m.round.noTarget[0], 1);
      expect(find.textContaining('No target. Target 1 stays at station 1. Timer reset.'), findsOneWidget);
      expect(find.textContaining('No target ×1'), findsOneWidget);
      await tapControl(tester, 'record.undo');
      expect(m.round.firstShot[0], 0.7);
      expect(find.text('No target undone. Target 1 is back as it was.'), findsOneWidget);

      await tapControl(tester, 'record.direction.left');
      await tapControl(tester, 'record.result.lost');
      expect(m.session.index, 1);
      await tapControl(tester, 'record.previous');
      expect(m.session.index, 0);
      expect(find.byKey(const ValueKey('record.retime')), findsNothing);
      expect(find.text('Time T1'), findsNothing);
      await tapControl(tester, 'record.next');
      expect(m.session.index, 1);

      // the ledger and the strip go to a target
      await tapControl(tester, 'record.target.7');
      expect(m.session.index, 6);
      expect(find.text('TARGET 7 · STATION 2', findRichText: true), findsOneWidget);
      await tester.ensureVisible(find.bySemanticsLabel(RegExp(r'^Target 3, ')).first);
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Target 3, ')).first);
      await tester.pump();
      expect(m.session.index, 2);

      // New round asks first, and the unfinished round stays saved
      final id = m.round.id;
      await tapControl(tester, 'record.newRound');
      await tester.pumpAndSettle();
      expect(find.text('This round stays saved in Rounds.'), findsOneWidget);
      await tester.tap(control('record.newRound.confirm'));
      await tester.pumpAndSettle();
      expect(m.round.id, isNot(id));
      expect(m.session.phase, RoundPhase.setup);
      expect((await app.repository.fetch(id))?.results[0], TargetResult.lost);
    });

    testWidgets('the score strip is enlarged with two fingers: it grows taller, and a tile still selects its target', (
      tester,
    ) async {
      final (app, _, _, _) = await emptyApp();
      final m = app.record;
      await startRound(m, startStation: 1);
      await pumpApp(tester, app, section: AppSection.record);
      final strip = find.byKey(const ValueKey('record.stripZoom'));
      await tester.ensureVisible(strip);
      await tester.pumpAndSettle();
      final before = tester.getRect(strip);

      final centre = before.center;
      final one = await tester.startGesture(centre - const Offset(20, 0), pointer: 1);
      final two = await tester.startGesture(centre + const Offset(20, 0), pointer: 2);
      for (var i = 0; i < 6; i++) {
        await one.moveBy(const Offset(-10, 0));
        await two.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      await tester.pumpAndSettle();
      final after = tester.getRect(strip);
      expect(after.width, before.width);
      expect(after.height, greaterThan(before.height * 1.5));

      // the tiles are wider now, and the one under the finger is the one selected
      final tile = find.bySemanticsLabel(RegExp(r'^Target 13, ')).first;
      expect(tester.getRect(tile).width, greaterThan(before.width / Round.targetCount * 1.5));
      await tester.tapAt(tester.getCenter(tile));
      await tester.pump();
      expect(m.session.index, 12);
    });

    testWidgets('with Reduce Motion the tip appears without a fade', (tester) async {
      final (app, _, _, _) = await emptyApp();
      await startRound(app.record);
      for (final reduce in [false, true]) {
        await pumpApp(tester, app, section: AppSection.record, reduceMotion: reduce);
        final fade = tester.widget<AnimatedOpacity>(
          find.ancestor(of: find.byType(SizedBox), matching: find.byType(AnimatedOpacity)).first,
        );
        expect(fade.duration, reduce ? Duration.zero : BWMotion.fast.duration);
      }
    });
  });

  group('gate A5 row 9, as far as a test can go: what a screen reader is given', () {
    testWidgets('every control on Record and Timer has a label, and the labels say what the control is', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final (app, timer, _, _) = await emptyApp();
      final m = app.record;

      List<SemanticsNode> nodes() {
        final all = <SemanticsNode>[];
        void walk(SemanticsNode n) {
          if (!n.isInvisible && !n.flagsCollection.isHidden) all.add(n);
          n.visitChildren((c) {
            walk(c);
            return true;
          });
        }

        walk(
          tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
              tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
        );
        return all;
      }

      /// The spoken text of every node that can be tapped, or typed into.
      List<String> controls() {
        final spoken = <String>[];
        for (final n in nodes()) {
          final data = n.getSemanticsData();
          if (!data.hasAction(SemanticsAction.tap) && !data.flagsCollection.isTextField) continue;
          final text = [data.label, data.value].where((t) => t.isNotEmpty).join(', ');
          expect(text, isNotEmpty, reason: 'a control without a label: $n');
          spoken.add(text.replaceAll('\n', ' '));
        }
        return spoken;
      }

      // the range data form, in a window tall enough to hold all of it: what is scrolled away is not in the tree
      const tall = Size(360, 4000);
      await pumpApp(tester, app, size: tall, section: AppSection.record);
      expect(
        controls(),
        containsAll([
          'Range Range name',
          'Field, –',
          'Starting station, 1',
          'Scheme, 2',
          'Type, Training',
          'Sky, –',
          'Wind, –',
          'Temperature in degrees Celsius °C',
          'Humidity in percent %',
          'Notes',
          'Start round',
          'New round',
        ]),
      );

      // the entry
      await startRound(m, startStation: 1);
      await m.startTimer(input: AudioInput.systemDefault);
      feedTimer(timer);
      timer.target(612, secondMs: 1034, callDb: 96);
      await m.record(direction: Direction.left);
      await tester.pumpAndSettle();
      final record = controls();
      expect(
        record,
        containsAll([
          'Previous target',
          'Next target',
          // scheme 2, station 1: the three machines of that station
          'Left, 20 degrees, height 2.0 metres',
          'Straight, 10 degrees right, height 1.5 metres',
          'Right, 45 degrees, height 2.3 metres',
          'Hit 1st',
          'Hit 2nd',
          'Lost',
          'NO TARGET',
          'Undo',
          'Range data',
          'New round',
          'Target 1, Left, no result',
          'Target 25, no direction, no result',
          'Target 1, station 1, Left, no result',
        ]),
      );
      expect(record.where((t) => t.startsWith('Target ')).length, 50, reason: '25 strip tiles and 25 ledger rows');
      expect(record, isNot(contains('Skip')), reason: 'the target has its time: Skip is off, and says so');
      expect(tester.getSemantics(find.bySemanticsLabel('Skip')).flagsCollection.isEnabled.toBoolOrNull(), isFalse);
      expect(find.bySemanticsLabel('Target 1, station 1'), findsOneWidget, reason: 'the heading');
      expect(find.bySemanticsLabel('Score 0 of 0 recorded'), findsOneWidget);
      // state: the chosen direction is announced as selected, a muted result says why
      expect(tester.getSemantics(control('record.direction.left')).flagsCollection.isSelected.toBoolOrNull(), isTrue);
      await m.undo();
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.bySemanticsLabel('Hit 1st')).hint, RecordModel.directionFirst);

      // the Timer
      await openSection(tester, AppSection.timer);
      expect(controls(), contains('Stop timer'));
      // while timing the input is fixed: it is read, and read as off; Round audio is hidden (the app saves no audio)
      expect(find.bySemanticsLabel('Input'), findsOneWidget);
      expect(find.bySemanticsLabel('Round audio'), findsNothing);
      expect(find.bySemanticsLabel('Enter result. First shot 0.612 seconds, second 1.034'), findsOneWidget);
      expect(find.bySemanticsLabel('Voice level 104 decibels'), findsOneWidget);
      expect(find.bySemanticsLabel('Peak level 131 decibels'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Audio in: External microphone')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('shot with no call before it', caseSensitive: false)), findsOneWidget);
      await m.stopTimer();
      await tester.pumpAndSettle();
      expect(controls(), containsAll(['Start timer', 'Input, System default (external microphone)']));
      expect(find.bySemanticsLabel('Timer off. First shot 0.612 seconds, second 1.034'), findsOneWidget);
      handle.dispose();
    });
  });

  group('what the app asks of the phone', () {
    testWidgets('leaving the screen saves the round, stops the timer and lets the screen sleep', (tester) async {
      final (app, timer, screen, _) = await emptyApp();
      final m = app.record;
      await startRound(m);
      await pumpApp(tester, app, section: AppSection.timer);
      await tapControl(tester, 'timer.start');
      await tester.pumpAndSettle();
      timer.target(612);
      await m.record(direction: Direction.right);
      expect(screen.calls, [true]);

      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(timer.isRunning, isFalse);
      expect(m.flow.phase, TimingPhase.off);
      expect(screen.calls.last, isFalse);
      expect((await app.repository.fetch(m.round.id))?.directions[0], Direction.right);

      for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Timing stopped when the app left the screen. Tap Start timer to go on.'), findsOneWidget);
      expect(control('timer.start'), findsOneWidget);
      await tapControl(tester, 'timer.start');
      await tester.pumpAndSettle();
      expect(find.textContaining('Timing stopped when the app left'), findsNothing);
      expect(m.flow.phase, TimingPhase.entry, reason: 'target 1 still waits for its result');
    });

    testWidgets('the input picked on the Timer is the one started, and is kept', (tester) async {
      final (app, timer, _, _) = await emptyApp();
      await startRound(app.record);
      await pumpApp(tester, app, section: AppSection.timer);
      await tester.pumpAndSettle();
      await tester.ensureVisible(control('timer.input'));
      await tester.tap(control('timer.input'));
      await tester.pumpAndSettle();
      expect(find.text('System default (external microphone)'), findsWidgets);
      expect(find.text('External microphone'), findsOneWidget);
      expect(find.textContaining('DJI'), findsNothing, reason: "no maker's name on the screen");
      await tester.tap(find.text('Phone microphone').last);
      await tester.pumpAndSettle();
      expect(app.settings.preferredInputID, '3');
      expect(AppSettings.load(app.defaults).preferredInputID, '3', reason: 'saved');
      expect(timer.isRunning, isFalse);
    });

    testWidgets('Round audio is hidden: no switch, and the timer saves no audio even where the setting was on', (
      tester,
    ) async {
      final (app, timer, _, _) = await emptyApp();
      expect(AppSettings().roundAudio, isFalse, reason: 'off by default');
      app.update((s) => s.roundAudio = true); // as an older version may have left it
      await startRound(app.record);
      await pumpApp(tester, app, section: AppSection.timer);
      expect(control('timer.roundAudio'), findsNothing);
      expect(find.text('Round audio'), findsNothing);
      expect(control('timer.shareAudio'), findsNothing);
      await app.record.startTimer(input: AudioInput.systemDefault);
      expect(timer.isRunning, isTrue);
      expect(timer.startedWithRecord, isFalse, reason: 'started with saving off');
      await app.record.stopTimer();

      // a build made for the owner's own recordings still has the switch
      RoundAudio.debugOverride = true;
      addTearDown(() => RoundAudio.debugOverride = null);
      await pumpApp(tester, app, section: AppSection.timer);
      await tester.pumpAndSettle();
      expect(control('timer.roundAudio'), findsOneWidget);
    });

    testWidgets('a store that could not open is said in a line, and the app still records', (tester) async {
      final app = await AppModel.open(
        repository: InMemoryRoundRepository(),
        finalsStore: InMemoryFinalsStore(),
        timer: ScriptedTimer(),
        defaults: MemoryKeyValueStore(),
        screen: NoScreenAwake(),
        haptics: NoHaptics(),
        sharing: RecordingFileSharing(),
        picker: ScriptedFilePicking(),
        reports: testReports(),
        storeProblem: AppModel.storeProblemText,
        authService: await DemoMode.inMemoryAuth(),
        account: Account(id: 'test', fullName: 'Shooter', email: 'test@example.com'),
      );
      for (final size in sizes.values) {
        await pumpApp(tester, app, size: size, textScale: 2);
        expect(find.text(AppModel.storeProblemText), findsOneWidget);
      }
    });

    testWidgets('the system back button returns to Home before it leaves the app; the place is kept', (tester) async {
      final demo = await DemoMode.makeApp(now: demoNow, reports: testReports());
      await pumpApp(tester, demo);
      expect(find.text('HOME'), findsOneWidget);
      await tester.tap(control('home.start'));
      await tester.pumpAndSettle();
      expect(find.text('RECORD'), findsOneWidget);
      expect(demo.defaults.string(AppState.sectionKey), 'record');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);
      // Home's figures follow the Record screen
      expect(find.text('Round in progress · 12 of 25 targets · score 10'), findsOneWidget);
      await demo.record.record(direction: openDirection(demo.record.round, 12), result: TargetResult.hitFirst);
      await tester.pumpAndSettle();
      expect(find.text('Round in progress · 13 of 25 targets · score 11'), findsOneWidget);
      // the period filter is kept
      await tester.tap(control('home.period.7D'));
      await tester.pumpAndSettle();
      expect(demo.defaults.string(AppState.homePeriodKey), '7D');
    });

    testWidgets('a level update repaints the meter and builds nothing else (row 10, as far as a test can go)', (
      tester,
    ) async {
      final (app, timer, _, _) = await emptyApp();
      await startRound(app.record);
      await app.record.startTimer(input: AudioInput.systemDefault);
      feedTimer(timer);
      await pumpApp(tester, app, section: AppSection.timer);
      var modelNotified = 0;
      app.record.addListener(() => modelNotified += 1);
      final status = tester.element(control('timer.status'));
      final meter = tester.renderObject<RenderRepaintBoundary>(
        find.ancestor(of: find.byType(LevelMeter), matching: find.byType(RepaintBoundary)).first,
      );
      for (var k = 0; k < 20; k++) {
        timer
          ..voiceDb = 80.0 + k
          ..peakDb = 100.0 + k
          ..send(TimerLevel(voiceDb: 80.0 + k, peakDb: 100.0 + k));
        await tester.pump(const Duration(milliseconds: 50));
        expect(status.dirty, isFalse);
      }
      expect(modelNotified, 0, reason: 'the Record model, and so the whole screen, is not rebuilt by a level');
      expect(find.bySemanticsLabel('Voice level 99 decibels'), findsOneWidget);
      expect(meter.debugNeedsPaint, isFalse);
      expect(LevelMeter.fraction(40), 0);
      expect(LevelMeter.fraction(90), 0.5);
      expect(LevelMeter.fraction(200), 1);
    });
  });
}
