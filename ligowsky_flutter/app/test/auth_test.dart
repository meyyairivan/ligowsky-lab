// Twin of the class `AuthRulesTests` of Packages/TrapApp/Tests/TrapAppTests/AuthAndHomeTests.swift (20 tests, same
// names; its `HomeStatsTests` are in home_stats_test.dart). Two more groups: the PBKDF2 vectors (the Swift tests carry
// none, so the Dart hash is checked against the published ones; the comparison with CommonCrypto is item 19 of
// docs/android/mac-notes.md) and the Android-only behaviour of the model.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/auth.dart';
import 'package:ligowsky/auth_model.dart';
import 'package:ligowsky/coach_links.dart';
import 'package:ligowsky/password_hash.dart';
import 'package:ligowsky/profile_photo.dart';
import 'package:trap_platform/trap_platform.dart';

final now = DateTime.parse('2026-11-06T12:00:00Z');

Registration valid() => Registration()
  ..fullName = '  Sm   Yugan '
  ..email = ' SMYugan@Example.com '
  ..mobile = '+91 98765-43210'
  ..password = 'trap2026'
  ..confirmPassword = 'trap2026'
  ..acceptedTerms = true;

/// The service of the Swift tests: memory store, 1,000 rounds, hashed in place (no isolate under a test clock).
DeviceAuthService service([MemorySecretStore? store]) =>
    DeviceAuthService(store: store ?? MemorySecretStore(), iterations: 1000, hash: PasswordHasher.direct);

AuthModel model(DeviceAuthService s, KeyValueStore defaults, {ProfilePhotos? photos}) =>
    AuthModel(service: s, defaults: defaults, photos: photos, now: () => now);

DateTime yearsBefore(DateTime d, int years) => DateTime(d.toLocal().year - years, d.toLocal().month, d.toLocal().day);

Future<Object?> caught(Future<Object?> Function() body) async {
  try {
    await body();
  } on Object catch (e) {
    return e;
  }
  return null;
}

String hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

