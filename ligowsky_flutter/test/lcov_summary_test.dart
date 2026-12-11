import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/lcov_summary.dart';

void main() {
  test('lcov records are counted per file', () {
    const lcov =
        'SF:lib\\src\\a.dart\nDA:1,3\nDA:2,0\nDA:5,1\nLF:3\nLH:2\nend_of_record\n'
        'SF:lib/src/b.dart\nDA:1,0\nend_of_record\n';
    final files = parseLcov(lcov);
    expect(files, [(file: 'lib/src/a.dart', found: 3, hit: 2), (file: 'lib/src/b.dart', found: 1, hit: 0)]);
    expect(percent(2, 3), closeTo(66.67, 0.01));
    expect(percent(0, 0), 100);
  });

  test('the script exits 1 under the minimum, 0 at or over it, 2 without a file', () async {
    final dir = Directory.systemTemp.createTempSync('lcov_summary_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/lcov.info')
      ..writeAsStringSync('SF:lib/a.dart\nDA:1,1\nDA:2,1\nDA:3,1\nDA:4,0\nend_of_record\n');
    // `dart` from the PATH: under `flutter test` the running executable is the test engine, not the Dart CLI
    Future<ProcessResult> run(List<String> args) =>
        Process.run('dart', ['run', 'tool/lcov_summary.dart', ...args], runInShell: true);
    final under = await run([file.path, '90']);
    expect(under.exitCode, 1, reason: '${under.stdout}${under.stderr}');
    expect(under.stdout, contains('75.0 %     3 / 4  total'));
    expect((await run([file.path, '75'])).exitCode, 0);
    expect((await run([file.path])).exitCode, 0);
    expect((await run(['${dir.path}/none.info'])).exitCode, 2);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
