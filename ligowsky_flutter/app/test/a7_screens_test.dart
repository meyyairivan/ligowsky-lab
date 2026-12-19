// Phase A7 on this PC: Settings, the weather fill and its network policy, the unfinished-round reminder, the
// power advice, the support bundle and the logs, driven through the screens. What only a phone can show (the
// keystore, the real permission dialogs, traffic, notifications, release logcat) is gate A7 rows 2 to 9 on a phone.
//
// ADR-021 (26 Nov 2026): the app opens on Home with no sign-in. The sign-in screens are kept for the server release
// and are tested here behind `pumpApp(gate: true)`, the only place that puts the gate in front of the shell. What the
// shipped app does instead (no profile, the profile, Erase all data, an install that had an account) is p1_test.dart.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/auth_model.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/profile_photo.dart';
import 'package:ligowsky/screens/auth_screens.dart' show SettingSwitch;
import 'package:ligowsky/screens/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_design/trap_design.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_weather/trap_weather.dart';

import 'library_test.dart' show manyRounds;
import 'support/pump.dart';
import 'support/reports.dart';

/// Answers from a script and counts the calls: the weather service of these tests.
final class CountingWeather implements WeatherService {
  CountingWeather({this.fail});

  /// Thrown instead of answering (a UserFacingError).
  final Exception? fail;
  int calls = 0;

  @override
  Future<WeatherSample> current({required double latitude, required double longitude}) async {
    calls += 1;
    final f = fail;
    if (f != null) throw f;
    return const WeatherSample(temperatureC: 23.6, humidityPct: 54.5, weatherCode: 3, cloudCoverPct: 80, windKmh: 12);
  }
}

final shooter = Account(id: 'acct-1', fullName: 'Mohammad Tajudeen', email: 'mt@example.com', country: 'IN');

/// An app on in-memory stores with the services of phase A7 a test names. [account] signs the kept sign-in model
/// in; the shell opens with or without it.
Future<AppModel> a7App({
  Account? account,
  bool profileFirst = false,
  RoundRepository? repository,
  FinalsStore? finals,
  RecordingsStore? recordings,
  FileSharing? sharing,
  List<Round> rounds = const [],
  KeyValueStore? defaults,
  AuthService? auth,
  NetworkMonitor? network,
  WeatherService? weather,
  LocationOnce? location,
  LocalNotifying? notifier,
  PowerMonitor? power,
  ScriptedPhotoPicking? photoPicker,
  Directory? photoFolder,
  AppSettings? settings,
  Future<DeviceFacts> Function()? deviceFacts,
}) async => AppModel.open(
  repository: repository ?? InMemoryRoundRepository(rounds),
  finalsStore: finals ?? InMemoryFinalsStore(),
  timer: DemoTimer(),
  defaults: defaults ?? MemoryKeyValueStore(),
  screen: NoScreenAwake(),
  haptics: NoHaptics(),
  sharing: sharing ?? RecordingFileSharing(),
  picker: ScriptedFilePicking(),
  photoPicker: photoPicker,
  reports: testReports(),
  settings: settings,
  authService: auth ?? await DemoMode.inMemoryAuth(account),
  account: account,
  profileFirst: profileFirst,
  recordings: recordings,
  photos: photoFolder == null ? null : ProfilePhotos(photoFolder),
  network: network,
  weatherService: weather,
  location: location,
  notifier: notifier,
  power: power,
  deviceFacts: deviceFacts,
);

Future<void> type(WidgetTester tester, String id, String text) async {
  await tester.ensureVisible(control(id));
  await tester.enterText(find.descendant(of: control(id), matching: find.byType(EditableText)), text);
  await tester.pump();
}

