// Phase A7 on a device or an emulator, on the real bootstrap (`openApp`), as changed by phase P1 (ADR-021, 26 Nov
// 2026): the app opens on Home with no sign-in, the profile name is kept on the phone, and Erase all data removes
// the rounds, the profile and an account record sealed by the Android Keystore; then the keystore box, PBKDF2 with
// 600,000 rounds off the UI isolate, and the device facts, network and power readings the support bundle and the
// weather fill use. The sign-in screens are no longer in the app, so they are not driven here (their tests:
// test/a7_screens_test.dart, behind the test gate).
//
//   cd ligowsky_flutter/app
//   flutter test integration_test/a7_test.dart -d <device id>
//
// It writes the real app's files on that device (a debug build has the app's own id) and ERASES ALL OF THE APP'S
// DATA there, so run it on a test phone or the emulator, never on a phone with rounds to keep. It makes no network request: the weather fill is not touched here. The lines starting with "A7 "
// are the readings gate A7 records.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/bootstrap.dart';
import 'package:ligowsky/screens/app_shell.dart';
import 'package:ligowsky/screens/settings_screen.dart' show makeSupportBundle;
import 'package:trap_platform/trap_platform.dart';

Finder control(String id) => find.byKey(ValueKey(id));

Future<void> pumpUntil(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) fail('Timed out waiting for $finder');
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapControl(WidgetTester tester, String id) async {
  await pumpUntil(tester, control(id));
  await tester.ensureVisible(control(id));
  await tester.pumpAndSettle();
  await tester.tap(control(id));
  await tester.pump();
}

Future<void> type(WidgetTester tester, String id, String text) async {
  await pumpUntil(tester, control(id));
  await tester.ensureVisible(control(id));
  // tap first, as a finger would: on a device, after Sign in has taken the focus away, enterText alone left the
  // old text in the field (seen in A7; by hand the field takes the new text)
  final field = find.descendant(of: control(id), matching: find.byType(EditableText));
  await tester.tap(field);
  await tester.pump();
  await tester.enterText(field, text);
  await tester.pump();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the real app: Home with no sign-in; the profile is kept; Erase all data removes it and a sealed '
      'account record', (tester) async {
    const email = 'a7.gate@example.com', password = 'trap2026';
    final data = await const ChannelAppFolders().data();
    final sealed = File('${data.path}/secrets/accounts.v1.bin');
    final app = await openApp();
    await tester.pumpWidget(TrapAppRoot(app: app));
    await pumpUntil(tester, control('home.start'));
    expect(control('signin.submit'), findsNothing);
    // ignore: avoid_print
    print('P1 launch: Home shown, no sign-in, no permission asked by the app (a dialog would be a system window)');

    // the optional profile: the name is kept on the phone and read back by the next launch
    app.update((s) => s.profile.name = 'Gate Tester');
    await tester.pump(const Duration(milliseconds: 500));
    final relaunched = await openApp();
    expect(relaunched.shooterName, 'Gate Tester');
    // ignore: avoid_print
    print('P1 profile: the name set in Settings is read back by a second launch');

    // an account record as an install under ADR-018 left it: written through the Keystore box, sealed
    final service = DeviceAuthService(store: const KeystoreSecretStore());
    await service.removeAll();
    final created = Stopwatch()..start();
    final account = await service.register(
      Registration()
        ..fullName = 'Gate Tester'
        ..email = email
        ..password = password
        ..confirmPassword = password
        ..acceptedTerms = true,
      now: DateTime.now(),
    );
    created.stop();
    expect(sealed.existsSync(), isTrue, reason: 'the accounts are written through the Keystore box');
    final bytes = sealed.readAsBytesSync();
    final text = latin1.decode(bytes);
    for (final clear in [email, password, 'Gate Tester', '"hash"', '"salt"']) {
      expect(text, isNot(contains(clear)), reason: 'the file is encrypted: no "$clear" in it');
    }
    // ignore: avoid_print
    print(
      'A7 accounts file: ${sealed.path}, ${bytes.length} bytes, sealed (no email, name, password or JSON keys in it); '
      'made in ${created.elapsedMilliseconds} ms (PBKDF2 600,000 rounds in an isolate + Keystore write)',
    );

    // Erase all data: rounds, the profile and the account record go; the app stays on its feet
    expect(await app.eraseAllData(), isNull);
    await tester.pumpAndSettle();
    expect(await app.repository.count(), 0);
    expect(app.shooterName, '');
    expect(await service.account(account.id), isNull, reason: 'the account record is gone from the device');
    expect((await openApp()).shooterName, '', reason: 'and the next launch finds no profile');
    await pumpUntil(tester, control('home.start'));
    // ignore: avoid_print
    print('P1 erase all data: 0 rounds, no profile, no account record; the sealed file exists: ${sealed.existsSync()}');
  });

  testWidgets('the keystore box, the device facts, the network and the power readings on this device', (tester) async {
    const store = KeystoreSecretStore();
    final secret = Uint8List.fromList(utf8.encode('{"a7":"round trip"}'));
    await store.set(secret, 'a7.check');
    expect(await store.data('a7.check'), secret);
    await store.remove('a7.check');
    expect(await store.data('a7.check'), isNull);
    // ignore: avoid_print
    print('A7 keystore box: set, read back equal, removed');

    final hashTime = Stopwatch()..start();
    final h = await PasswordHasher.inIsolate('trap2026', Uint8List(16), PasswordHasher.defaultIterations);
    hashTime.stop();
    expect(h, hasLength(32));
    // ignore: avoid_print
    print(
      'A7 PBKDF2 600,000 rounds in an isolate on this device: ${hashTime.elapsedMilliseconds} ms '
      '(this test build is JIT; the release build is compiled ahead of time)',
    );

    final facts = await DeviceFacts.read();
    expect(facts.sdk, greaterThan(25));
    // ignore: avoid_print
    print(
      'A7 device: ${facts.line}; app ${facts.versionName} (${facts.versionCode}); free ${facts.freeBytes} bytes; '
      'last exits ${facts.exits}',
    );

    final network = ChannelNetworkMonitor();
    final power = ChannelPowerMonitor();
    await tester.pump(const Duration(seconds: 2));
    // ignore: avoid_print
    print(
      'A7 network: reachable ${network.isReachable}, metered ${network.isExpensive}, Data Saver '
      '${network.isConstrained}, ${network.interface}; automatic fetch allowed ${network.allowsAutomaticFetch}',
    );
    // ignore: avoid_print
    print(
      'A7 power: level ${power.batteryLevel}, ${power.batteryState.name}, battery saver ${power.isLowPowerMode}, '
      'thermal ${power.thermalState.name}; advice ${power.advice.message ?? 'normal'}',
    );
    network.dispose();
    power.dispose();
  });

  testWidgets('the support bundle on this device: device, build, audio line, storage, no personal data', (
    tester,
  ) async {
    final app = await openApp();
    TrapLog.data.info('round saved', private: {'round': 'secret-round-id', 'range': 'Secret Range'});
    final file = await makeSupportBundle(app);
    final text = file.readAsStringSync();
    for (final part in ['support bundle', 'App: LIGOWSKY', 'Device: ', 'Audio: ', 'Storage: store ', 'Network: ']) {
      expect(text, contains(part));
    }
    for (final secret in ['secret-round-id', 'Secret Range', 'a7.gate@example.com', 'Gate Tester']) {
      expect(text, isNot(contains(secret)), reason: secret);
    }
    // ignore: avoid_print
    print('A7 support bundle (${text.length} characters):\n$text\nA7 end of support bundle');
  });
}
