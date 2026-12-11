// Port of Packages/TrapApp/Sources/TrapApp/SchemesScreen.swift.

import 'package:material_ui/material_ui.dart';
import 'package:trap_core/trap_core.dart';
import 'package:trap_design/trap_design.dart';

import 'controls.dart';
import 'shared_views.dart';

/// The ten ISSF schemes, one at a time: 15 machines with side, angle and height, grouped by station.
class SchemesScreen extends StatefulWidget {
  /// Creates the screen.
  const SchemesScreen({super.key});

  /// The angle as the table shows it: "0°", "45° R".
  static String angleText(TrapMachine m) => m.label == '0' ? '0°' : '${m.angle}° ${m.side}';

  /// The height as the table shows it: "2 m", "1.5 m".
  static String heightText(TrapMachine m) => '${JSText.number(m.height)} m';

  @override
  State<SchemesScreen> createState() => _SchemesScreenState();
}

class _SchemesScreenState extends State<SchemesScreen> {
  int _scheme = Schemes.defaultScheme;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    Widget cell(String t) => BWTableCell(
      child: Text(t, style: BWFont.value(BWTextSize.footnote, FontWeight.w400).copyWith(color: bw.text)),
    );
    return ScreenScroll(
      title: 'Schemes',
      children: [
        // exactly the width of the table below: ten choices in one row where each still gets a full touch target,
        // two rows of five on a narrower screen (a phone)
        LayoutBuilder(
          builder: (context, constraints) {
            final count = Schemes.numbers.length;
            final oneRow = count * BWMetrics.minTapTarget + (count - 1) * BWMetrics.s2;
            return SegmentedChoice<int>(
              label: 'Scheme',
              identifier: 'schemes.pick',
              perRow: constraints.maxWidth >= oneRow ? count : (count / 2).ceil(),
              options: [for (final n in Schemes.numbers) (n, '$n')],
              selection: _scheme,
              onChanged: (n) => setState(() => _scheme = n),
            );
          },
        ),
        BWCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BWSectionLabel('Scheme $_scheme'),
              const SizedBox(height: BWMetrics.s2),
              const BWTableHeader(['Stn', 'Dir', 'Trap', 'Angle', 'Height']),
              for (var station = 1; station <= Round.stationCount; station++)
                for (final d in Direction.values)
                  if (Schemes.machine(scheme: _scheme, station: station, direction: d) case final m?)
                    Semantics(
                      key: ValueKey('schemes.row.${m.number}'),
                      label:
                          'Station $station, ${d.displayName}, trap ${m.number}, '
                          '${SchemesScreen.angleText(m)}, ${SchemesScreen.heightText(m)}',
                      excludeSemantics: true,
                      child: BWTableRow(
                        index: (station - 1) * 3 + d.machineOffset,
                        cells: [
                          cell(d == Direction.right ? '$station' : ''),
                          cell(d.displayName),
                          cell('${m.number}'),
                          cell(SchemesScreen.angleText(m)),
                          cell(SchemesScreen.heightText(m)),
                        ],
                      ),
                    ),
            ],
          ),
        ),
        Text(
          'Each station throws 2 right, 1 straight and 2 left over 25 targets. Height is at 10 m.',
          style: BWFont.note.copyWith(color: bw.textMuted),
        ),
      ],
    );
  }
}
