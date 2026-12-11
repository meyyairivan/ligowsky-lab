import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check_interfaces.dart';

void main() {
  List<String> classes(String source, [String path = 'app/lib/screens/x.dart']) => [
    for (final f in findConcrete(source, path)) f.split(': ')[1],
  ];

  test('a concrete store or timer class in a screen or model is found', () {
    expect(classes('final r = DriftRoundRepository(db);'), ['DriftRoundRepository']);
    expect(classes('void f(TimerSession s) {}'), ['TimerSession']);
    expect(classes('final t = LiveTimer().session;'), ['LiveTimer']);
    expect(classes('final s = FileFinalsStore(folder);'), ['FileFinalsStore']);
    expect(classes('final r = InMemoryRoundRepository();'), ['InMemoryRoundRepository']);
    expect(classes('if (timer is TimerSession) timer.addListener(f);'), ['TimerSession']);
    expect(classes('final db = TrapDatabase.open(file);', 'app/lib/record_model.dart'), ['TrapDatabase']);
    expect(classes('final db = TrapDatabase.open(file);', 'app/lib/main.dart'), ['TrapDatabase']);
  });

  test('the interfaces, comments, strings and longer names are not', () {
    expect(classes('void f(RoundRepository r, ShotTimerControlling t, FinalsStore s) {}'), isEmpty);
    expect(classes('// the real one is TimerSession\n/// see [DriftRoundRepository]'), isEmpty);
    expect(classes("const s = 'TimerSession'; /* LiveTimer */"), isEmpty);
    expect(classes('final a = MyTimerSessionView(); final b = TimerSessionState();'), isEmpty);
  });

  test('the files that put the app together may name them; demo mode only the in-memory stores', () {
    const source = 'final a = DriftRoundRepository(TrapDatabase.open(f)); final t = LiveTimer();';
    expect(classes(source, 'app/lib/bootstrap.dart'), isEmpty);
    expect(classes(source, 'app/lib/timer_debug_main.dart'), isEmpty);
    expect(classes('final r = InMemoryRoundRepository();', 'app/lib/demo_mode.dart'), isEmpty);
    expect(classes('final t = LiveTimer();', 'app/lib/demo_mode.dart'), ['LiveTimer']);
  });

  test('findings name the file and line', () {
    expect(findConcrete('\n\nfinal t = LiveTimer();', 'app/lib/a.dart'), [
      'app/lib/a.dart:3: LiveTimer: final t = LiveTimer();',
    ]);
  });

  test('the app is clean', () {
    expect(checkFolders([Directory('app/lib')]), isEmpty);
  });

  test('every class in the list still exists in its package, so a rename cannot empty the check', () {
    final sources = [
      // phase A7: trap_platform, trap_weather, and the device sign-in of the app
      for (final package in ['trap_data', 'trap_audio', 'trap_platform', 'trap_weather'])
        for (final f in Directory('packages/$package/lib').listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart')) f.readAsStringSync(),
      File('app/lib/auth.dart').readAsStringSync(),
    ].join('\n');
    for (final c in concrete) {
      expect(RegExp('class $c\\b').hasMatch(sources), isTrue, reason: c);
    }
    for (final interface in [
      'RoundRepository',
      'FinalsStore',
      'ShotTimerControlling',
      'AuthService',
      'SecretStore',
      'WeatherService',
      'TrapHttpClient',
      'LocationOnce',
      'LocalNotifying',
      'PhotoPicking',
      'ScreenAwake',
      'AppFolders',
      'FileSharing',
      'FilePicking',
    ]) {
      expect(RegExp('abstract interface class $interface\\b').hasMatch(sources), isTrue, reason: interface);
    }
  });
}
