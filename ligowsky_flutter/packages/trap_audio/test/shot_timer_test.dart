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
      expect(c.minRtMs, 150);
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

    test('testDJIReceiverIsRecognised', () {
      expect(ReferenceReceiver.matches(label: 'DJI MIC MINI', isExternal: true), isTrue);
      expect(ReferenceReceiver.matches(label: 'dji mic mini 2 RX', isExternal: true), isTrue);
      // What Android shows for the receiver on the owner's phones. Other makers use the same words, so with no
      // maker name it is not taken for the DJI.
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: true), isFalse);
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: false), isFalse);
      expect(
        ReferenceReceiver.matches(label: 'DJI MIC MINI', isExternal: false),
        isFalse,
        reason: 'only an external input',
      );
      expect(ReferenceReceiver.matches(label: 'iPhone Microphone', isExternal: false), isFalse);
      expect(ReferenceReceiver.matches(label: 'Wireless GO II RX', isExternal: true), isFalse);
      expect(const AudioRoute(id: 'u', label: 'DJI MIC MINI', isExternal: true).isReferenceReceiver, isTrue);
      expect(AudioInput.systemDefault.isReferenceReceiver, isFalse);
    });

    test('the maker name the receiver reports decides, when there is one', () {
      const maker = 'DJI Technology Co., Ltd.';
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: true, maker: maker), isTrue);
      expect(ReferenceReceiver.matches(label: 'Some Receiver', isExternal: true, maker: 'dji'), isTrue);
      expect(
        ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: true, maker: 'Other Audio Co.'),
        isFalse,
        reason: "another brand's receiver with the same product name is not the DJI",
      );
      expect(ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: false, maker: maker), isFalse);
      expect(
        ReferenceReceiver.matches(label: 'Wireless Mic Rx', isExternal: true, maker: '  '),
        isFalse,
        reason: 'a blank maker name leaves the device name to decide, and this one does not say DJI',
      );
      expect(
        ReferenceReceiver.matches(label: 'DJI MIC MINI', isExternal: true, maker: '  '),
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
        reason: 'a receiver known only by the generic product name is never shown as tested',
      );
      const input = AudioInput(id: '9', label: 'Wireless Mic Rx', isExternal: true, maker: maker);
      expect(input.isReferenceReceiver, isTrue);
      expect(
        const AudioRoute(id: '9', label: 'Wireless Mic Rx', isExternal: true, maker: 'Other').isReferenceReceiver,
        isFalse,
      );
    });

    test('an input is shown with its maker name, any brand', () {
      expect(
        const AudioInput(id: '1', label: 'Wireless GO II RX', isExternal: true, maker: 'RODE').displayName,
        'RODE Wireless GO II RX',
      );
      expect(
        const AudioInput(id: '1', label: 'RODE Wireless GO', isExternal: true, maker: 'Rode').displayName,
        'RODE Wireless GO',
      );
      expect(const AudioRoute(id: '1', label: 'Phone microphone', isExternal: false).displayName, 'Phone microphone');
    });

    test('the audio check line names the maker beside the kind', () {
      final d = AudioDiagnostics()
        ..label = 'Wireless GO II RX'
        ..portType = 'USB device'
        ..maker = 'RODE'
        ..rate = 48000
        ..channels = 1
        ..flowing = true;
      expect(d.line, 'Audio in: Wireless GO II RX (USB device, by RODE) · 48 kHz · 1 ch · receiving');
      d.maker = '';
      expect(d.line, 'Audio in: Wireless GO II RX (USB device) · 48 kHz · 1 ch · receiving');
    });

    test('testSystemDefaultPrefersTheDJIReceiver', () {
      const phone = AudioInput(id: 'built-in', label: 'iPhone Microphone', isExternal: false);
      const lark = AudioInput(id: 'usb-lark', label: 'LARK M2', isExternal: true);
      const dji = AudioInput(id: 'usb-dji', label: 'DJI MIC MINI', isExternal: true);
      const any = AudioInput.systemDefault;
      expect(
        ReferenceReceiver.inputId(any, among: [phone, lark, dji]),
        'usb-dji',
        reason: 'DJI beats another receiver',
      );
      expect(ReferenceReceiver.inputId(any, among: [phone, lark]), '', reason: "no DJI: the detector's own rule");
      expect(ReferenceReceiver.inputId(any, among: []), '');
      expect(
        ReferenceReceiver.inputId(lark, among: [phone, lark, dji]),
        'usb-lark',
        reason: "the shooter's choice is honoured",
      );
      expect(ReferenceReceiver.inputId(phone, among: [phone, dji]), 'built-in');
    });

    test('testAudioCheckLine', () {
      final d = AudioDiagnostics()
        ..label = 'DJI MIC MINI'
        ..portType = 'USBAudio'
        ..isReferenceReceiver = true
        ..rate = 48000
        ..channels = 2
        ..activeChannel = 1
        ..flowing = true;
      expect(d.line, 'Audio in: DJI Mic Mini 2 receiver (USBAudio) · 48 kHz · 2 ch, using ch 1 · receiving');
      d
        ..label = 'iPhone Microphone'
        ..portType = 'MicrophoneBuiltIn'
        ..isReferenceReceiver = false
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
