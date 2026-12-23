// Gate A8 row 3 (on this PC) and the rules of the reviewed tested-phone list (lib/src/tested_phones.dart).
// The screenshot of row 3 on a real phone off the list stays open (docs/android/device-checklist.md).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/trap_audio.dart';

import 'support/fakes.dart';

/// The repository root, from `ligowsky_flutter/packages/trap_audio`.
final repo = Directory('../../..').absolute.uri.normalizePath().toFilePath();

void main() {
  group('the reviewed list', () {
    test('has a review date, a reviewer and a source', () {
      expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(TestedPhoneList.reviewed), isTrue);
      expect(DateTime.tryParse(TestedPhoneList.reviewed), isNotNull);
      expect(TestedPhoneList.reviewer, isNotEmpty);
      expect(TestedPhoneList.source, contains('docs/android/gates/A8'));
    });

    test(
      'every listed phone has its signed checklist: 18 of 18 with the receiver, the regression table, a signed line',
      () {
        final seen = <String>{};
        for (final p in TestedPhoneList.phones) {
          expect(seen.add(p.model), isTrue, reason: '${p.model} is listed twice');
          expect(p.model.trim(), p.model);
          expect(p.model, contains(' '), reason: 'MANUFACTURER MODEL, as the plugin reports it');
          expect(p.checklist, startsWith('docs/android/gates/A8/phones/'));
          final file = File('$repo${p.checklist}');
          expect(file.existsSync(), isTrue, reason: '${p.checklist} is missing: never list a phone without it');
          final text = file.readAsStringSync();
          expect(text, contains(p.model));
          expect(text, contains('18 of 18'));
          expect(text, contains('External microphone'));
          expect(text, contains('Regression fixtures'));
          expect(text, contains("Owner's sign-off: ${p.signed}"));
          expect(DateTime.parse(p.signed).isAfter(DateTime.parse(TestedPhoneList.reviewed)), isFalse);
        }
      },
    );

    test('today no phone is certified, so the list is empty', () {
      // Gate A8 rows 1 and 2 are open (docs/android/gates/A8.md). When the first phone is signed, this test is the
      // one to change, in the same edit as the list.
      expect(TestedPhoneList.phones, isEmpty);
      expect(TestedPhones.models, isEmpty);
    });
  });

  group('gate A8 row 3 (on this PC): a phone off the list', () {
    testWidgets('shows "This phone is not tested for timing" and still times every target', (tester) async {
      final detector = FakeDetector()..defaultRoute = extMic.id;
      final platform = FakePlatform()
        ..inputs = [phone, extMic]
        ..model = 'Unlisted Phone X1';
      final recorder = FakeRecorder()..detector = detector;
      final events = <TimerEvent>[];
      final session = TimerSession(detector: detector, recorder: recorder, platform: platform)..onEvent = events.add;

      await session.start();
      for (var i = 0; i < 2; i++) {
        detector.buffers += 24;
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(session.isRunning, isTrue);
      expect(session.route.label, 'External microphone', reason: 'the reference receiver is used on any phone');
      expect(session.diagnostics.line, endsWith('This phone is not tested for timing'));
      expect(session.diagnostics.tested, isFalse);
      expect(events.whereType<TimerError>(), isEmpty, reason: 'not tested is a line, never an error');

      // Timing works as on a listed phone: armed, a first shot and a target come through unchanged.
      session.arm(beep: false, once: true);
      detector.onFirstShot?.call(412.5);
      detector.onTarget?.call(412.5, 598.25, 92);
      expect(events.whereType<TimerFirstShot>().single.ms, 412.5);
      expect(
        events.whereType<TimerTargetTimed>().single.target,
        const TimedTarget(firstMs: 412.5, secondMs: 598.25, callDb: 92),
      );
      await session.stop();
      expect(session.isRunning, isFalse);
    });

    test('a listed model needs the External microphone; an unlisted model is never tested', () {
      expect(TestedPhones.isTested(model: 'Unlisted Phone X1', isReferenceReceiver: true), isFalse);
      expect(TestedPhones.isTested(model: 'Unlisted Phone X1', isReferenceReceiver: false), isFalse);
      for (final p in TestedPhoneList.phones) {
        expect(TestedPhones.isTested(model: p.model, isReferenceReceiver: true), isTrue);
        expect(TestedPhones.isTested(model: p.model, isReferenceReceiver: false), isFalse);
      }
    });
  });
}
