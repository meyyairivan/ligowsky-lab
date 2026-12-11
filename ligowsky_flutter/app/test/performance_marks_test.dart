// Phase A8, finding F1: the round save is measured as `data.save` (docs/performance.md, < 10 ms), so the phone day
// can read it from DevTools' timeline (device checklist row 14). The timer's intervals are tested in trap_audio.
import 'package:flutter_test/flutter_test.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_platform/trap_platform.dart' show TrapLog;

import 'support/scripted_timer.dart';

void main() {
  late List<String> measured;
  setUp(() {
    measured = [];
    TrapLog.onMeasured = (name, _) => measured.add(name);
  });
  tearDown(() => TrapLog.onMeasured = null);

  test('every autosave after an entry is one data.save interval', () async {
    final (m, _, _) = await makeModel();
    await fillSetup(m);
    await m.start();
    measured.clear();
    await m.record(direction: Direction.right, result: TargetResult.hitFirst);
    await m.record(direction: Direction.left, result: TargetResult.lost);
    await m.persist();
    expect(measured.where((n) => n == 'data.save').length, greaterThanOrEqualTo(2));
    expect(measured.toSet(), {'data.save'});
  });

  test('a failing save still reports its interval and passes the error on unchanged', () async {
    await expectLater(
      TrapLog.measureAsync<void>('data.save', () async => throw StateError('disk full')),
      throwsStateError,
    );
    expect(TrapLog.measure('x', () => 42), 42);
    expect(measured, ['data.save', 'x']);
  });
}
