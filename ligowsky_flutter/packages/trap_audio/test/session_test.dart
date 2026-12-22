// Dart-only tests of `TimerSession`: what the phase asks for beyond the Swift tests (gate A4 rows 5, 6, 7, 10, 12),
// run against fakes. `testWidgets` gives a clock the test moves, so the watchdog's half seconds cost no time.
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/trap_audio.dart';

import 'support/fakes.dart';

const halfSecond = Duration(milliseconds: 500);

/// Keeps the intervals in order, as `begin name` and `end name`.
class RecordingMarks implements PerformanceMarks {
  final log = <String>[];

  @override
  void Function() begin(String name) {
    log.add('begin $name');
    return () => log.add('end $name');
  }
}

class Rig {
  Rig({List<AudioInput>? inputs}) {
    platform.inputs = inputs ?? [phone];
    detector.defaultRoute = phone.id;
    recorder.detector = detector;
    session = TimerSession(detector: detector, recorder: recorder, platform: platform, marks: marks)
      ..onEvent = events.add;
  }

  final marks = RecordingMarks();

  final detector = FakeDetector();
  final recorder = FakeRecorder();
  final platform = FakePlatform();
  final events = <TimerEvent>[];
  late final TimerSession session;

  List<T> of<T extends TimerEvent>() => events.whereType<T>().toList();

  /// Audio arrives for [ticks] watchdog checks.
  Future<void> flow(WidgetTester tester, int ticks) async {
    for (var i = 0; i < ticks; i++) {
      detector.buffers += 24;
      await tester.pump(halfSecond);
    }
  }
}