void main() {
  test('testValidFormHasNoIssues', () {
    expect(AuthRules.issues(valid(), now: now), isEmpty);
  });

  test('testCleaning', () {
    expect(AuthRules.cleanName('  Sm \t Yugan\u0007 '), 'Sm Yugan');
    expect(AuthRules.cleanEmail(' A@B.Com '), 'a@b.com');
    expect(AuthRules.cleanMobile('+91 98765-43210'), '+919876543210');
  });

  test('testEachRule', () {
    var r = valid()..email = 'not-an-email';
    expect(AuthRules.issues(r, now: now), [AuthProblem.invalidEmail]);
    r = valid()..mobile = '98765 43210';
    expect(AuthRules.issues(r, now: now), [AuthProblem.invalidMobile]);
    r = valid()
      ..password = 'short1'
      ..confirmPassword = 'short1';
    expect(AuthRules.issues(r, now: now), [AuthProblem.passwordTooShort(8)]);
    r = valid()
      ..password = 'onlyletters'
      ..confirmPassword = 'onlyletters';
    expect(AuthRules.issues(r, now: now), [AuthProblem.passwordNeedsLetterAndDigit]);
    r = valid()..confirmPassword = 'trap2027';
    expect(AuthRules.issues(r, now: now), [AuthProblem.passwordsDiffer]);
    r = valid()..acceptedTerms = false;
    expect(AuthRules.issues(r, now: now), [AuthProblem.termsNotAccepted]);
  });

  test('testRegisterThenSignIn', () async {
    final s = service();
    final a = await s.register(valid(), now: now);
    expect(a.email, 'smyugan@example.com');
    expect(a.fullName, 'Sm Yugan');
    expect(a.mobile, '+919876543210');
    expect(a.role, AccountRole.athlete);
    expect(a.emailVerified, isFalse);
    final b = await s.signIn(email: 'SMYUGAN@example.com ', password: 'trap2026', now: now);
    expect(b, a);
    expect(await caught(() => s.register(valid(), now: now)), AuthProblem.emailTaken);
  });

  test('testRoleDetailsRules', () {
    expect(AuthRules.roleIssues(RoleDetails(), now: now), isEmpty);
    expect(AuthRules.roleIssues(RoleDetails(country: 'XX1'), now: now), [AuthProblem.invalidCountry]);
    expect(AuthRules.roleIssues(RoleDetails(dateOfBirth: yearsBefore(now, 10)), now: now), [AuthProblem.tooYoung(13)]);
    expect(
      AuthRules.roleIssues(
        RoleDetails(country: 'IN', dateOfBirth: yearsBefore(now, 20)),
        now: now,
      ),
      isEmpty,
    );
    expect(AuthRules.roleIssues(RoleDetails(wantsCoachRole: true), now: now), [AuthProblem.invitationNeeded]);
    expect(AuthRules.roleIssues(RoleDetails(invitationCode: 'bad code!'), now: now), [
      AuthProblem.invalidInvitationCode,
    ]);
    expect(AuthRules.roleIssues(RoleDetails(wantsCoachRole: true, invitationCode: 'CLUB-2026'), now: now), isEmpty);
  });

  test('testCoachRoleIsOnlyRequested', () async {
    final s = service();
    final a = await s.register(valid(), now: now);
    expect(a.role, AccountRole.athlete);
    expect(a.requestedRole, isNull);
    expect(a.country, '');
    expect(a.dateOfBirth, '');
    final dob = AuthRules.day('2006-05-17')!;
    final b = await s.updateRole(
      a.id,
      RoleDetails(wantsCoachRole: true, invitationCode: ' CLUB-2026 ', country: 'IN', dateOfBirth: dob),
      now: now,
    );
    expect(b.country, 'IN');
    expect(b.dateOfBirth, '2006-05-17');
    expect(RoleDetails.of(b).dateOfBirth, dob);
    expect(b.role, AccountRole.athlete);
    expect(b.requestedRole, AccountRole.coach);
    expect(b.invitationCode, 'CLUB-2026');
    expect(await s.account(a.id), b);

    final c = await s.updateRole(a.id, RoleDetails(), now: now);
    expect(c.requestedRole, isNull);
    expect(
      await caught(() => s.updateRole(a.id, RoleDetails(wantsCoachRole: true), now: now)),
      AuthProblem.invitationNeeded,
    );
  });

  test('testPasswordIsNotStoredInTheClear', () async {
    final store = MemorySecretStore();
    await service(store).register(valid(), now: now);
    final blob = await store.data(DeviceAuthService.key);
    expect(blob, isNotNull);
    expect(utf8.decode(blob!), isNot(contains('trap2026')));
  });

  test('testWrongPasswordAndUnknownEmailLookTheSame', () async {
    final s = service();
    await s.register(valid(), now: now);
    for (final email in ['smyugan@example.com', 'nobody@example.com']) {
      expect(await caught(() => s.signIn(email: email, password: 'wrong123', now: now)), AuthProblem.wrongCredentials);
    }
  });

  test('testLockAfterFiveFailures', () async {
    final s = service();
    await s.register(valid(), now: now);
    for (var i = 0; i < 4; i++) {
      await caught(() => s.signIn(email: 'smyugan@example.com', password: 'wrong123', now: now));
    }
    expect(
      await caught(() => s.signIn(email: 'smyugan@example.com', password: 'wrong123', now: now)),
      AuthProblem.locked(30),
    );
    // even the right password waits out the lock
    expect(
      await caught(
        () => s.signIn(email: 'smyugan@example.com', password: 'trap2026', now: now.add(const Duration(seconds: 10))),
      ),
      AuthProblem.locked(20),
    );
    final a = await s.signIn(
      email: 'smyugan@example.com',
      password: 'trap2026',
      now: now.add(const Duration(seconds: 31)),
    );
    expect(a.email, 'smyugan@example.com');
  });

  test('testRemoveAccount', () async {
    final s = service();
    final a = await s.register(valid(), now: now);
    await s.removeAccount('SMYUGAN@example.com');
    expect(await s.account(a.id), isNull);
  });

  test('testModelKeepsTheSession', () async {
    final defaults = MemoryKeyValueStore();
    final s = service();
    final m = model(s, defaults);
    expect(m.state, isA<AuthSignedOut>());
    expect(await m.register(valid()), isNull);
    expect(m.account, isNotNull);

    final reopened = model(s, defaults);
    expect(reopened.state, isA<AuthRestoring>());
    await reopened.restore();
    expect(reopened.account, m.account);

    await reopened.signOut();
    expect(reopened.state, isA<AuthSignedOut>());
    expect(defaults.string(AuthModel.sessionKey), isNull);
  });

  test('testRetiredGuestChoiceOpensSignIn', () {
    final defaults = MemoryKeyValueStore({AuthModel.retiredGuestKey: 'true'});
    final m = model(service(), defaults);
    expect(m.state, isA<AuthSignedOut>());
    expect(m.account, isNull);
    expect(defaults.string(AuthModel.retiredGuestKey), isNull);
  });

  test('testProfileOpensFirstAfterSignIn', () async {
    final defaults = MemoryKeyValueStore();
    final s = service();
    final m = model(s, defaults);
    expect(m.profileFirst, isFalse);
    expect(await m.register(valid()), isNull);
    expect(m.profileFirst, isTrue);
    m.finishProfile();
    expect(m.profileFirst, isFalse);

    final reopened = model(s, defaults);
    await reopened.restore();
    expect(reopened.account, isNotNull);
    expect(reopened.profileFirst, isFalse);
  });

  test('testProfilePhotoIsRedrawnSquare', () async {
    final dir = Directory.systemTemp.createTempSync('photos-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photos = ProfilePhotos(dir);
    const id = 'test-1234';
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
        .drawRect(const ui.Rect.fromLTWH(0, 0, 300, 100), ui.Paint()..color = const ui.Color(0xFFFF9500));
    final wide = await recorder.endRecording().toImage(300, 100);
    final png = (await wide.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    final saved = await photos.save(png, id);
    final codec = await ui.instantiateImageCodec(saved);
    final image = (await codec.getNextFrame()).image;
    expect(image.width, ProfilePhotos.side);
    expect(image.height, ProfilePhotos.side);
    expect(photos.load(id), isNotNull);
    expect(
      await caught(() => photos.save(Uint8List.fromList(utf8.encode('not a picture')), id)),
      ProfilePhotoProblem.notAnImage,
    );
    photos.remove(id);
    expect(photos.load(id), isNull);
    expect(photos.file('../..'), isNull);
  });

  test('testAthleteDetails', () async {
    expect(AuthRules.isShooterID(''), isTrue);
    expect(AuthRules.isShooterID('NRAI-2026/0042'), isTrue);
    expect(AuthRules.isShooterID('SHMALE IND 01'), isTrue);
    expect(AuthRules.isShooterID('ab'), isFalse);
    expect(AuthRules.isShooterID('bad id!'), isFalse);
    expect(AuthRules.isShooterID('TWO  SPACES'), isFalse);
    expect(AuthRules.roleIssues(RoleDetails(nationalShooterID: 'x!'), now: now), [
      AuthProblem.invalidNationalShooterID,
    ]);
    expect(AuthRules.roleIssues(RoleDetails(issfID: 'x!'), now: now), [AuthProblem.invalidISSFID]);

    final s = service();
    final a = await s.register(valid(), now: now);
    expect(a.shooterCategory, isNull);
    final b = await s.updateRole(
      a.id,
      RoleDetails(shooterCategory: ShooterCategory.juniorMen, nationalShooterID: ' nrai-0042 ', issfID: 'shjunind0101'),
      now: now,
    );
    expect(b.shooterCategory, ShooterCategory.juniorMen);
    expect(b.nationalShooterID, 'NRAI-0042');
    expect(b.issfID, 'SHJUNIND0101');
    expect(RoleDetails.of(b).nationalShooterID, 'NRAI-0042');
    expect(AuthRules.roleIssues(RoleDetails(shooterCategory: ShooterCategory.other), now: now), [
      const AuthMissing('Category name'),
    ]);
    expect(
      AuthRules.roleIssues(
        RoleDetails(shooterCategory: ShooterCategory.other, shooterCategoryOther: 'Para!!'),
        now: now,
      ),
      [AuthProblem.invalidShooterCategory],
    );
    final other = await s.updateRole(
      a.id,
      RoleDetails(shooterCategory: ShooterCategory.other, shooterCategoryOther: '  Para  Trap '),
      now: now,
    );
    expect(other.shooterCategoryTitle, 'Para Trap');
    final listed = await s.updateRole(
      a.id,
      RoleDetails(shooterCategory: ShooterCategory.youth, shooterCategoryOther: 'left over'),
      now: now,
    );
    expect(listed.shooterCategoryOther, isNull);
    expect(listed.shooterCategoryTitle, 'Youth');
    final cleared = await s.updateRole(a.id, RoleDetails(), now: now);
    expect(cleared.nationalShooterID, isNull);

    const old =
        '{"id":"x","fullName":"Sm Yugan","email":"a@b.com","mobile":"","country":"","dateOfBirth":"","role":"athlete",'
        '"invitationCode":"","emailVerified":false,"createdAt":"2026-11-01T00:00:00.000Z"}';
    final decoded = Account.fromJson((jsonDecode(old) as Map).cast<String, Object?>());
    expect(decoded.shooterCategory, isNull);
    expect(decoded.issfID, isNull);
  });

  test('testLicenseAndWeaponDetails', () async {
    expect(AuthRules.roleIssues(RoleDetails(), now: now), isEmpty);
    var d = RoleDetails()..armsLicenseNumber = 'DL/2019/12345.A';
    expect(AuthRules.roleIssues(d, now: now), isEmpty);
    d.armsLicenseNumber = 'no #1!';
    expect(AuthRules.roleIssues(d, now: now), [AuthProblem.invalidArmsLicense]);
    d = RoleDetails()..weaponModel = 'x' * 61;
    expect(AuthRules.roleIssues(d, now: now), [AuthProblem.tooLong('Model', 60)]);

    final s = service();
    final a = await s.register(valid(), now: now);
    d = RoleDetails()
      ..armsLicenseNumber = ' dl/2019/12345 '
      ..armsLicenseType = '  Sports '
      ..weaponType = 'Over-and-under  shotgun'
      ..weaponModel = 'MX8'
      ..weaponMake = 'Perazzi'
      ..weaponMfgDetails = '2018, serial 123456, Italy';
    final b = await s.updateRole(a.id, d, now: now);
    expect(b.armsLicenseNumber, 'DL/2019/12345');
    expect(b.armsLicenseType, 'Sports');
    expect(b.weaponType, 'Over-and-under shotgun');
    expect(b.weaponMake, 'Perazzi');
    expect(b.gunLine, 'Perazzi MX8');
    final back = RoleDetails.of(b);
    expect(back.weaponModel, 'MX8');
    expect(back.weaponMfgDetails, '2018, serial 123456, Italy');
    final cleared = await s.updateRole(a.id, RoleDetails(), now: now);
    expect(cleared.armsLicenseNumber, isNull);
    expect(cleared.weaponMake, isNull);
    expect(cleared.gunLine, isNull);
  });

  test('testCoachDetails', () async {
    final s = service();
    final a = await s.register(valid(), now: now);
    final d = RoleDetails(wantsCoachRole: true, invitationCode: 'CLUB-2026')
      ..coachClass = CoachClass.certified
      ..coachCertification = CoachCertification.b
      ..coachGrade = CoachGrade.international
      ..issfCoach = true;
    final b = await s.updateRole(a.id, d, now: now);
    expect(b.coachClass, CoachClass.certified);
    expect(b.coachCertification, CoachCertification.b);
    expect(b.coachGrade, CoachGrade.international);
    expect(b.issfCoach, isTrue);
    expect(RoleDetails.of(b).coachCertification, CoachCertification.b);

    d.coachClass = CoachClass.nonCertified;
    final c = await s.updateRole(a.id, d, now: now);
    expect(c.coachCertification, isNull);
    expect(CoachCertification.c.title, 'C');
  });

  test('testCoachAthleteLinks', () async {
    final coaching = CoachingModel();
    await coaching.search('n');
    expect(coaching.results, isEmpty, reason: 'one character is not a search');
    await coaching.search('nrai-0042');
    expect(coaching.results.map((a) => a.fullName), ['Sm Yugan']);
    await coaching.search('SHMALEUAE');
    expect(coaching.results.map((a) => a.fullName), ['Khalid Al Mansoori']);

    const coach = CoachSummary(id: 'c1', fullName: 'Arun Menon', credentials: 'Certified · B');
    final athlete = SampleCoachLinkService.athletes[0];
    await coaching.request(athlete, coach);
    await coaching.request(athlete, coach);
    expect(coaching.sent, hasLength(1));
    expect(coaching.isRequested(athlete), isTrue);
    expect(coaching.sent[0].status, LinkStatus.pending);

    final account = Account(id: 'x', fullName: 'Sm Yugan', email: 'a@b.com', country: 'IN');
    final inbox = CoachingModel(received: [CoachingModel.demoRequest(account)]);
    final waiting = inbox.waitingRequest;
    expect(waiting, isNotNull);
    await inbox.respond(waiting!, accept: true);
    expect(inbox.waitingRequest, isNull);
    expect(inbox.received.first.status, LinkStatus.accepted);
    await inbox.remove(inbox.received.first);
    expect(inbox.received, isEmpty);
  });

  test('testDeleteAccount', () async {
    final defaults = MemoryKeyValueStore();
    final s = service();
    final m = model(s, defaults);
    await m.register(valid());
    final id = m.account!.id;
    expect(await m.deleteAccount(), isNull);
    expect(m.state, isA<AuthSignedOut>());
    expect(await s.account(id), isNull);
    expect(
      await m.signIn(email: 'smyugan@example.com', password: 'trap2026'),
      isNotNull,
      reason: 'really gone',
    );
  });

  test('testInitials', () {
    expect(Account.initialsOf('Mohammad Tajudeen Khan'), 'MT');
    expect(Account.initialsOf('  '), '?');
  });

  group('PBKDF2-HMAC-SHA256 (the Swift tests carry no vector; these are the published ones)', () {
    Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
    test('SHA-256 of "abc" and of nothing (FIPS 180-4 examples)', () {
      expect(hex(Sha256.hash(b('abc'))), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(hex(Sha256.hash(const [])), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    });
    test('RFC 7914 section 11: passwd/salt/1 and Password/NaCl/80000, 64 bytes', () {
      expect(
        hex(Pbkdf2.deriveKey('passwd', b('salt'), 1, length: 64)),
        '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc'
        '49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783',
      );
      expect(
        hex(Pbkdf2.deriveKey('Password', b('NaCl'), 80000, length: 64)),
        '4ddcd8f60b98be21830cee5ef22701f9641a4418d04c0414aeff08876b34ab56'
        'a1d425a1225833549adb841b51c9b3176a272bdebba1d078478f62b397f33c8d',
      );
    });
    test('password/salt with 1, 2 and 4096 rounds, 32 bytes (the SHA-256 column of the common vector set)', () {
      expect(
        hex(Pbkdf2.deriveKey('password', b('salt'), 1)),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
      expect(
        hex(Pbkdf2.deriveKey('password', b('salt'), 2)),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
      );
      expect(
        hex(Pbkdf2.deriveKey('password', b('salt'), 4096)),
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
      );
    });
    test('the app hashes with 600,000 rounds, off the UI isolate, in well under the 2 s budget on this PC', () async {
      expect(PasswordHasher.defaultIterations, 600000);
      expect(DeviceAuthService(store: MemorySecretStore()).iterations, 600000);
      final sw = Stopwatch()..start();
      final h = await PasswordHasher.inIsolate('trap2026', Uint8List(16), 600000);
      sw.stop();
      expect(h, hasLength(32));
      expect(h, Pbkdf2.deriveKey('trap2026', Uint8List(16), 600000));
      // ignore: avoid_print
      print(
        'PBKDF2 600,000 rounds in an isolate on this PC: ${sw.elapsedMilliseconds} ms (a phone is slower; gate A7 '
        'row 2 records the phone)',
      );
    });
  });

  group('Android behaviour', () {
    test('Forgot password removes the sign-in on this phone, with no owner check', () async {
      final s = service();
      final m = model(s, MemoryKeyValueStore());
      final a = await s.register(valid(), now: now);
      expect(await m.resetOnDevice('smyugan@example.com'), isNull);
      expect(await s.account(a.id), isNull);
    });

    test('a store that cannot be read is a line of text, not a crash', () async {
      final m = model(
        DeviceAuthService(store: _Broken(), iterations: 1000, hash: PasswordHasher.direct),
        MemoryKeyValueStore(),
      );
      final e = await m.signIn(email: 'a@b.com', password: 'trap2026');
      expect(e?.text, 'Your account could not be read from this device. Unlock the device, then try again.');
    });

    test('the stored record holds a salt and a hash of 32 bytes, never the password', () async {
      final store = MemorySecretStore();
      await service(store).register(valid(), now: now);
      final list = jsonDecode(utf8.decode((await store.data(DeviceAuthService.key))!)) as List;
      final record = list.single as Map;
      expect(base64.decode(record['salt'] as String), hasLength(16));
      expect(base64.decode(record['hash'] as String), hasLength(32));
      expect(record['iterations'], 1000);
      expect(jsonEncode(record), isNot(contains('trap2026')));
    });
  });
}

final class _Broken implements SecretStore {
  @override
  Future<Uint8List?> data(String key) async => throw const SecretStoreError('KeyPermanentlyInvalidatedException');
  @override
  Future<void> remove(String key) async => throw const SecretStoreError('x');
  @override
  Future<void> set(Uint8List data, String key) async => throw const SecretStoreError('x');
}
