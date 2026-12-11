// Twin of Packages/TrapPlatform/Tests/TrapPlatformTests/TrapPlatformTests.swift (5 tests, same names).

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trap_platform/trap_platform.dart';

class Spy extends LifecycleParticipant {
  final log = <String>[];
  @override
  void appWillResignActive() => log.add('resign');
  @override
  void appDidEnterBackground() => log.add('background');
  @override
  void appWillEnterForeground() => log.add('foreground');
  @override
  void appDidBecomeActive() => log.add('active');
}

final class S {
  S({this.a = 1, this.b = 'x'});
  final int a;
  final String b;
  @override
  bool operator ==(Object other) => other is S && other.a == a && other.b == b;
  @override
  int get hashCode => Object.hash(a, b);
}

void main() {
  test('testLifecycleOrder', () {
    final c = LifecycleCoordinator(), spy = Spy();
    c
      ..add(spy)
      ..handle(AppPhase.active) // launch
      ..handle(AppPhase.inactive) // a call banner, the app switcher
      ..handle(AppPhase.active)
      ..handle(AppPhase.inactive)
      ..handle(AppPhase.background) // home
      ..handle(AppPhase.inactive)
      ..handle(AppPhase.active); // back
    expect(spy.log, ['active', 'resign', 'active', 'resign', 'background', 'foreground', 'active']);
    expect(c.returnedFromBackground, isTrue);
    expect(c.lastBackgroundedAt, isNotNull);
  });

  test('testPowerAdvice', () {
    PowerAdvice advice(double level, BatteryState state, bool lowPower, ThermalState thermal) =>
        PowerMonitor.adviceFor(level: level, state: state, lowPower: lowPower, thermal: thermal);
    expect(advice(0.8, BatteryState.unplugged, false, ThermalState.nominal), PowerAdvice.normal);
    expect(advice(0.15, BatteryState.unplugged, false, ThermalState.nominal).isConserving, isTrue);
    expect(advice(0.15, BatteryState.charging, false, ThermalState.nominal), PowerAdvice.normal);
    expect(advice(0.05, BatteryState.unplugged, false, ThermalState.nominal), isA<CriticalPower>());
    expect(advice(0.9, BatteryState.charging, false, ThermalState.critical), isA<CriticalPower>());
    expect(advice(-1, BatteryState.unknown, true, ThermalState.nominal).isConserving, isTrue);
    expect(advice(-1, BatteryState.unknown, false, ThermalState.fair), PowerAdvice.normal);
    // Android's thermal statuses fold into the four iOS states
    expect(
      [for (var s = 0; s <= 6; s++) ThermalState.ofAndroid(s)],
      [
        ThermalState.nominal,
        ThermalState.fair,
        ThermalState.fair,
        ThermalState.serious,
        ThermalState.critical,
        ThermalState.critical,
        ThermalState.critical,
      ],
    );
  });

  test('testNotificationBody', () {
    expect(
      LocalNotifier.body(sessionId: '20261022-0930-MT', targetsLeft: 1),
      '20261022-0930-MT has 1 target left. Open LIGOWSKY LAB to finish or close it.',
    );
    expect(
      LocalNotifier.body(sessionId: '', targetsLeft: 7),
      'Your round has 7 targets left. Open LIGOWSKY LAB to finish or close it.',
    );
  });

  test('testCodableDefaults', () async {
    final d = MemoryKeyValueStore();
    final store = CodableDefaults<S>(
      key: 's',
      fallback: S(),
      store: d,
      encode: (v) => {'a': v.a, 'b': v.b},
      decode: (j) {
        final m = j! as Map;
        return S(a: m['a'] as int, b: m['b'] as String);
      },
    );
    expect(store.load(), S());
    await store.save(S(a: 5, b: 'y'));
    expect(store.load(), S(a: 5, b: 'y'));
    await store.reset();
    expect(store.load(), S());
    // a value that no longer decodes gives the fallback, as Swift's `try?` does
    await d.set('s', '{"a":"five"}');
    expect(store.load(), S());
  });

  test('testRecordingsStoreAndReport', () {
    final dir = Directory.systemTemp.createTempSync('rec-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = RecordingsStore(dir);
    expect(store.list(), isEmpty);
    final a = File('${dir.path}/shooterpro-a.m4a'), b = File('${dir.path}/shooterpro-b.m4a');
    a.writeAsBytesSync(Uint8List(1000));
    b.writeAsBytesSync(Uint8List(500));
    File('${dir.path}/shooterpro-a.json').writeAsStringSync('{}');
    b.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 40)));
    final list = store.list();
    expect(list.map((r) => r.name), ['shooterpro-a.m4a', 'shooterpro-b.m4a']);
    expect(list[0].sidecar, isNotNull);
    expect(list[1].sidecar, isNull);
    expect(store.totalBytes, 1500);
    expect(store.deleteOlder(30), 1);
    expect(store.list(), hasLength(1));
    store.delete(store.list()[0]);
    expect(File('${dir.path}/shooterpro-a.json').existsSync(), isFalse);
    // Swift compares with ByteCountFormatter's own text for 1,048,576 bytes; that text is "1 MB" (decimal units)
    expect(StorageReport.text(1048576), '1 MB');
    expect(StorageReport.text(0), 'Zero KB');
    expect(StorageReport.text(512), '512 bytes');
    expect(StorageReport.text(17400), '17 KB');
    expect(StorageReport.text(1240000), '1.2 MB');
    expect(StorageReport.text(3450000000), '3.45 GB');
  });
}