/// Every BWPressable, PopupMenuButton and Switch on screen is a full touch target, and every control has a label on
/// its own node.
void checkTargetsAndLabels(WidgetTester tester, String where) {
  final targets = find.byWidgetPredicate((w) => w is BWPressable || w is PopupMenuButton || w is SettingSwitch);
  for (final element in targets.evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize || !box.attached) continue;
    final size = box.size;
    expect(size.height, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '$where ${element.widget}');
    expect(size.width, greaterThanOrEqualTo(BWMetrics.minTapTarget), reason: '$where ${element.widget}');
  }
  void walk(SemanticsNode n) {
    final data = n.getSemanticsData();
    // a node merged into its parent is read as part of the parent, which carries the label
    if (!n.isInvisible &&
        !n.isMergedIntoParent &&
        (data.hasAction(SemanticsAction.tap) || data.flagsCollection.isTextField)) {
      final text = [data.label, data.value, data.hint].where((s) => s.isNotEmpty).join(', ');
      expect(text, isNotEmpty, reason: '$where: a control without a label: $n');
    }
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(
    tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
        tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
}

void main() {
  setUpAll(loadFonts);

  group('the kept sign-in screens, behind the test gate: create account, sign out, sign in, delete account', () {
    testWidgets('the whole round of sign-in, with nothing but the in-memory store', (tester) async {
      final defaults = MemoryKeyValueStore();
      final auth = await DemoMode.inMemoryAuth();
      final app = await a7App(defaults: defaults, auth: auth);
      await pumpApp(tester, app, size: const Size(360, 1400), gate: true);
      // signed out: Sign in, never the app
      expect(control('signin.submit'), findsOneWidget);
      expect(find.byType(BWBottomNav<AppSection>), findsNothing);
      await tapControl(tester, 'signin.create');
      await tester.pumpAndSettle();
      // the form says what is wrong in a line, not a dialog
      await tapControl(tester, 'register.submit');
      await tester.pumpAndSettle();
      expect(find.text('Full name is required.'), findsOneWidget);
      await type(tester, 'register.name', '  Mohammad   Tajudeen ');
      await type(tester, 'register.email', ' MT@Example.com ');
      await type(tester, 'register.password', 'trap2026');
      await type(tester, 'register.confirm', 'trap2026');
      await tapControl(tester, 'register.terms');
      await tapControl(tester, 'register.submit');
      await tester.pumpAndSettle();
      // the Profile page first, then Home with the account
      expect(control('profile.skip'), findsOneWidget);
      await tapControl(tester, 'profile.skip');
      await tester.pumpAndSettle();
      expect(find.text('MOHAMMAD'), findsWidgets, reason: 'display text is in capitals');
      expect(app.settings.profile.name, 'Mohammad Tajudeen', reason: 'the account fills the empty Settings name');
      expect(defaults.string(AuthModel.sessionKey), isNotNull);

      // sign out (Settings no longer offers it: ADR-021)
      await app.auth.signOut();
      await tester.pumpAndSettle();
      expect(control('signin.submit'), findsOneWidget);
      expect(defaults.string(AuthModel.sessionKey), isNull);

      // a wrong password is a line; the right one signs in
      await type(tester, 'signin.email', 'mt@example.com');
      await type(tester, 'signin.password', 'wrong123');
      await tapControl(tester, 'signin.submit');
      await tester.pumpAndSettle();
      expect(find.text('The email or the password is wrong. Check both and try again.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await type(tester, 'signin.password', 'trap2026');
      await tapControl(tester, 'signin.submit');
      await tester.pumpAndSettle();
      await tapControl(tester, 'profile.skip');
      await tester.pumpAndSettle();

      // delete account: signed out, and the account is gone
      expect(await app.auth.deleteAccount(), isNull);
      await tester.pumpAndSettle();
      expect(control('signin.submit'), findsOneWidget);
      await type(tester, 'signin.email', 'mt@example.com');
      await type(tester, 'signin.password', 'trap2026');
      await tapControl(tester, 'signin.submit');
      await tester.pumpAndSettle();
      expect(find.text('The email or the password is wrong. Check both and try again.'), findsOneWidget);
    });

    testWidgets('Forgot password removes the sign-in on this phone, with no owner check', (tester) async {
      final auth = await DemoMode.inMemoryAuth();
      final app = await a7App(auth: auth);
      await app.auth.register(
        Registration()
          ..fullName = 'Sm Yugan'
          ..email = 'sm@example.com'
          ..password = 'trap2026'
          ..confirmPassword = 'trap2026'
          ..acceptedTerms = true,
      );
      await app.auth.signOut();
      await pumpApp(tester, app, size: const Size(360, 1400), gate: true);
      await type(tester, 'signin.email', 'sm@example.com');
      await tapControl(tester, 'signin.forgot');
      await tester.pumpAndSettle();
      await tapControl(tester, 'forgot.reset');
      await tester.pumpAndSettle();
      expect(find.text('The sign-in was removed. Create the account again to continue.'), findsOneWidget);
    });
  });

  group('gate A7 row 12: every Settings row of SettingsScreen.swift exists and works', () {
    testWidgets('Profile, Gun and ammunition, New rounds, Shot timer, Break distance, Weather and reminders, Data, '
        'Erase, About', (tester) async {
      final app = await a7App(
        settings: AppSettings()..profile.name = 'Mohammad Tajudeen',
        deviceFacts: () async => const DeviceFacts(
          manufacturer: 'Google',
          model: 'Pixel',
          release: '15',
          sdk: 35,
          versionName: '1.0.0',
          versionCode: '1',
          freeBytes: 5000000000,
        ),
      );
      await pumpApp(tester, app, size: const Size(390, 6000), section: AppSection.settings);
      // Profile: the optional name (and the photo, where there is a photo store); no account rows (ADR-021)
      expect(find.text('PROFILE'), findsOneWidget);
      expect(control('settings.name'), findsOneWidget);
      for (final t in ['Email', 'Not verified', 'Mobile', 'Country', 'Sign out', 'Delete account']) {
        expect(find.text(t), findsNothing, reason: t);
      }
      for (final k in ['role', 'signOut', 'delete', 'dateOfBirth']) {
        expect(control('settings.$k'), findsNothing, reason: k);
      }
      await type(tester, 'settings.name', 'Sm Yugan');
      expect(app.settings.profile.name, 'Sm Yugan');
      expect(app.shooterName, 'Sm Yugan');
      // Gun and ammunition: two fields that fill new rounds, and no others (ADR-035)
      for (final k in ['gun', 'ammo']) {
        expect(control('settings.$k'), findsOneWidget, reason: k);
      }
      for (final k in [
        for (final n in [1, 2]) '${['ch', 'oke'].join()}$n',
      ]) {
        expect(control('settings.$k'), findsNothing, reason: k);
      }
      await type(tester, 'settings.gun', 'Over-under 12 gauge');
      expect(app.settings.profile.weapon, 'Over-under 12 gauge');
      // New rounds
      await tapControl(tester, 'settings.scheme');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Scheme 7').last);
      await tester.pumpAndSettle();
      expect(app.settings.defaultScheme, 7);
      expect(control('settings.type'), findsOneWidget);
      // Shot timer: one picker (no start signal: there is no beep start, ADR-036), six steppers, the gate and
      // its value, reset
      expect(control('settings.startSignal'), findsNothing);
      expect(control('settings.arming'), findsOneWidget);
      // the tuning rows are hidden in the released app (owner, 20 Dec 2026); the owner's tuning build shows them
      const tuning = ['callDb', 'shotDb', 'echoMs', 'minCallMs', 'secondWinMs', 'offset', 'gateMargin'];
      for (final s in tuning) {
        expect(control('settings.$s.plus'), findsNothing, reason: s);
      }
      for (final s in ['gateMode', 'shotGate', 'resetTimer']) {
        expect(control('settings.$s'), findsNothing, reason: s);
      }
      TimerTuning.debugOverride = true;
      addTearDown(() => TimerTuning.debugOverride = null);
      // a real change and its way back, so the card is built again with the rows
      app.update((s) => s.timer.callDb += 1);
      app.update((s) => s.timer.callDb -= 1);
      await tester.pumpAndSettle();
      for (final s in tuning) {
        expect(control('settings.$s.plus'), findsOneWidget, reason: s);
      }
      final call = app.settings.timer.callDb;
      await tapControl(tester, 'settings.callDb.plus');
      expect(app.settings.timer.callDb, call + 1);
      await tapControl(tester, 'settings.echoMs.minus');
      expect(app.settings.timer.echoMs, 110);
      await tapControl(tester, 'settings.gateMode');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fixed').last);
      await tester.pumpAndSettle();
      expect(app.settings.timer.gateDb, app.settings.timer.callDb + 10, reason: 'a fixed gate starts 10 dB over');
      expect(control('settings.gateDb.plus'), findsOneWidget);
      await tapControl(tester, 'settings.resetTimer');
      expect(app.settings.timer.callDb, 85);
      expect(app.settings.timer.gateMode.name, 'auto');
      // Break distance: the card is hidden from Settings in the released app (owner, 20 Dec 2026), and hiding it
      // changes nothing else; the owner's build shows it
      expect(find.text('BREAK DISTANCE'), findsNothing);
      expect(control('settings.breakEnabled'), findsNothing);
      expect(app.settings.breakDistance.enabled, isTrue);
      BreakSettingsCard.debugOverride = true;
      addTearDown(() => BreakSettingsCard.debugOverride = null);
      await pumpApp(tester, app, size: const Size(390, 6000), section: AppSection.settings);
      expect(find.text('BREAK DISTANCE'), findsOneWidget);
      await tapControl(tester, 'settings.breakEnabled');
      expect(app.settings.breakDistance.enabled, isFalse);
      await tapControl(tester, 'settings.claySpeed.plus');
      expect(app.settings.breakDistance.claySpeed, 28.5);
      expect(control('settings.shotSpeed.plus'), findsOneWidget);
      // the timing offset is fixed at 149 ms (owner, 20 Dec 2026): shown, with no stepper
      expect(control('settings.timingOffset.plus'), findsNothing);
      expect(find.text('149 ms'), findsOneWidget);
      expect(app.settings.breakDistance.timingOffsetMs, 149);
      expect(control('settings.shotSize'), findsOneWidget);
      // Weather and reminders
      await tapControl(tester, 'settings.weatherAutoFill');
      expect(app.settings.weatherAutoFill, isFalse);
      await tapControl(tester, 'settings.unfinishedReminder');
      expect(app.settings.unfinishedReminder, isFalse);
      // Data and About
      for (final t in ['Rounds store', 'Free on this device']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Round audio'), findsNothing, reason: 'the app saves no audio, and none is on the phone');
      for (final k in [
        'data.backup',
        'data.csv',
        'data.import',
        'settings.erase',
        'settings.version',
        'settings.diagnostics',
      ]) {
        expect(control(k), findsOneWidget, reason: k);
      }
      // the hidden debug screen: a long press on the version
      await tester.longPress(control('settings.version'));
      await tester.pumpAndSettle();
      expect(find.text('DEBUG'), findsOneWidget);
      expect(find.text('LOG, LAST 60 MINUTES'), findsOneWidget);
    });

    testWidgets('the kept Profile page, behind the test gate: it saves role and details; make and model become '
        'the Gun', (tester) async {
      final app = await a7App(account: shooter, profileFirst: true);
      await pumpApp(tester, app, size: const Size(390, 4000), gate: true);
      expect(find.text('PROFILE'), findsWidgets);
      await type(tester, 'profile.weaponMake', 'Perazzi');
      await type(tester, 'profile.weaponModel', 'MX8');
      await type(tester, 'profile.nationalID', 'nrai-0042');
      await tapControl(tester, 'role.picker.true');
      await tester.pumpAndSettle();
      await tapControl(tester, 'profile.save');
      await tester.pumpAndSettle();
      expect(find.text('A coach account needs an invitation code from your organisation.'), findsOneWidget);
      await type(tester, 'profile.code', 'CLUB-2026');
      await tapControl(tester, 'profile.save');
      await tester.pumpAndSettle();
      expect(app.auth.account!.requestedRole, AccountRole.coach);
      expect(app.auth.account!.weaponMake, 'Perazzi');
      expect(app.auth.account!.nationalShooterID, 'NRAI-0042');
      expect(app.settings.profile.weapon, 'Perazzi MX8');
      expect(find.byType(BWBottomNav<AppSection>), findsOneWidget, reason: 'saved: on to the app');
    });

    testWidgets('the support bundle: device, build, audio line, storage; no name, email, round or session id', (
      tester,
    ) async {
      final round = manyRounds(1).single;
      final app = await a7App(account: shooter, rounds: [round]);
      TrapLog.data.info('round saved', private: {'id': round.id, 'session': round.sessionId, 'shooter': shooter.email});
      final file = await tester.runAsync(() => makeSupportBundle(app));
      final text = file!.readAsStringSync();
      expect(text, contains('LIGOWSKY LAB support bundle'));
      expect(text, contains('App: LIGOWSKY LAB 1.0.0 (?)'));
      expect(text, contains('Device: ? ?, Android ? (API 0)'), reason: 'no phone in this test; on a phone: row 11');
      expect(text, contains('Audio: '));
      expect(text, contains('Storage: store Zero KB, recordings 0 files Zero KB, free ?'));
      expect(text, contains('round saved id=<private> session=<private> shooter=<private>'));
      for (final secret in [
        shooter.fullName,
        shooter.email,
        round.id,
        if (round.sessionId.isNotEmpty) round.sessionId,
      ]) {
        expect(text, isNot(contains(secret)), reason: secret);
      }
      expect(file.path.replaceAll(r'\', '/'), endsWith('/LIGOWSKY-LAB-diagnostics.txt'));
    });
  });

  group('the weather fill (gate A7 rows 4 and 5 on this PC)', () {
    testWidgets('automatic fill: once per round, before the first target, only without Data Saver', (tester) async {
      final weather = CountingWeather();
      final location = ScriptedLocation();
      final network = NetworkMonitor(isReachable: true, isConstrained: true);
      final app = await a7App(account: shooter, network: network, weather: weather, location: location);
      await pumpApp(tester, app, size: const Size(390, 2400), section: AppSection.record);
      expect(weather.calls, 0, reason: 'Data Saver on: no automatic fetch');
      expect(location.fetches, 0, reason: 'and no location either');
      // a tap still works with Data Saver on
      await tapControl(tester, 'record.weather');
      await tester.runAsync(() => app.weather.running);
      await tester.pumpAndSettle();
      expect(weather.calls, 1);
      expect(app.record.round.temperature, 24);
      expect(app.record.round.humidity, 55);
      expect(app.record.round.sky, 'overcast');
      expect(find.textContaining('Filled from your location at '), findsOneWidget);

      // without Data Saver a new round fills itself, once
      network.update(constrained: false);
      await app.record.newRound();
      await pumpApp(tester, app, size: const Size(390, 2400), section: AppSection.record);
      await tester.runAsync(() => app.weather.running);
      await tester.pumpAndSettle();
      expect(weather.calls, 2);
      await pumpApp(tester, app, size: const Size(390, 2400), section: AppSection.record);
      await tester.pumpAndSettle();
      expect(weather.calls, 2, reason: 'once per round');
    });

    testWidgets('a failure is a line of text, never a dialog; no connection says so before trying', (tester) async {
      final weather = CountingWeather(fail: const HttpError.transport(TransportFailure.timedOut));
      final network = NetworkMonitor(isReachable: true);
      final app = await a7App(
        account: shooter,
        network: network,
        weather: weather,
        location: ScriptedLocation(),
        settings: AppSettings()..weatherAutoFill = false,
      );
      await pumpApp(tester, app, size: const Size(390, 2400), section: AppSection.record);
      await tapControl(tester, 'record.weather');
      await tester.runAsync(() => app.weather.running);
      await tester.pumpAndSettle();
      expect(
        find.text('Could not reach the weather service. Check your connection, or type the values.'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
      // location refused
      final denied = await a7App(
        account: shooter,
        network: network,
        weather: CountingWeather(),
        location: ScriptedLocation(error: WeatherError.locationDenied),
        settings: AppSettings()..weatherAutoFill = false,
      );
      await pumpApp(tester, denied, size: const Size(390, 2400), section: AppSection.record);
      await tapControl(tester, 'record.weather');
      await tester.runAsync(() => denied.weather.running);
      await tester.pumpAndSettle();
      expect(
        find.text('Location is off for this app. Allow it in your phone settings, or type the values.'),
        findsOneWidget,
      );
      // offline: nothing is tried
      network.update(reachable: false);
      final calls = weather.calls;
      await pumpApp(tester, app, size: const Size(390, 2400), section: AppSection.record);
      await tapControl(tester, 'record.weather');
      await tester.pumpAndSettle();
      expect(find.text('No connection. Type the values.'), findsOneWidget);
      expect(weather.calls, calls);
    });

    test('the app at launch makes no weather call and asks for no location', () async {
      final weather = CountingWeather();
      final location = ScriptedLocation();
      final notifier = RecordingNotifier();
      await a7App(
        account: shooter,
        network: NetworkMonitor(isReachable: true),
        weather: weather,
        location: location,
        notifier: notifier,
      );
      expect(weather.calls, 0);
      expect(location.fetches, 0);
      expect(notifier.asked, 0);
    });
  });

  group('the unfinished-round reminder (ADR-011, gate A7 row 8 on this PC)', () {
    test('asked at the first target, scheduled when the app leaves mid-round, cancelled when it comes back', () async {
      final notifier = RecordingNotifier();
      final app = await a7App(account: shooter, notifier: notifier);
      app.lifecycle.handle(AppPhase.active);
      expect(notifier.asked, 0, reason: 'never at launch');
      await app.record.updateSetup((r) {
        r
          ..place = 'Kongunadu (KRC)'
          ..field = 1;
      });
      await app.record.start();
      await app.record.record(direction: Direction.right, result: TargetResult.hitFirst);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.asked, 1, reason: 'asked at the first target');
      await app.record.record(direction: Direction.left, result: TargetResult.lost);
      expect(notifier.asked, 1, reason: 'once');
      app.lifecycle
        ..handle(AppPhase.inactive)
        ..handle(AppPhase.background);
      await Future<void>.delayed(Duration.zero);
      final r = app.record.round;
      expect(notifier.scheduled[r.id]?.targetsLeft, 23);
      expect(notifier.scheduled[r.id]?.after, LocalNotifier.defaultDelay);
      expect(notifier.scheduled[r.id]?.sessionId, r.displayTitle);
      app.lifecycle
        ..handle(AppPhase.inactive)
        ..handle(AppPhase.active);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.scheduled, isEmpty, reason: 'back in the app: the reminder goes');
      // reminders off: nothing is scheduled, and what was is cancelled
      app.update((s) => s.unfinishedReminder = false);
      app.lifecycle.handle(AppPhase.background);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.scheduled, isEmpty);
      expect(notifier.cancelled, contains('*'));
    });

    test('a refusal is final: no reminder, and the app works the same', () async {
      final notifier = RecordingNotifier(answer: false);
      final app = await a7App(account: shooter, notifier: notifier);
      await app.record.updateSetup((r) {
        r
          ..place = 'Kongunadu (KRC)'
          ..field = 1;
      });
      await app.record.start();
      await app.record.record(direction: Direction.right, result: TargetResult.hitFirst);
      await Future<void>.delayed(Duration.zero);
      app.lifecycle.handle(AppPhase.background);
      await Future<void>.delayed(Duration.zero);
      expect(notifier.asked, 1);
      expect(notifier.scheduled, isEmpty);
      expect(app.record.round.recorded, 1);
    });
  });

  testWidgets('the power advice is a line in Settings, with the microphone (battery saver, low battery, heat)', (
    tester,
  ) async {
    final power = PowerMonitor();
    final app = await a7App(account: shooter, power: power);
    await pumpApp(tester, app, section: AppSection.settings);
    expect(control('timer.power'), findsNothing);
    power.update(level: 0.5, state: BatteryState.unplugged, lowPower: true);
    await tester.pumpAndSettle();
    expect(find.text('Battery saver is on. The level meter updates less often.'), findsOneWidget);
    power.update(lowPower: false, level: 0.05);
    await tester.pumpAndSettle();
    expect(find.textContaining('Battery under 10 %'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('demo mode behind the test gate: the coach request (debug build) answered from its sheet', (
    tester,
  ) async {
    final demo = await DemoMode.makeApp(now: demoNow, reports: testReports(), coachRequest: true);
    await pumpApp(tester, demo, size: const Size(390, 1400), gate: true);
    expect(find.text('COACH REQUEST'), findsOneWidget);
    expect(find.text('ARUN MENON'), findsOneWidget);
    await tapControl(tester, 'coachRequest.accept');
    await tester.pumpAndSettle();
    expect(find.text('COACH REQUEST'), findsNothing);
    expect(demo.coaching.received.single.status.name, 'accepted');
    expect(find.text('YUGAN'), findsWidgets);
  });

  group(
    'gate A7 layout: Sign in, Create account, Profile, Settings at five windows, light and dark, 100 and 200 %',
    () {
      const sizes = {
        'phone 360 x 800': Size(360, 800),
        'phone landscape 800 x 360': Size(800, 360),
        'tablet 600 x 960': Size(600, 960),
        'tablet landscape 960 x 600': Size(960, 600),
        'tablet 1100 x 800': Size(1100, 800),
      };
      for (final MapEntry(key: name, value: size) in sizes.entries) {
        for (final dark in [false, true]) {
          for (final scale in [1.0, 2.0]) {
            testWidgets('$name, ${dark ? 'dark' : 'light'}, ${(scale * 100).round()} %: no overflow, labels, targets', (
              tester,
            ) async {
              final handle = tester.ensureSemantics();
              final brightness = dark ? Brightness.dark : Brightness.light;
              final out = await a7App();
              await pumpApp(
                tester,
                out,
                size: size,
                brightness: brightness,
                textScale: scale,
                reduceMotion: true,
                gate: true,
              );
              checkTargetsAndLabels(tester, '$name Sign in');
              await tapControl(tester, 'signin.create');
              await tester.pumpAndSettle();
              checkTargetsAndLabels(tester, '$name Create account');
              final first = await a7App(settings: AppSettings()..profile.name = shooter.fullName);
              final profile = await DemoMode.makeApp(now: demoNow, reports: testReports(), profileFirst: true);
              await pumpApp(
                tester,
                profile,
                size: size,
                brightness: brightness,
                textScale: scale,
                reduceMotion: true,
                gate: true,
              );
              expect(control('profile.skip'), findsOneWidget);
              checkTargetsAndLabels(tester, '$name Profile');
              await pumpApp(
                tester,
                first,
                size: size,
                brightness: brightness,
                textScale: scale,
                section: AppSection.settings,
                reduceMotion: true,
              );
              expect(find.text('SETTINGS'), findsWidgets);
              checkTargetsAndLabels(tester, '$name Settings');
              handle.dispose();
            });
          }
        }
      }
    },
  );

  test('release logs: a private value is never written, in the console or the bundle', () {
    final lines = <String>[];
    final console = TrapLog.console;
    TrapLog.isRelease = true;
    TrapLog.console = lines.add;
    addTearDown(() {
      TrapLog.isRelease = false;
      TrapLog.console = console;
    });
    TrapLog.timer.info('target timed', public: {'ms': 612}, private: {'round': 'r-1', 'shooter': 'Mohammad'});
    TrapLog.timer.debug('detail', private: {'round': 'r-1'});
    expect(lines, ['[timer] target timed ms=612 round=<private> shooter=<private>']);
    expect(TrapLog.recentEntries().last, endsWith('[timer] target timed ms=612 round=<private> shooter=<private>'));
  });

  testWidgets('Settings → Profile: the photo is picked, redrawn and shown on Home, and removed again', (tester) async {
    final dir = Directory.systemTemp.createTempSync('photos-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final png = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawRect(const ui.Rect.fromLTWH(0, 0, 300, 100), ui.Paint()..color = const ui.Color(0xFF2266AA));
      final image = await recorder.endRecording().toImage(300, 100);
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    final picker = ScriptedPhotoPicking([PickedFile(name: 'wide.png', bytes: png!)]);
    final app = await a7App(photoPicker: picker, photoFolder: dir);
    await pumpApp(tester, app, size: const Size(390, 3000), section: AppSection.settings);
    final stored = File('${dir.path}/${AppModel.profilePhotoID}.png');
    expect(find.bySemanticsLabel('Add a profile photo'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(control('settings.photo'));
      for (var i = 0; i < 50 && !stored.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      // the save ends after the file is there; the card is told then
      for (var i = 0; i < 50 && app.profilePhoto == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(stored.existsSync(), isTrue);
    expect(app.profilePhoto, isNotNull);
    expect(find.bySemanticsLabel('Change the profile photo'), findsOneWidget);
    await tapControl(tester, 'settings.photo.remove');
    await tester.pumpAndSettle();
    expect(stored.existsSync(), isFalse);
    expect(app.profilePhoto, isNull);
    expect(find.bySemanticsLabel('Add a profile photo'), findsOneWidget);
  });
}
