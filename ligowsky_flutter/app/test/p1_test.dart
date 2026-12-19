// Twins of Packages/TrapApp/Tests/TrapAppTests/ProfileTests.swift: the test names are the Swift ones
// (gate_test.dart), the sentence above each says what it shows.
//
// Phase P1 (ADR-021, owner's decision of 26 Nov 2026): sign-in is not required. The app opens on Home with no
// profile, a round is recorded and exported with no name, Settings → Erase all data empties the app, and an install
// that was signed in under ADR-018 keeps the account's name and photo as its profile and loses no round.
// ADR-032 (9 Dec 2026): the account is optional under Settings → Account, and a session is kept across launches.
//
// The sign-in screens that are kept for the server release are tested in a7_screens_test.dart, account_fields_test.dart
// and auth_test.dart, behind a gate that only those tests put in front of the shell.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_model.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/app_settings.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/auth_model.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:ligowsky/library_actions.dart';
import 'package:ligowsky/screens/auth_screens.dart' show RoleChoice;
import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_data/trap_data.dart';
import 'package:trap_platform/trap_platform.dart';
import 'package:trap_reports/trap_reports.dart';

import 'a7_screens_test.dart' show a7App, shooter, type;
import 'library_test.dart' show manyRounds;
import 'support/pump.dart';

/// A keystore that answers nothing: the phone is locked, or the key is gone.
final class _Broken implements SecretStore {
  @override
  Future<Uint8List?> data(String key) async => throw const SecretStoreError('locked');

  @override
  Future<void> set(Uint8List data, String key) async => throw const SecretStoreError('locked');

  @override
  Future<void> remove(String key) async => throw const SecretStoreError('locked');
}

/// A real picture, one pixel wide: what the profile photo's file holds is drawn on Home and in Settings.
final Uint8List _png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

DeviceAuthService _service(SecretStore store) =>
    DeviceAuthService(store: store, iterations: 1000, hash: PasswordHasher.direct);

Registration _form(String name) => Registration()
  ..fullName = name
  ..email = 'sm@example.com'
  ..password = 'trap2026'
  ..confirmPassword = 'trap2026'
  ..acceptedTerms = true;

/// Range data, Start, then all 25 targets: each station gets 2 right, 1 straight, 2 left.
Future<void> _recordRound(AppModel app) async {
  await app.record.updateSetup((r) {
    r
      ..place = 'Kongunadu (KRC)'
      ..field = 1;
  });
  await app.record.start();
  const visit = [Direction.right, Direction.right, Direction.straight, Direction.left, Direction.left];
  for (var i = 0; i < Round.targetCount; i++) {
    await app.record.record(
      direction: visit[i ~/ Round.stationCount],
      result: i % 6 == 0 ? TargetResult.lost : TargetResult.hitFirst,
    );
  }
  await app.record.saved;
}

