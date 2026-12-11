// Twin of Packages/TrapApp/Tests/TrapAppTests/TrapAppTests.swift (`TrapAppTests` and `DemoModeTests`): the same four
// tests under the same names.

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/app_section.dart';
import 'package:ligowsky/demo_mode.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import 'support/reports.dart';

void main() {
  test('testSectionsInTabOrder', () {
    expect(
      [for (final s in AppSection.values) s.title],
      ['Home', 'Record', 'Timer', 'Rounds', 'Analysis', 'Schemes', 'Settings'],
    );
  });

  // Record + Timer split beside the sidebar only when the master column gets the width of a phone.
  // Widths are the detail column: window minus sidebar (180 dp below 1100, 220 dp above).
  test('testAdaptiveSplitNeedsAPhoneWidthMasterColumn', () {
    bool splits(double window) {
      final b = Breakpoint.forWidth(window);
      return AdaptiveSplit.splits(width: window - b.sidebarWidth, breakpoint: b);
    }

    expect(splits(744), isFalse, reason: 'small tablet, portrait');
    expect(splits(1032), isFalse, reason: '13-inch portrait');
    expect(splits(1376), isTrue, reason: '13-inch landscape');
    expect(splits(393), isFalse, reason: 'phone');
  });

  test('testSampleRoundsObeyTheRules', () {
    final rounds = DemoMode.sampleRounds();
    expect(rounds.length, 15);
    for (final r in rounds) {
      expect(Validation.issues(r), isEmpty, reason: r.id);
    }
    expect(rounds.where((r) => r.isComplete).length, 14);
    expect(rounds.last.recorded, 12, reason: 'one round in progress');
    expect(
      [for (final r in DemoMode.sampleRounds()) r.score],
      [for (final r in rounds) r.score],
      reason: 'the same rounds every run',
    );
  });

  test('testDemoAppOpensTheRoundInProgress', () async {
    final app = await DemoMode.makeApp(reports: testReports());
    expect(app.record.round.id, 'demo14');
    expect(app.record.session.index, 12);
    expect(app.record.session.phase, RoundPhase.recording);
  });
}