void main() {
  group('start and stop', () {
    testWidgets('start asks for the microphone, sets the audio up once, and reports', (tester) async {
      final rig = Rig(inputs: [phone, lark, extMic]);
      await rig.session.start();
      expect(rig.platform.asked, 1);
      expect(rig.platform.began, 1);
      expect(rig.detector.preferred, [extMic.id], reason: 'System default prefers the External microphone');
      expect(rig.session.isRunning, isTrue);
      expect(
        rig.session.route,
        const AudioRoute(id: '27', label: 'External microphone', isExternal: true, kind: 'USB device'),
      );
      expect(rig.of<TimerStarted>().single, TimerStarted(route: rig.session.route, sampleRate: 48000));
      expect(rig.events.first, isA<TimerInputs>(), reason: 'the list is read first: System default needs it');
      expect(rig.of<TimerInputs>().last.inputs, [phone, lark, extMic]);
      rig.session.arm(beep: false, once: true);
      expect(rig.detector.armed, [(false, true)]);
      await rig.session.stop();
      expect(rig.session.isRunning, isFalse);
      expect(rig.detector.stopped, 1);
      expect(rig.platform.ended, 1);
      await rig.session.stop();
      expect(rig.detector.stopped, 1, reason: 'stop twice is one stop');
    });

    testWidgets("the shooter's pick is honoured over the External microphone", (tester) async {
      final rig = Rig(inputs: [phone, lark, extMic]);
      await rig.session.start(input: lark);
      expect(rig.detector.preferred, [lark.id]);
      expect(rig.session.route.label, 'LARK M2');
      await rig.session.stop();
    });

    testWidgets('permission refused: an error line, nothing started', (tester) async {
      final rig = Rig()..platform.granted = false;
      await rig.session.start();
      expect(rig.session.isRunning, isFalse);
      expect(rig.detector.started, 0);
      expect(rig.platform.began, 0);
      expect(rig.events, [
        const TimerError(
          'Microphone access is off. Open Settings > Apps > LIGOWSKY LAB > Permissions and turn Microphone on.',
        ),
      ]);
    });

    testWidgets('the capture cannot start: an error line, the focus is given back', (tester) async {
      final rig = Rig()..detector.failStart = true;
      await rig.session.start();
      expect(rig.session.isRunning, isFalse);
      expect(rig.session.lastError, 'The microphone could not start (No microphone input found.).');
      expect(rig.platform.ended, 1);
      rig.detector.failStart = false;
      await rig.session.start();
      expect(rig.session.isRunning, isTrue);
      expect(rig.session.lastError, isNull, reason: 'a good start clears the error');
      await rig.session.stop();
    });
  });

  group('gate A4 row 7: watchdog', () {
    testWidgets('a stall restarts the capture within 1 s, three times at most, then says so', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      await rig.session.start();
      await rig.flow(tester, 4); // 2 s of audio
      expect(rig.detector.rebuilt, 0);
      expect(rig.session.diagnostics.flowing, isTrue);

      // the input goes dead: no new buffers from here on
      await tester.pump(halfSecond);
      expect(rig.detector.rebuilt, 1, reason: 'one check without a new buffer (0.5 s) restarts');
      expect(rig.of<TimerRestarted>().single.reason, 'no audio, restart 1 of 3');
      expect(rig.platform.began, 1, reason: 'a restart does not set the audio up again');
      expect(rig.detector.started, 1);

      await tester.pump(const Duration(seconds: 1));
      expect(rig.detector.rebuilt, 2);
      await tester.pump(const Duration(seconds: 1));
      expect(rig.detector.rebuilt, 3);
      expect(rig.of<TimerNote>(), isEmpty);

      await tester.pump(const Duration(seconds: 1));
      expect(rig.detector.rebuilt, 3, reason: 'never a fourth restart');
      expect(rig.of<TimerNote>().single.message, startsWith('No audio is arriving from the external microphone.'));
      expect(rig.session.lastNote, isNotNull);
      expect(rig.session.diagnostics.line, contains('NO AUDIO · restarted 3x'));
      expect(rig.session.isRunning, isTrue, reason: 'the timer stays on, so a replugged receiver is heard again');

      await tester.pump(const Duration(seconds: 5));
      expect(rig.detector.rebuilt, 3);
      expect(rig.of<TimerNote>().length, 1, reason: 'said once');

      // audio comes back: five seconds of it clear the count
      await rig.flow(tester, 11);
      expect(rig.session.diagnostics.flowing, isTrue);
      expect(rig.session.diagnostics.restarts, 0);
      await tester.pump(halfSecond);
      expect(rig.detector.rebuilt, 4, reason: 'a new stall is handled again');
      await rig.session.stop();
    });

    testWidgets('a restart that fails stops the timer with an error', (tester) async {
      final rig = Rig();
      await rig.session.start();
      await rig.flow(tester, 2);
      rig.detector.failRebuild = true;
      await tester.pump(halfSecond);
      expect(rig.session.isRunning, isFalse);
      expect(rig.session.lastError, 'The microphone stopped (audio system error -3). Start the timer again.');
      expect(rig.platform.ended, 1);
    });
  });

  group('gate A4 row 5: plug and unplug', () {
    testWidgets('unplug falls back to the phone mic, plug in recovers; the audio is set up once', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      await rig.session.start(record: true);
      expect(rig.session.route.isReferenceReceiver, isTrue);
      rig.events.clear();

      // the receiver is pulled out
      rig.platform.inputs = [phone];
      rig.platform.controller.add(AudioPlatformEvent.devicesChanged);
      await tester.pump();
      expect(rig.detector.rebuilt, 0, reason: 'waits for the route to settle');
      await tester.pump(const Duration(milliseconds: 300));
      expect(rig.detector.rebuilt, 1);
      expect(rig.detector.preferred.last, '', reason: 'System default with no receiver: the detector picks');
      expect(rig.events, [
        const TimerInputs([phone]),
        const TimerRouteChanged(
          AudioRoute(id: '3', label: 'Phone microphone', isExternal: false, kind: 'built-in mic'),
        ),
        TimerRestarted(route: rig.session.route, sampleRate: 48000, reason: 'hardware change'),
      ]);
      expect(rig.session.isRunning, isTrue);
      expect(rig.session.isRecording, isTrue, reason: 'the same rate: the recording goes on in the same file');
      expect(rig.recorder.begun, 1);
      expect(rig.detector.taps.last, 41);

      // and put back
      rig.platform.inputs = [phone, extMic];
      rig.platform.controller.add(AudioPlatformEvent.devicesChanged);
      await tester.pump(const Duration(milliseconds: 300));
      expect(rig.detector.rebuilt, 2);
      expect(rig.detector.preferred.last, extMic.id);
      expect(rig.session.route.isReferenceReceiver, isTrue);

      expect(rig.platform.began, 1, reason: 'no re-application of the audio set-up while timing');
      expect(rig.detector.started, 1);
      expect(rig.session.lastError, isNull);
      await rig.session.stop();
    });

    testWidgets('an explicit pick stays the pick when the receiver is plugged in', (tester) async {
      final rig = Rig(inputs: [phone, lark]);
      await rig.session.start(input: lark);
      rig.platform.inputs = [phone, lark, extMic];
      rig.platform.controller.add(AudioPlatformEvent.devicesChanged);
      await tester.pump(const Duration(milliseconds: 300));
      expect(rig.detector.preferred.last, lark.id);
      await rig.session.stop();
    });

    testWidgets('a device event with the same inputs restarts nothing', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      await rig.session.start();
      rig.platform.controller.add(AudioPlatformEvent.devicesChanged); // Android reports the list once on registering
      await rig.flow(tester, 2);
      expect(rig.detector.rebuilt, 0);
      expect(rig.of<TimerRestarted>(), isEmpty);
      await rig.session.stop();
    });

    testWidgets('a new sample rate after the change closes the recording and opens a new one', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      await rig.session.start(record: true);
      rig.detector.rateAfterRebuild = 44100;
      rig.platform.inputs = [phone];
      rig.platform.controller.add(AudioPlatformEvent.devicesChanged);
      await tester.pump(const Duration(milliseconds: 300));
      expect(rig.recorder.finished, 1);
      expect(rig.recorder.begun, 2);
      expect(rig.recorder.sampleRate, 44100);
      expect(rig.session.sampleRate, 44100);
      expect(rig.detector.taps.last, 42);
      await rig.session.stop();
    });
  });

  group('gate A4 rows 6 and 10: call, background', () {
    testWidgets('a call stops the timer cleanly; Start works again', (tester) async {
      final rig = Rig();
      await rig.session.start(record: true);
      rig.platform.controller.add(AudioPlatformEvent.interrupted);
      await tester.pump();
      expect(rig.session.isRunning, isFalse);
      expect(rig.detector.stopped, 1);
      expect(rig.platform.ended, 1);
      expect(rig.recorder.finished, 1, reason: 'the recording is closed');
      expect(rig.session.lastError, 'Timing stopped by a call or alarm. Start the timer again.');
      await tester.pump(const Duration(seconds: 3));
      expect(rig.detector.rebuilt, 0, reason: 'no watchdog after the stop');
      await rig.session.start();
      expect(rig.session.isRunning, isTrue);
      expect(rig.session.lastError, isNull);
      await rig.session.stop();
    });

    testWidgets('leaving the screen stops the capture', (tester) async {
      final rig = Rig();
      await rig.session.start();
      rig.platform.controller.add(AudioPlatformEvent.background);
      await tester.pump();
      expect(rig.session.isRunning, isFalse);
      expect(rig.detector.stopped, 1);
      expect(rig.session.lastError, 'Timing stopped when the app left the screen. Start the timer to go on.');
    });

    testWidgets('events after a stop do nothing', (tester) async {
      final rig = Rig();
      await rig.session.start();
      await rig.session.stop();
      rig.events.clear();
      rig.platform.controller
        ..add(AudioPlatformEvent.interrupted)
        ..add(AudioPlatformEvent.devicesChanged);
      await tester.pump(const Duration(seconds: 1));
      expect(rig.events, isEmpty);
    });
  });

  group('round audio', () {
    testWidgets('recording starts with the timer; the tap is removed before the file is closed', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      rig.session.apply(
        TimerSettings()
          ..gateMode = CallGateMode.fixed
          ..gateDb = 95,
      );
      await rig.session.start(record: true, sessionName: '20261120-0930-MT');
      expect(rig.session.isRecording, isTrue);
      expect(rig.of<TimerStarted>().single.recording, '20261120-0930-MT.m4a');
      expect(rig.detector.taps.last, 41);
      expect(rig.recorder.meta['app'], 'LIGOWSKY-LAB');
      expect(rig.recorder.meta['session'], '20261120-0930-MT');
      expect(rig.recorder.meta['mic'], 'External microphone');
      expect((rig.recorder.meta['timer']! as Map<String, Object?>)['gateDb'], 95);
      expect((rig.recorder.meta['timer']! as Map<String, Object?>)['gateMode'], 'fixed');
      await rig.session.stop();
      expect(rig.recorder.tapsAtFinish.last, isNull, reason: 'nothing is written after the file is closed');
      expect(rig.session.isRecording, isFalse);
      expect(rig.events.last, const TimerRecordingSaved(name: 'round.m4a', seconds: 12, megabytes: 0.2));
      expect(rig.session.lastRecordingPath, '/tmp/round.m4a');
    });

    testWidgets('a recording that cannot start is a note; timing continues', (tester) async {
      final rig = Rig()..recorder.failBegin = true;
      await rig.session.start(record: true);
      expect(rig.session.isRunning, isTrue);
      expect(rig.session.isRecording, isFalse);
      expect(
        rig.session.lastNote,
        'Round audio could not start (the audio file could not be opened). Timing continues.',
      );
      await rig.session.stop();
    });
  });

  group('gate A4 row 12: audio check line', () {
    testWidgets('device, sample rate, channel, mode, tested or not', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      rig.detector
        ..inputChannels = 2
        ..activeChannel = 1;
      await rig.session.start();
      await rig.flow(tester, 2);
      expect(
        rig.session.diagnostics.line,
        'Audio in: External microphone (USB device) · 48 kHz · 2 ch, using ch 2 · receiving · raw input · '
        'This phone is not tested for timing',
      );
      expect(rig.of<TimerDiagnostics>().last.diagnostics, rig.session.diagnostics);
      await rig.session.stop();

      final d = AudioDiagnostics()
        ..label = 'Phone microphone'
        ..portType = 'built-in mic'
        ..rate = 48000
        ..channels = 1
        ..flowing = true
        ..mode = InputMode.text(InputMode.voiceRecognition)
        ..tested = false;
      expect(
        d.line,
        'Audio in: Phone microphone (built-in mic) · 48 kHz · 1 ch · receiving · '
        'voice recognition input (not raw) · This phone is not tested for timing',
      );
      d
        ..mode = InputMode.text(InputMode.unprocessed)
        ..tested = true;
      expect(d.line, endsWith('receiving · raw input · tested phone'));
      expect(InputMode.text(-1), 'input mode unknown');
    });

    test('no phone is on the tested list before A8; a listed phone needs the External microphone', () {
      expect(TestedPhones.models, isEmpty);
      expect(TestedPhones.isTested(model: 'Any Phone', isReferenceReceiver: true), isFalse);
    });
  });

  group('phase A8 (finding F1): the docs/performance.md intervals', () {
    testWidgets('timer.start runs from the granted microphone to the first level reading, once', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      await rig.session.start();
      expect(rig.marks.log, ['begin timer.start'], reason: 'still open: no level reading yet');
      rig.detector.onLevel?.call(-30, -20);
      rig.detector.onLevel?.call(-31, -21);
      expect(rig.marks.log, ['begin timer.start', 'end timer.start'], reason: 'ended by the first reading only');
      await rig.session.stop();
      expect(rig.marks.log, hasLength(2));
    });

    testWidgets('timer.start is closed by a stop, a failure or a refusal, and is not opened by a refusal', (
      tester,
    ) async {
      final stopped = Rig();
      await stopped.session.start();
      await stopped.session.stop();
      expect(stopped.marks.log, ['begin timer.start', 'end timer.start']);

      final failed = Rig()..detector.failStart = true;
      await failed.session.start();
      expect(failed.marks.log, ['begin timer.start', 'end timer.start']);

      final refused = Rig()..platform.granted = false;
      await refused.session.start();
      expect(refused.marks.log, isEmpty, reason: 'the permission dialog is not part of the budget');
    });

    testWidgets('timer.restart spans each rebuild of the capture', (tester) async {
      final rig = Rig(inputs: [phone, extMic]);
      await rig.session.start();
      rig.detector.onLevel?.call(-30, -20);
      await rig.flow(tester, 4);
      await tester.pump(halfSecond); // the input goes dead: one restart
      expect(rig.detector.rebuilt, 1);
      expect(rig.marks.log, ['begin timer.start', 'end timer.start', 'begin timer.restart', 'end timer.restart']);
      await rig.session.stop();

      final failing = Rig(inputs: [phone, extMic]);
      await failing.session.start();
      failing.detector.onLevel?.call(-30, -20);
      failing.detector.failRebuild = true;
      await failing.flow(tester, 4);
      await tester.pump(halfSecond);
      expect(failing.session.isRunning, isFalse);
      expect(failing.marks.log.where((l) => l.endsWith('timer.restart')), [
        'begin timer.restart',
        'end timer.restart',
      ], reason: 'a failed rebuild closes its interval too');
    });

    test('the app uses the Dart timeline by default', () {
      final s = TimerSession(detector: FakeDetector(), recorder: FakeRecorder(), platform: FakePlatform());
      expect(s.marks, isA<TimelineMarks>());
      const TimelineMarks().begin('timer.start')(); // begins and ends without a timeline attached
    });
  });
}
