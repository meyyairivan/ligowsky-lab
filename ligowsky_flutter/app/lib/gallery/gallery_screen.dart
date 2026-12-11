import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

import 'gallery_tokens.dart';

/// The places of the sample bottom nav (the Swift app's sections).
enum _Place { home, record, timer, rounds, analysis, schemes, settings }

/// The design gallery: every component and every token of `trap_design`, the port of the `#Preview("TrapDesign")`
/// in `BWComponents.swift`. One column on a phone; components beside tokens where [AdaptiveSplit] splits.
class GalleryScreen extends StatefulWidget {
  /// Creates the gallery.
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  _Place _place = _Place.home;
  int _taps = 0;

  Widget _nav() => BWBottomNav<_Place>(
    items: const [
      BWNavItem(_Place.home, title: 'Home', icon: Icons.home),
      BWNavItem(_Place.record, title: 'Record', icon: Icons.edit_note),
      BWNavItem(_Place.timer, title: 'Timer', icon: Icons.timer),
      BWNavItem(_Place.rounds, title: 'Rounds', icon: Icons.list_alt),
    ],
    more: const [
      BWNavItem(_Place.analysis, title: 'Analysis', icon: Icons.bar_chart),
      BWNavItem(_Place.schemes, title: 'Schemes', icon: Icons.grid_on),
      BWNavItem(_Place.settings, title: 'Settings', icon: Icons.settings),
    ],
    selection: _place,
    onSelect: (place) => setState(() => _place = place),
  );

  @override
  Widget build(BuildContext context) {
    final phone = Breakpoint.of(context) == Breakpoint.phone;
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: AdaptiveSplit(
          master: Builder(
            builder: (context) => _GalleryList(
              children: [
                ..._components(context),
                if (!phone) _Section('Bottom nav', child: _nav()),
                if (!AdaptiveSplit.activeOf(context)) ...galleryTokens(context),
              ],
            ),
          ),
          detail: Builder(builder: (context) => _GalleryList(children: galleryTokens(context))),
        ),
      ),
      bottomNavigationBar: phone
          ? SafeArea(
              minimum: const EdgeInsets.all(BWMetrics.s2),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s2),
                child: _nav(),
              ),
            )
          : null,
    );
  }

  List<Widget> _components(BuildContext context) {
    final bw = BW.of(context);
    final breakpoint = Breakpoint.of(context);
    void tap() => setState(() => _taps++);
    return [
      BWInkPanel(
        child: Padding(
          padding: const EdgeInsets.all(BWMetrics.s6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: BWMetrics.s2,
                  children: [
                    Text(
                      'LIGOWSKY LAB',
                      style: BWFont.display(BWTextSize.title).copyWith(letterSpacing: BWTracking.brand),
                    ),
                    Text(
                      'Olympic Trap · Shot timer',
                      style: BWFont.value(
                        BWTextSize.caption,
                        FontWeight.w400,
                      ).copyWith(color: BW.panelOverlay(BWMotion.pressedOpacity)),
                    ),
                  ],
                ),
              ),
              BWIconButton(icon: Icons.tune, semanticLabel: 'Icon button on a panel', onInk: true, onPressed: tap),
            ],
          ),
        ),
      ),
      const BWSectionLabel('Round 20261022-0930-MT', trailing: BWPill('Training', uppercase: true)),
      GalleryGrid(
        // beside the detail the master column is a phone's width, so it takes a phone's two columns
        columns: AdaptiveSplit.activeOf(context) ? Breakpoint.phone.tileColumns : breakpoint.tileColumns,
        children: const [
          BWKPITile('Score', value: '22', unit: '/25', sub: '88.0%'),
          BWKPITile('1st shot', value: '0.684', unit: 's', sub: 'average'),
        ],
      ),
      _Section(
        'Chips',
        child: Wrap(
          spacing: BWMetrics.s2,
          runSpacing: BWMetrics.s2,
          children: [
            BWPill('Hit 1st', status: bw.hitFirst, dot: true),
            BWPill('Hit 2nd', status: bw.hitSecond, dot: true),
            BWPill('Lost', status: bw.lost, dot: true),
            const BWPill('Armed', status: BW.accentStatus),
            const BWPill('Neutral'),
          ],
        ),
      ),
      _Section(
        'Table',
        child: Container(
          clipBehavior: Clip.antiAlias,
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
            border: Border.all(color: bw.border, width: BWMetrics.borderStroke),
          ),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(BWMetrics.radiusMD)),
          child: Column(
            children: [
              const BWTableHeader(['#', 'Stn', 'Dir', 'Result', '1st s']),
              for (var i = 0; i < 3; i++)
                BWTableRow(
                  index: i,
                  cells: [
                    for (final cell in ['${i + 1}', '${i + 1}', 'L', 'G', '0.6$i'])
                      BWTableCell(
                        child: Text(cell, style: BWFont.value(BWTextSize.caption).copyWith(color: bw.text)),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      BWCard(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: BWFixedText('0.000', style: BWFont.readout().copyWith(color: bw.ink)),
          ),
        ),
      ),
      const BWCard(
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: BWMetrics.s3,
            children: [
              BWCardTitle('Range data'),
              BWField('Place', value: 'Capri Range'),
              BWField('Session id', value: '20261022-0930-MT', mono: true),
              BWField('Weather', value: 'not filled', dim: true),
            ],
          ),
        ),
      ),
      _Section(
        'Buttons',
        child: Column(
          spacing: BWMetrics.s2,
          children: [
            BWPrimaryButton(label: 'Start shot timer', icon: Icons.play_arrow, onPressed: tap),
            BWSecondaryButton(label: 'Share round', onPressed: tap),
            BWDestructiveButton(label: 'NO TARGET', onPressed: tap),
            const BWPrimaryButton(label: 'Disabled', onPressed: null),
            Row(
              spacing: BWMetrics.s2,
              children: [
                BWIconButton(icon: Icons.chevron_left, semanticLabel: 'Previous target', onPressed: tap),
                BWIconButton(icon: Icons.chevron_right, semanticLabel: 'Next target', onPressed: tap),
                Expanded(
                  child: Text('Taps: $_taps', style: BWFont.value(BWTextSize.subheadline).copyWith(color: bw.text)),
                ),
              ],
            ),
          ],
        ),
      ),
    ];
  }
}

/// A scrolling column of gallery sections with the screen gutter.
class _GalleryList extends StatelessWidget {
  const _GalleryList({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView.separated(
    // room at the end for the floating bottom nav on a phone
    padding: const EdgeInsets.fromLTRB(BWMetrics.gutter, BWMetrics.gutter, BWMetrics.gutter, BWMetrics.s12 * 2),
    itemCount: children.length,
    itemBuilder: (context, index) => children[index],
    separatorBuilder: (context, index) => const SizedBox(height: BWMetrics.s4),
  );
}

/// A titled gallery section.
class _Section extends StatelessWidget {
  const _Section(this.title, {required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: BWMetrics.s2,
    children: [BWSectionLabel(title, centered: false), child],
  );
}
