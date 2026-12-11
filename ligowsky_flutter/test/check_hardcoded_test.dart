import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check_hardcoded.dart';

void main() {
  List<String> kinds(String source) => [for (final f in findHardcoded(source, 'x.dart')) f.split(': ')[1]];

  test('hard-coded colours are found', () {
    expect(kinds('final a = Color(0xFF2596BE);'), ['colour']);
    expect(kinds('final a = Color.fromARGB(255, 1, 2, 3);'), ['colour']);
    expect(kinds('final a = Color.fromRGBO(1, 2, 3, 0.5);'), ['colour']);
    expect(kinds('final a = Colors.red;'), ['colour']);
    expect(kinds('final a = CupertinoColors.activeBlue;'), ['colour']);
  });

  test('hard-coded fonts are found', () {
    expect(kinds('const s = TextStyle(fontSize: 14);'), ['font']);
    expect(kinds("const s = TextStyle(fontFamily: 'Roboto');"), ['font']);
  });

  test('hard-coded sizes are found', () {
    expect(kinds('const p = EdgeInsets.all(16);'), ['size']);
    expect(kinds('const p = EdgeInsets.symmetric(horizontal: 12, vertical: BWMetrics.s2);'), ['size']);
    expect(kinds('const p = EdgeInsets.fromLTRB(\n  BWMetrics.s2,\n  0,\n  4.5,\n  0,\n);'), ['size']);
    expect(kinds('const b = SizedBox(height: 8);'), ['size']);
    expect(kinds('final r = BorderRadius.circular(12);'), ['size']);
    expect(kinds('final c = Column(spacing: 6, children: []);'), ['size']);
    expect(kinds('final i = Icon(icon, size: 22);'), ['size']);
  });

  test('tokens, zero, infinity and factors of a token pass', () {
    const clean = '''
      final a = BW.of(context).ink;
      final s = BWFont.inter(BWTextSize.caption2).copyWith(letterSpacing: BWTracking.label);
      const p = EdgeInsets.fromLTRB(BWMetrics.gutter, 0, BWMetrics.s12 * 2, BWMetrics.s1 / 2);
      const z = EdgeInsets.all(0);
      const b = SizedBox(width: double.infinity, height: BWMetrics.s4);
      final r = BorderRadius.circular(BWMetrics.radiusMD);
      final g = (maxWidth - (columns - 1) * BWMetrics.s3) / columns;
      final w = SizedBox(width: width.floorToDouble(), child: child);
      final n = items[3].title; // index, not a size
      final d = Duration(milliseconds: 180);
    ''';
    expect(findHardcoded(clean, 'x.dart'), isEmpty);
  });

  test('comments and strings are not code', () {
    expect(findHardcoded("// Color(0xFF000000), fontSize: 12\nfinal t = 'width: 10 Colors.red';", 'x.dart'), isEmpty);
  });

  test('findings carry file, line, kind and the code', () {
    expect(findHardcoded('final ok = 1;\nfinal a = Colors.red;', 'lib/a.dart'), [
      'lib/a.dart:2: colour: final a = Colors.red;',
    ]);
  });

  test('the workspace is clean: app/lib and every package except trap_design', () {
    final folders = defaultFolders(Directory.current);
    expect(folders.map((f) => f.path.replaceAll(r'\', '/')), contains(endsWith('app/lib')));
    expect(folders.where((f) => f.path.contains('trap_design')), isEmpty);
    expect(checkFolders(folders), isEmpty);
  });

  test('the script exits 1 on a folder with a hard-coded value, 0 on a clean one', () async {
    final temp = Directory.systemTemp.createTempSync('check_hardcoded');
    addTearDown(() => temp.deleteSync(recursive: true));
    // `dart` from the PATH: under `flutter test` the running executable is the test engine, not the Dart CLI
    Future<ProcessResult> run() =>
        Process.run('dart', ['run', 'tool/check_hardcoded.dart', temp.path], runInShell: true);

    File('${temp.path}/bad.dart').writeAsStringSync('const p = EdgeInsets.all(16);\nfinal c = Color(0xFF123456);\n');
    final bad = await run();
    expect(bad.exitCode, 1, reason: '${bad.stdout}${bad.stderr}');
    expect(bad.stdout, contains('bad.dart:1: size: const p = EdgeInsets.all(16);'));
    expect(bad.stdout, contains('bad.dart:2: colour'));

    File('${temp.path}/bad.dart').writeAsStringSync('const p = EdgeInsets.all(BWMetrics.s4);\n');
    final good = await run();
    expect(good.exitCode, 0, reason: '${good.stdout}${good.stderr}');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