void main() {
  setUpAll(loadFonts);

  group('launch with no profile', () {
    for (final MapEntry(key: name, value: size) in const {
      'phone 360 x 800': Size(360, 800),
      'tablet 1100 x 800': Size(1100, 800),
    }.entries) {
      group(name, () {
        // A fresh install opens on Home, with no sign-in and nothing asked.
        testWidgets('testFreshInstallOpensOnHome', (tester) async {
          final defaults = MemoryKeyValueStore();
          final app = await a7App(defaults: defaults);
          await pumpApp(tester, app, size: size);
          expect(find.text('HOME'), findsWidgets);
          expect(control('home.start'), findsOneWidget);
          for (final id in ['signin.submit', 'signin.create', 'register.submit', 'profile.skip']) {
            expect(control(id), findsNothing, reason: id);
          }
          expect(find.text('SHOOTER'), findsOneWidget, reason: 'the greeting without a name');
          expect(find.text('No rounds yet. Start training to see your scores here.'), findsOneWidget);
          expect(app.shooterName, '');
          expect(app.profilePhoto, isNull);
          expect(app.auth.state, isA<AuthSignedOut>());
          expect(defaults.string(AuthModel.sessionKey), isNull);
          // every place opens
          for (final section in AppSection.values) {
            await pumpApp(tester, app, size: size, section: section);
            expect(find.text(section.title.toUpperCase()), findsWidgets, reason: section.title);
            expect(tester.takeException(), isNull, reason: section.title);
          }
        });
      });
    }

    // Settings → Profile takes the name; Home, new rounds and reports use it.
    testWidgets('testProfileNameIsUsedEverywhere', (tester) async {
      final defaults = MemoryKeyValueStore();
      final app = await a7App(defaults: defaults);
      await pumpApp(tester, app, size: const Size(390, 3000), section: AppSection.settings);
      await type(tester, 'settings.name', 'Sm Yugan');
      expect(app.shooterName, 'Sm Yugan');
      expect(LibraryActions.shooter(app), 'Sm Yugan');
      expect(AppSettings.load(defaults).profile.name, 'Sm Yugan', reason: 'kept on the phone');
      await app.record.newRound();
      expect(app.record.round.shooter, 'Sm Yugan');
      await pumpApp(tester, app, section: AppSection.home);
      expect(find.text('SM'), findsWidgets, reason: 'the first name and the initials');
    });
  });

  group('a round with no profile', () {
    // 25 targets are recorded and saved; image, PDF, CSV, all-rounds CSV and the backup are made.
    test('testRoundWithNoProfileIsExported', () async {
      final sharing = RecordingFileSharing(Directory.systemTemp.createTempSync('p1-share-'));
      addTearDown(() async => (await sharing.folder()).deleteSync(recursive: true));
      final repository = InMemoryRoundRepository();
      final app = await a7App(repository: repository, sharing: sharing);
      await _recordRound(app);
      final round = app.record.round;
      expect(round.isComplete, isTrue);
      expect(round.shooter, '');
      expect(round.sessionId, isNotEmpty);
      expect(await repository.count(), 1);

      final made = <String>[];
      await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
        for (final format in ExporterFactory.formats(ExportContext.round)) {
          final result = await LibraryActions.shareRound(app, round, format);
          expect(result!.file.lengthSync(), greaterThan(0), reason: result.filename);
          expect(RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(result.filename), isTrue, reason: result.filename);
          made.add(result.filename.split('.').last);
          if (format == ExportFormat.csv) {
            // the file a named shooter gets, column for column: the format does not change (document v2, CSV)
            final text = result.file.readAsStringSync();
            expect(text, CSVExport.csv(rounds: [round], breakModel: LibraryActions.breakModel(app)));
            expect(const LineSplitter().convert(text).first, CSVExport.header.join(','));
            expect(const LineSplitter().convert(text), hasLength(1 + Round.targetCount));
          }
        }
        final all = await LibraryActions.shareLibrary(app, ExportFormat.csv, title: 'Export all rounds as CSV');
        expect(const LineSplitter().convert(all!.file.readAsStringSync()), hasLength(1 + Round.targetCount));
        final backup = await LibraryActions.shareLibrary(app, ExportFormat.json, title: 'Back up all rounds');
        expect(jsonDecode(backup!.file.readAsStringSync()), isA<Map<String, Object?>>());
        made.add('json');
      });
      expect(made, ['png', 'pdf', 'csv', 'json']);
      expect(sharing.shared, hasLength(5));
    });

    // The Analysis report is made with no name.
    test('testAnalysisReportWithNoName', () async {
      final sharing = RecordingFileSharing(Directory.systemTemp.createTempSync('p1-share-'));
      addTearDown(() async => (await sharing.folder()).deleteSync(recursive: true));
      final app = await a7App(rounds: manyRounds(6), sharing: sharing);
      final rounds = await app.repository.fetchAll();
      final input = LibraryActions.analysisInput(app, all: rounds, chosen: rounds, scope: ReportScope.all, scheme: 2);
      expect(input.shooter, '');
      await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
        final result = await LibraryActions.shareAnalysis(app, input);
        expect(result.file.lengthSync(), greaterThan(0));
      });
    });
  });

  group('Settings → Erase all data', () {
    // After the question: rounds, finals, round audio, the profile, its photo and the account record go; the app is back on Home as on its first day.
    testWidgets('testEraseAllData', (tester) async {
      final temp = Directory.systemTemp.createTempSync('p1-erase-');
      addTearDown(() => temp.deleteSync(recursive: true));
      final audio = Directory('${temp.path}/Recordings')..createSync();
      File('${audio.path}/round-1.m4a').writeAsBytesSync([1, 2, 3]);
      File('${audio.path}/round-1.json').writeAsStringSync('{}');
      final photos = Directory('${temp.path}/ProfilePhotos')..createSync();
      final photo = File('${photos.path}/${AppModel.profilePhotoID}.png')..writeAsBytesSync(_png);
      final accountPhoto = File('${photos.path}/${shooter.id}.png')..writeAsBytesSync(_png);
      final shareFolder = Directory('${temp.path}/share')..createSync();
      File('${shareFolder.path}/rounds.csv').writeAsStringSync('old export');

      final repository = InMemoryRoundRepository(manyRounds(5));
      final finals = InMemoryFinalsStore(DemoMode.sampleFinals(now: demoNow));
      final auth = await DemoMode.inMemoryAuth(shooter);
      final notifier = RecordingNotifier();
      final defaults = MemoryKeyValueStore();
      final app = await a7App(
        repository: repository,
        finals: finals,
        recordings: RecordingsStore(audio),
        sharing: RecordingFileSharing(shareFolder),
        auth: auth,
        defaults: defaults,
        photoFolder: photos,
        notifier: notifier,
        settings: AppSettings()
          ..profile.name = 'Mohammad Tajudeen'
          ..profile.weapon = 'Perazzi MX8'
          ..timer.callDb = 90
          ..darkTheme = true,
      );
      await _recordRoundStart(app);
      expect(await repository.count(), 6);
      expect(app.finals.list, hasLength(6));

      await pumpApp(tester, app, size: const Size(390, 6000), section: AppSection.settings);
      // the question first; Cancel changes nothing
      await tapControl(tester, 'settings.erase');
      await tester.pumpAndSettle();
      expect(find.text('Erase all data?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await repository.count(), 6);
      expect(app.shooterName, 'Mohammad Tajudeen');

      await tapControl(tester, 'settings.erase');
      await tester.pumpAndSettle();
      await tester.tap(control('settings.confirm.Erase all data'));
      await tester.pumpAndSettle();

      expect(await repository.count(), 0, reason: 'rounds');
      expect(await finals.all(), isEmpty, reason: 'finals');
      expect(app.finals.list, isEmpty);
      expect(app.finals.active, isFalse);
      expect(audio.listSync(), isEmpty, reason: 'round audio and its sidecars');
      expect(photo.existsSync(), isFalse, reason: 'the profile photo');
      expect(accountPhoto.existsSync(), isFalse, reason: 'a photo an account left');
      expect(shareFolder.listSync(), isEmpty, reason: 'files made for sharing');
      expect(await auth.account(shooter.id), isNull, reason: 'the stored account record');
      expect(app.settings.profile.toJson().values, everyElement(''), reason: 'the profile');
      expect(AppSettings.load(defaults).profile.name, '');
      expect(app.profilePhoto, isNull);
      expect(app.record.round.hasData, isFalse, reason: 'the round on the Record screen');
      expect(app.record.round.shooter, '');
      expect(defaults.string(AppState.currentRoundKey), isNull);
      expect(notifier.cancelled, contains('*'), reason: 'no reminder of a round that is gone');
      // the timer and display settings are not data: they stay
      expect(app.settings.timer.callDb, 90);
      expect(app.settings.darkTheme, isTrue);
      // back on Home, empty
      expect(defaults.string(AppState.sectionKey), AppSection.home.rawValue);
      expect(find.text('HOME'), findsWidgets);
      expect(find.text('SHOOTER'), findsOneWidget);
      expect(find.text('No rounds yet. Start training to see your scores here.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      for (final section in [AppSection.rounds, AppSection.analysis, AppSection.record, AppSection.settings]) {
        await pumpApp(tester, app, size: const Size(390, 3000), section: section);
        expect(tester.takeException(), isNull, reason: section.title);
      }

      // the app works on: a new round is recorded and kept
      await _recordRound(app);
      expect(await repository.count(), 1);
    });

    // A part that cannot be erased is a line on Settings, not a dialog; the rest still goes.
    testWidgets('testErasePartFailingIsALine', (tester) async {
      final shareFolder = Directory.systemTemp.createTempSync('p1-share-');
      addTearDown(() => shareFolder.deleteSync(recursive: true));
      final repository = InMemoryRoundRepository(manyRounds(3));
      final app = await a7App(
        repository: repository,
        sharing: RecordingFileSharing(shareFolder),
        auth: _service(_Broken()),
        settings: AppSettings()..profile.name = 'Mohammad Tajudeen',
      );
      await pumpApp(tester, app, size: const Size(390, 6000), section: AppSection.settings);
      await tapControl(tester, 'settings.erase');
      await tester.pumpAndSettle();
      await tester.tap(control('settings.confirm.Erase all data'));
      await tester.pumpAndSettle();
      expect(find.text('Not everything could be erased. Restart the device, then try again.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('SETTINGS'), findsWidgets, reason: 'still on Settings, where the line is');
      expect(await repository.count(), 0);
      expect(app.shooterName, '');
    });

    // With nothing stored it ends without a problem.
    test('testEraseWithNothingStored', () async {
      final app = await a7App();
      expect(await app.eraseAllData(), isNull);
      expect(AppModel.eraseProblem, isA<UserFacingError>(), reason: 'CLAUDE.md rule 11');
    });

    // Every account goes at once, and a store that cannot be read is removed all the same.
    test('testEveryAccountGoesAtOnce', () async {
      final store = MemorySecretStore();
      final service = _service(store);
      final a = await service.register(_form('Sm Yugan'), now: DateTime(2026, 11, 26));
      await service.removeAll();
      expect(await store.data(DeviceAuthService.key), isNull);
      expect(await service.account(a.id), isNull);
      await store.set(Uint8List.fromList(utf8.encode('not the accounts')), DeviceAuthService.key);
      await service.removeAll();
      expect(await store.data(DeviceAuthService.key), isNull);
      await expectLater(_service(_Broken()).removeAll(), throwsA(AuthProblem.storeUnavailable));
    });
  });

  group('upgrade from an install with an account', () {
    /// What the signed-in install left: the account record, its photo, the session, and a Settings name the
    /// reports never used.
    Future<({DeviceAuthService service, MemorySecretStore secrets, Account account, MemoryKeyValueStore defaults})>
    signedInInstall(Directory photos) async {
      final secrets = MemorySecretStore();
      final service = _service(secrets);
      final account = await service.register(_form('Sm Yugan'), now: DateTime(2026, 11, 13));
      File('${photos.path}/${account.id}.png').writeAsBytesSync(_png);
      final defaults = MemoryKeyValueStore({AuthModel.sessionKey: account.id});
      await (AppSettings()..profile.name = 'Yugan').save(defaults);
      return (service: service, secrets: secrets, account: account, defaults: defaults);
    }

    // The timing offset is fixed (owner, 20 Dec 2026): a value an earlier build saved loads as the default.
    test('testSavedTimingOffsetLoadsAsTheFixedValue', () async {
      final defaults = MemoryKeyValueStore();
      final s = AppSettings()
        ..breakDistance.timingOffsetMs = 150
        ..breakDistance.claySpeed = 30;
      await s.save(defaults);
      final loaded = AppSettings.load(defaults);
      expect(loaded.breakDistance.timingOffsetMs, 149);
      expect(loaded.breakDistance.claySpeed, 30, reason: 'the other break settings are kept');
    });

    // The account's name and photo become the profile, once; the session is kept and the account is signed in.
    test('testUpgradeKeepsAccountNameAndPhoto', () async {
      final photos = Directory.systemTemp.createTempSync('p1-photos-');
      addTearDown(() => photos.deleteSync(recursive: true));
      final old = await signedInInstall(photos);
      final defaults = old.defaults, service = old.service;
      final repository = InMemoryRoundRepository(manyRounds(4));

      final app = await a7App(repository: repository, defaults: defaults, auth: service, photoFolder: photos);
      expect(app.shooterName, 'Sm Yugan', reason: 'the name the scorecards carried');
      expect(AppSettings.load(defaults).profile.name, 'Sm Yugan', reason: 'saved, not only shown');
      expect(app.profilePhoto, _png);
      expect(File('${photos.path}/${AppModel.profilePhotoID}.png').existsSync(), isTrue);
      expect(File('${photos.path}/${old.account.id}.png').existsSync(), isFalse);
      expect(await repository.count(), 4);
      expect(defaults.string(AuthModel.sessionKey), old.account.id, reason: 'the session is kept (ADR-032)');
      await app.auth.restore();
      expect(app.auth.account?.id, old.account.id);
      expect(await service.account(old.account.id), isNotNull);

      // the next launch does not take the name back from the account
      app.update((s) => s.profile.name = 'S. M. Yugan');
      final again = await a7App(repository: repository, defaults: defaults, auth: service, photoFolder: photos);
      expect(again.shooterName, 'S. M. Yugan');
      expect(again.auth.state, isA<AuthSignedIn>());
      expect(await repository.count(), 4);

      // and Erase all data removes the record and the session
      expect(await again.eraseAllData(), isNull);
      expect(await old.secrets.data(DeviceAuthService.key), isNull);
      expect(defaults.string(AuthModel.sessionKey), isNull);
    });

    // It opens on Home, with the name and no sign-in in front; the account is signed in behind it.
    testWidgets('testUpgradeOpensOnHome', (tester) async {
      final photos = Directory.systemTemp.createTempSync('p1-photos-');
      addTearDown(() => photos.deleteSync(recursive: true));
      final old = await signedInInstall(photos);
      final app = await a7App(rounds: manyRounds(4), defaults: old.defaults, auth: old.service, photoFolder: photos);
      await pumpApp(tester, app);
      expect(find.text('HOME'), findsWidgets);
      expect(control('signin.submit'), findsNothing);
      expect(control('profile.skip'), findsNothing);
      expect(find.text('SM'), findsWidgets);
      await app.auth.restore();
      expect(app.auth.state, isA<AuthSignedIn>());
    });

    // An account record that cannot be read now: Home all the same, the session stays, the next launch tries again.
    test('testUpgradeWithUnreadableRecord', () async {
      final secrets = MemorySecretStore();
      final account = await _service(secrets).register(_form('Sm Yugan'), now: DateTime(2026, 11, 13));
      final defaults = MemoryKeyValueStore({AuthModel.sessionKey: account.id});
      final repository = InMemoryRoundRepository(manyRounds(2));
      final locked = await a7App(repository: repository, defaults: defaults, auth: _service(_Broken()));
      expect(locked.shooterName, '');
      expect(locked.auth.state, isA<AuthSignedOut>());
      expect(await repository.count(), 2);
      expect(defaults.string(AuthModel.sessionKey), account.id);
      final unlocked = await a7App(repository: repository, defaults: defaults, auth: _service(secrets));
      expect(unlocked.shooterName, 'Sm Yugan');
      expect(defaults.string(AuthModel.sessionKey), account.id);
      expect(unlocked.auth.state, isA<AuthSignedIn>());
    });

    // A session whose account is gone: the Settings name stays the profile, and the session ends.
    test('testUpgradeWithAccountGone', () async {
      final defaults = MemoryKeyValueStore({AuthModel.sessionKey: 'gone'});
      await (AppSettings()..profile.name = 'Yugan').save(defaults);
      final app = await a7App(defaults: defaults);
      await app.auth.restore();
      expect(app.shooterName, 'Yugan');
      expect(app.auth.state, isA<AuthSignedOut>());
      expect(defaults.string(AuthModel.sessionKey), isNull);
    });
  });

  group('the optional account (ADR-032)', () {
    // Signed in from Settings, the account is still signed in after the app is closed and opened again.
    test('testSessionSurvivesRelaunch', () async {
      final secrets = MemorySecretStore();
      final defaults = MemoryKeyValueStore();
      final app = await a7App(defaults: defaults, auth: _service(secrets));
      expect(app.auth.state, isA<AuthSignedOut>());
      expect(await app.auth.register(_form('Sm Yugan')), isNull);
      final id = app.auth.account!.id;
      expect(defaults.string(AuthModel.sessionKey), id);

      final again = await a7App(defaults: defaults, auth: _service(secrets));
      await again.auth.restore();
      expect(again.auth.account?.id, id);
      expect(again.auth.profileFirst, isFalse, reason: 'the Profile page opens first only right after signing in');
    });

    // A new account gives the profile its name when Settings has none, and leaves a name that is there.
    test('testAccountNameFillsEmptyProfile', () async {
      final app = await a7App(auth: _service(MemorySecretStore()));
      expect(app.shooterName, '');
      expect(await app.auth.register(_form('Sm Yugan')), isNull);
      expect(app.shooterName, 'Sm Yugan');

      final named = await a7App(auth: _service(MemorySecretStore()), settings: AppSettings()..profile.name = 'Yugan');
      expect(await named.auth.register(_form('Sm Yugan')), isNull);
      expect(named.shooterName, 'Yugan');
    });

    // Sign out and Delete account end the session only: the rounds and the profile name stay.
    test('testSignOutKeepsProfileAndRounds', () async {
      final secrets = MemorySecretStore();
      final defaults = MemoryKeyValueStore();
      final repository = InMemoryRoundRepository(manyRounds(3));
      final app = await a7App(repository: repository, defaults: defaults, auth: _service(secrets));
      expect(await app.auth.register(_form('Sm Yugan')), isNull);
      await app.auth.signOut();
      expect(app.auth.state, isA<AuthSignedOut>());
      expect(defaults.string(AuthModel.sessionKey), isNull);
      expect(app.shooterName, 'Sm Yugan');
      expect(await repository.count(), 3);

      expect(await app.auth.signIn(email: 'sm@example.com', password: 'trap2026'), isNull);
      expect(await app.auth.deleteAccount(), isNull);
      expect(app.auth.state, isA<AuthSignedOut>());
      expect(app.shooterName, 'Sm Yugan');
      expect(await repository.count(), 3);
    });

    // Without the Role choice (a release build) the Profile page starts as an athlete's, so saving clears an old
    // coach request; the invitation code is kept.
    test('testHiddenRoleChoiceClearsCoachRequest', () async {
      final service = _service(MemorySecretStore());
      final a = await service.register(_form('Sm Yugan'), now: DateTime(2026, 11, 13));
      final asked = await service.updateRole(
        a.id,
        RoleDetails(wantsCoachRole: true, invitationCode: 'CLUB-2026'),
        now: DateTime(2026, 11, 14),
      );
      expect(asked.requestedRole, AccountRole.coach);
      expect(RoleDetails.forProfilePage(asked, roleChoice: true).wantsCoachRole, isTrue);
      final hidden = RoleDetails.forProfilePage(asked, roleChoice: false);
      expect(hidden.wantsCoachRole, isFalse);
      expect(hidden.invitationCode, 'CLUB-2026');
      final saved = await service.updateRole(a.id, hidden, now: DateTime(2026, 12, 9));
      expect(saved.requestedRole, isNull);
    });

    // Settings → Account, signed out: the line and the button; the flow opens on Sign in and "Continue without an
    // account" closes it.
    testWidgets('the Account card opens the flow, and the guest link closes it', (tester) async {
      final app = await a7App(auth: _service(MemorySecretStore()));
      await pumpApp(tester, app, size: const Size(390, 3000), section: AppSection.settings);
      expect(find.text('No account. Your rounds are kept on this device.'), findsOneWidget);
      expect(control('settings.account.profile'), findsNothing);
      await tester.tap(control('settings.account.open'));
      await tester.pumpAndSettle();
      expect(control('signin.submit'), findsOneWidget);
      await tester.tap(control('signin.guest'));
      await tester.pumpAndSettle();
      expect(control('signin.submit'), findsNothing);
      expect(control('settings.account.open'), findsOneWidget);
      expect(app.auth.state, isA<AuthSignedOut>());
    });

    // Signed in: the email, Profile, Sign out and Delete account; the Profile page has no Role card when the Role
    // choice is hidden, and Sign out brings the signed-out card back.
    testWidgets('the Account card when signed in', (tester) async {
      final app = await a7App(auth: _service(MemorySecretStore()));
      expect(await app.auth.register(_form('Sm Yugan')), isNull);
      app.auth.finishProfile();
      await pumpApp(tester, app, size: const Size(390, 3000), section: AppSection.settings);
      expect(find.text('sm@example.com'), findsOneWidget);
      expect(control('settings.account.open'), findsNothing);
      for (final id in ['settings.account.profile', 'settings.account.signOut', 'settings.account.delete']) {
        expect(control(id), findsOneWidget, reason: id);
      }

      RoleChoice.debugOverride = false;
      addTearDown(() => RoleChoice.debugOverride = null);
      await tester.tap(control('settings.account.profile'));
      await tester.pumpAndSettle();
      expect(find.text('ATHLETE DETAILS'), findsOneWidget);
      expect(find.text('ROLE'), findsNothing);
      await tester.tap(control('profile.back'));
      await tester.pumpAndSettle();

      await tester.tap(control('settings.account.signOut'));
      await tester.pumpAndSettle();
      await tester.tap(control('settings.confirm.Sign out'));
      await tester.pumpAndSettle();
      expect(control('settings.account.open'), findsOneWidget);
      expect(app.shooterName, 'Sm Yugan');
    });
  });
}

/// Range data, Start and two targets: a round in progress on the Record screen, saved.
Future<void> _recordRoundStart(AppModel app) async {
  await app.record.updateSetup((r) {
    r
      ..place = 'Kongunadu (KRC)'
      ..field = 1;
  });
  await app.record.start();
  await app.record.record(direction: Direction.right, result: TargetResult.hitFirst);
  await app.record.record(direction: Direction.left, result: TargetResult.lost);
  await app.record.saved;
}
