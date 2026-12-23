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
      ['Home', 'Record', 'Rounds', 'Analysis', 'Schemes', 'Settings'],
    );
  });

  // A master and detail split beside the sidebar only when the master column gets the width of a phone.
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

  // The Google Play pictures name no real person and no maker; the numbers are those of the normal sample data.
  test('the store pictures use neutral sample names', () async {
    final app = await DemoMode.makeApp(store: true, reports: testReports());
    expect(app.settings.profile.name, 'Shooter');
    expect(app.settings.profile.weapon, 'Trap Gun');
    expect(app.settings.profile.ammo, '24 g 7.5');
    final rounds = DemoMode.sampleRounds(store: true), finals = DemoMode.sampleFinals(store: true);
    for (final r in rounds) {
      expect((r.shooter, r.weapon, r.ammo), ('Shooter', 'Trap Gun', '24 g 7.5'), reason: r.id);
    }
    expect({for (final f in finals) f.shooter}, {'Shooter'});
    expect([for (final r in rounds) r.score], [for (final r in DemoMode.sampleRounds()) r.score]);
  });

  test('testDemoAppOpensTheRoundInProgress', () async {
    final app = await DemoMode.makeApp(reports: testReports());
    expect(app.record.round.id, 'demo14');
    expect(app.record.session.index, 12);
    expect(app.record.session.phase, RoundPhase.recording);
  });
}
