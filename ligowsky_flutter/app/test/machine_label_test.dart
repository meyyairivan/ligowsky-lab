// Twin of Packages/TrapApp/Tests/TrapAppTests/MachineLabelTests.swift: the same five tests under the same names.

import 'package:flutter_test/flutter_test.dart';
import 'package:ligowsky/machine_label.dart';
import 'package:trap_core/trap_core.dart';

String? label(int scheme, int station, Direction d) {
  final m = Schemes.machine(scheme: scheme, station: station, direction: d);
  return m == null ? null : MachineLabel.button(m, direction: d);
}

void main() {
  // Scheme 7, station 2: 45R 2, 5R 2.2, 45L 3.
  test('testLeftAndRightShowAngleOnlyStraightNamesItsSide', () {
    expect(label(7, 2, Direction.left), '45° · 3.0 m');
    expect(label(7, 2, Direction.straight), '5° R · 2.2 m');
    expect(label(7, 2, Direction.right), '45° · 2.0 m');
  });

  // Scheme 1, station 1: straight is 10R; scheme 2, station 2: straight is a true centre machine at 2 m.
  test('testStraightOffCentreAndCentre', () {
    expect(label(1, 1, Direction.straight), '10° R · 1.5 m');
    expect(label(1, 2, Direction.straight), '5° L · 2.0 m');
    expect(label(2, 2, Direction.straight), '0° · 2.0 m');
  });

  // Scheme 10 has heights with two decimals; they are not rounded away.
  test('testTwoDecimalHeightsKept', () {
    expect(label(10, 1, Direction.right), '45° · 2.25 m');
    expect(label(10, 1, Direction.straight), '0° · 1.75 m');
  });

  test('testEveryButtonOfEverySchemeHasALabel', () {
    for (final scheme in Schemes.numbers) {
      for (var station = 1; station <= 5; station++) {
        for (final d in Direction.values) {
          expect(label(scheme, station, d), isNotNull, reason: 'scheme $scheme station $station $d');
        }
      }
    }
  });

  test('testSpokenText', () {
    final straight = Schemes.machine(scheme: 7, station: 2, direction: Direction.straight)!;
    expect(MachineLabel.spoken(straight, direction: Direction.straight), '5 degrees right, height 2.2 metres');
    final left = Schemes.machine(scheme: 7, station: 2, direction: Direction.left)!;
    expect(MachineLabel.spoken(left, direction: Direction.left), '45 degrees, height 3.0 metres');
  });
}
