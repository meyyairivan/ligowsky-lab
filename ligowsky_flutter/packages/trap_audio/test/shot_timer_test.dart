// Twin of Packages/ShotTimer/Tests/ShotTimerTests/ShotTimerTests.swift: same tests, same names.
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_audio/trap_audio.dart';

import 'support/fakes.dart';

void main() {
  group('ShotTimerTests', () {
    test('testSettingsMapToDetectorConfig', () {
      final s = TimerSettings()
        ..callDb = 80
        ..shotDb = 110
        ..gateDb = 70;
      final c = s.detectorConfig;
      expect(c.callDb, 80);
      expect(c.shotDb, 110);
      expect(c.gateDb, 70);
      expect(c.minRtMs, 149);
      expect(RejectReason.fromWire(Reject.loudVoice.wire), RejectReason.loudVoice);
      expect(AudioInput.systemDefault.id, '');
    });

    test('testEventsFlowFromDetectorCallbacks', () {
      final det = FakeDetector(), rec = FakeRecorder();
      final session = TimerSession(detector: det, recorder: rec, platform: FakePlatform());
      final events = <TimerEvent>[];
      session.onEvent = events.add;
      det.onFirstShot?.call(612.5);
      det.onTarget?.call(612.5, 1034.0, 91.2);
      det.onReject?.call(Reject.click);
      det.onLevel?.call(88, 101);
      expect(events, const [
        TimerFirstShot(612.5),
        TimerTargetTimed(TimedTarget(firstMs: 612.5, secondMs: 1034.0, callDb: 91.2)),
        TimerRejected(RejectReason.click),
        TimerLevel(voiceDb: 88, peakDb: 101),
      ]);
      expect(session.voiceDb, 88);
      session.apply(TimerSettings()..echoMs = 90);
      expect(det.config.echoMs, 90);
      expect(session.isRunning, isFalse);
      session.arm(beep: false, once: true);
      expect(det.armed, isEmpty, reason: 'arming is ignored while not running');
    });

    test('testExtMicReceiverIsRecognised', () {
      expect(ReferenceReceiver.matches(label: 'External microphone', isExternal: true), isTrue);
      expect(ReferenceReceiver.matches(label: 'External microphone RX', isExternal: true), isTrue);
      // What Android shows for the receiver on the owner's phones. Other makers use the same words, so with no
      // maker name it is not taken for the receiver.
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: true), isTrue);
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: false), isFalse);
      expect(
        ReferenceReceiver.matches(label: 'External microphone', isExternal: false),
        isFalse,
        reason: 'only an external input',
      );
      expect(ReferenceReceiver.matches(label: 'iPhone Microphone', isExternal: false), isFalse);
      expect(ReferenceReceiver.matches(label: 'Wireless GO II RX', isExternal: true), isFalse);
      expect(const AudioRoute(id: 'u', label: 'External microphone', isExternal: true).isReferenceReceiver, isTrue);
      expect(AudioInput.systemDefault.isReferenceReceiver, isFalse);
    });

    test('the device name or the maker name carrying "mic" makes the receiver', () {
      const maker = 'Maker Co., Ltd.';
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: true, maker: maker), isTrue);
      expect(ReferenceReceiver.matches(label: 'Some Receiver', isExternal: true, maker: 'Mic Maker'), isTrue);
      expect(
        ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: true, maker: 'Other Audio Co.'),
        isTrue,
        reason: 'option B1: any external input with "mic" in its name is taken for the receiver',
      );
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: false, maker: maker), isFalse);
      expect(
        ReferenceReceiver.matches(label: 'Wireless GO II RX', isExternal: true, maker: '  '),
        isFalse,
        reason: 'no "mic" in the device name or the maker name',
      );
      expect(
        ReferenceReceiver.matches(label: 'External microphone', isExternal: true, maker: '  '),
        isTrue,
        reason: 'a blank maker name leaves the device name to decide',
      );
      expect(
        TestedPhones.isTested(
          model: TestedPhones.models.isEmpty ? 'any phone' : TestedPhones.models.first,
          isReferenceReceiver: const AudioInput(
            id: '9',
            label: 'Wireless Mic Rx',
            isExternal: true,
          ).isReferenceReceiver,
        ),
        isFalse,
        reason: 'no phone is on the tested list yet, so a receiver is never shown as tested',
      );
      const input = AudioInput(id: '9', label: 'Wireless Mic Rx', isExternal: true, maker: maker);
      expect(input.isReferenceReceiver, isTrue);
      expect(
        const AudioRoute(id: '9', label: 'Wireless Mic Rx', isExternal: true, maker: 'Other').isReferenceReceiver,
        isTrue,
      );
    });

    test('an external input is shown as "External microphone", whatever its maker or name', () {
      expect(
        const AudioInput(id: '1', label: 'Wireless GO II RX', isExternal: true, maker: 'RODE').displayName,
        'External microphone',
      );
      expect(
        const AudioRoute(id: '9', label: 'External microphone', isExternal: true).displayName,
        'External microphone',
      );
      expect(const AudioRoute(id: '1', label: 'Phone microphone', isExternal: false).displayName, 'Phone microphone');
    });

    test('the audio check line names no maker and no product', () {
      final d = AudioDiagnostics()
        ..label = 'Wireless GO II RX'
        ..portType = 'USB device'
        ..maker = 'RODE'
        ..isExternal = true
        ..rate = 48000
        ..channels = 1
        ..flowing = true;
      expect(d.line, 'Audio in: External microphone (USB device) · 48 kHz · 1 ch · receiving');
    });

    test('testSystemDefaultPrefersTheExtMicReceiver', () {
      const phone = AudioInput(id: 'built-in', label: 'iPhone Microphone', isExternal: false);
      const lark = AudioInput(id: 'usb-lark', label: 'LARK M2', isExternal: true);
      const extMic = AudioInput(id: 'usb-ext-mic', label: 'External microphone', isExternal: true);
      const any = AudioInput.systemDefault;
      expect(
        ReferenceReceiver.inputId(any, among: [phone, lark, extMic]),
        'usb-ext-mic',
        reason: 'receiver beats another receiver',
      );
      expect(ReferenceReceiver.inputId(any, among: [phone, lark]), '', reason: "no receiver: the detector's own rule");
      expect(ReferenceReceiver.inputId(any, among: []), '');
      expect(
        ReferenceReceiver.inputId(lark, among: [phone, lark, extMic]),
        'usb-lark',
        reason: "the shooter's choice is honoured",
      );
      expect(ReferenceReceiver.inputId(phone, among: [phone, extMic]), 'built-in');
    });

    test('testAudioCheckLine', () {
      final d = AudioDiagnostics()
        ..label = 'External microphone'
        ..portType = 'USBAudio'
        ..isReferenceReceiver = true
        ..isExternal = true
        ..rate = 48000
        ..channels = 2
        ..activeChannel = 1
        ..flowing = true;
      expect(d.line, 'Audio in: External microphone (USBAudio) · 48 kHz · 2 ch, using ch 1 · receiving');
      d
        ..label = 'iPhone Microphone'
        ..portType = 'MicrophoneBuiltIn'
        ..isReferenceReceiver = false
        ..isExternal = false
        ..rate = 44100
        ..channels = 1
        ..flowing = false
        ..restarts = 2;
      expect(d.line, 'Audio in: iPhone Microphone (MicrophoneBuiltIn) · 44.1 kHz · 1 ch · NO AUDIO · restarted 2x');
      d.portType = 'AVAudioSessionPortUSBAudio';
      expect(d.line, contains('(USBAudio)'), reason: 'prefix stripped like the page did');
    });

    test('testRecordingToShareWithoutFile', () {
      final session = TimerSession(detector: FakeDetector(), recorder: FakeRecorder(), platform: FakePlatform());
      final events = <TimerEvent>[];
      session.onEvent = events.add;
      expect(session.recordingToShare(), isNull);
      expect(events.length, 1);
      expect(session.lastError, isNotNull);
    });
  });
}
