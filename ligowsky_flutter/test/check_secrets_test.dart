// Gate A8 row 8: no secrets or keystore in the repository. The last test runs the check on the real repository.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check_secrets.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('check_secrets_'));
  tearDown(() => dir.deleteSync(recursive: true));

  void write(String path, String text) =>
      (File('${dir.path}/$path')..parent.createSync(recursive: true)).writeAsStringSync(text);

  test('a keystore, a key.properties and other key files are found by name', () {
    for (final name in [
      'upload.jks',
      'release.keystore',
      'app/android/key.properties',
      'cert.p12',
      'id.pem',
      'AuthKey_ABC.p8',
    ]) {
      write(name, 'x');
    }
    expect(findSecrets(dir.path), [
      'AuthKey_ABC.p8: a signing key or key file must not be in the repository',
      'app/android/key.properties: a signing key or key file must not be in the repository',
      'cert.p12: a signing key or key file must not be in the repository',
      'id.pem: a signing key or key file must not be in the repository',
      'release.keystore: a signing key or key file must not be in the repository',
      'upload.jks: a signing key or key file must not be in the repository',
    ]);
  });

  test('a signing password written anywhere, a secret in a config file, a private key and a token are found', () {
    // Each fixture is written in pieces so that this file itself holds no line the check reports (the last test
    // scans the repository, this file included, with no exemption).
    write('a/build.gradle.kts', ['store', 'Password = "hunter2hunter2"\n'].join());
    write('b/release.ps1', [r'$key', "Password: 'S3cretValue!'\n"].join());
    write('c/notes.md', ['run keytool -store', 'pass Abcdef123456 -genkey\n'].join());
    write('d/config.yaml', ['weather:\n  api_', 'key: abcdef123456\n'].join());
    write('e/local.properties', ['signing.sec', 'ret=qwertyuiop\n'].join());
    write('f/key.txt', ['-----BEGIN PRIVATE', ' KEY-----\nMIIB\n'].join());
    write('g/old.html', ['const anon = "eyJhbGciOiJIUzI1NiJ9.', 'eyJyb2xlIjoiYW5vbiJ9.abcdefghijklmnop";\n'].join());
    final found = findSecrets(dir.path);
    expect(found, [
      'a/build.gradle.kts:1: a password-like line (value not shown)',
      'b/release.ps1:1: a password-like line (value not shown)',
      'c/notes.md:1: a password-like line (value not shown)',
      'd/config.yaml:2: a password-like line (value not shown)',
      'e/local.properties:1: a password-like line (value not shown)',
      'f/key.txt:1: a private key block',
      'g/old.html:1: a token (value not shown)',
    ]);
    expect(found.join('\n'), isNot(contains('hunter2')), reason: 'a value is never printed');
  });

  test('values read from elsewhere, placeholders, the sign-in code and build folders are not findings', () {
    write('app/build.gradle.kts', 'storePassword = releaseKey.getProperty("storePassword")\n');
    write(
      'Scripts/r.ps1',
      r'$storePassword = $env:STORE_PASSWORD'
          '\n',
    );
    write('docs/release.md', 'storePassword=<your store password>\nkeytool -storepass:env STOREPASS\n');
    write('app/lib/auth.dart', "final password = 'trap2026';\nif (password.length < 8) return;\n");
    write('app/test/auth_test.dart', "..password = 'trap2026'\n");
    write('app/build/outputs/upload.jks', 'x');
    write('app/.dart_tool/x/key.properties', ['store', 'Password=hunter2hunter2\n'].join());
    write('pubspec.yaml', 'version: 1.0.0+1\n');
    expect(findSecrets(dir.path), isEmpty);
  });

  test('gate A8 row 8: the repository holds no keystore, key.properties, private key or password-like line', () {
    final repository = Directory.current.parent.path; // ligowsky_flutter/..
    expect(Directory('$repository/ligowsky_flutter').existsSync(), isTrue);
    final findings = findSecrets(repository);
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
