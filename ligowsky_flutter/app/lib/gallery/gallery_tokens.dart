import 'package:material_ui/material_ui.dart';
import 'package:trap_design/trap_design.dart';

/// Equal-width columns that wrap: KPI tiles, swatches.
class GalleryGrid extends StatelessWidget {
  /// Creates a grid of [columns] columns.
  const GalleryGrid({super.key, required this.columns, required this.children});

  /// Columns per row.
  final int columns;

  /// The tiles.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = (constraints.maxWidth - (columns - 1) * BWMetrics.s3) / columns;
      return Wrap(
        spacing: BWMetrics.s3,
        runSpacing: BWMetrics.s3,
        children: [for (final child in children) SizedBox(width: width.floorToDouble(), child: child)],
      );
    },
  );
}

String _hex(Color c) {
  final rgb = (c.toARGB32() & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
  return c.a == 1 ? '#$rgb' : '#$rgb · ${(c.a * 100).round()} %';
}

String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

/// Every token of `trap_design`, as gallery sections: colours, status sets, typography, metrics, shadows, motion
/// and the breakpoint of this window.
List<Widget> galleryTokens(BuildContext context) {
  final bw = BW.of(context);
  final breakpoint = Breakpoint.of(context);
  TextStyle caption([Color? color]) => BWFont.inter(BWTextSize.caption).copyWith(color: color ?? bw.textMuted);
  TextStyle name() => BWFont.inter(BWTextSize.caption, FontWeight.w600).copyWith(color: bw.ink);

  Widget section(String title, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: BWMetrics.s2,
    children: [BWSectionLabel(title, centered: false), child],
  );

  Widget swatch(String label, Color color) => BWCard(
    padding: BWMetrics.s2,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: BWMetrics.s1,
      children: [
        Container(
          height: BWMetrics.s8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(BWMetrics.radiusSM),
            border: bwHairlineBorder(bw.borderStrong),
          ),
        ),
        Text(label, style: name()),
        Text(_hex(color), style: BWFont.value(BWTextSize.caption2, FontWeight.w400).copyWith(color: bw.textMuted)),
      ],
    ),
  );

  Widget type(String label, TextStyle style, String sample, {bool fixed = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (fixed)
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: BWFixedText(sample, style: style.copyWith(color: bw.ink)),
        )
      else
        Text(sample, style: style.copyWith(color: bw.ink)),
      Text('$label · ${_n(style.fontSize ?? 0)}${fixed ? ' fixed' : ''}', style: caption()),
    ],
  );

  Widget bar(String label, double value, {bool vertical = false}) => Row(
    spacing: BWMetrics.s3,
    children: [
      Container(width: vertical ? BWMetrics.s6 : value, height: vertical ? value : BWMetrics.s2, color: BW.accent),
      Expanded(child: Text('$label · ${_n(value)}', style: caption(bw.textSecondary))),
    ],
  );

  Widget box(String label, {double radius = BWMetrics.radiusSM, BWShadow shadow = BWShadow.none, double? stroke}) =>
      Column(
        spacing: BWMetrics.s2,
        children: [
          Container(
            width: BWMetrics.s12 + BWMetrics.s6,
            height: BWMetrics.s12,
            decoration: BoxDecoration(
              color: bw.paper,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: stroke == null ? bw.borderStrong : bw.ink, width: stroke ?? BWMetrics.hairline),
              boxShadow: shadow.boxShadows,
            ),
          ),
          Text(label, style: caption(bw.textSecondary)),
        ],
      );

  Widget wrap(List<Widget> children) => Wrap(spacing: BWMetrics.s4, runSpacing: BWMetrics.s4, children: children);

  final colours = <(String, Color)>[
    ('black', BW.black),
    ('white', BW.white),
    ('brandBlue', BW.brandBlue),
    ('brandBlueDeep', BW.brandBlueDeep),
    ('brandGrey', BW.brandGrey),
    ('brandLight', BW.brandLight),
    ('ink', bw.ink),
    ('paper', bw.paper),
    ('surface', bw.surface),
    ('surfaceAlt', bw.surfaceAlt),
    ('border', bw.border),
    ('borderStrong', bw.borderStrong),
    ('glassFill', bw.glassFill),
    ('glassBorder', bw.glassBorder),
    ('text', bw.text),
    ('textSecondary', bw.textSecondary),
    ('textMuted', bw.textMuted),
    ('onInk', bw.onInk),
    ('accent', BW.accent),
    ('accentFill', BW.accentFill),
    ('onAccent', BW.onAccent),
    ('accentSoft', bw.accentSoft),
    ('tint', bw.tint),
    ('navFill', bw.navFill),
    ('panel', BW.panel),
    ('onPanel', BW.onPanel),
    ('panelBorder', bw.panelBorder),
    ('targetNumber', bw.targetNumber),
    ('stationNumber', bw.stationNumber),
    ('destructive', bw.destructive),
    ('onDestructive', BW.onDestructive),
    ('shadowTint', BWMetrics.shadowTint),
  ];
  final statuses = <(String, BWStatus)>[
    ('success', bw.success),
    ('warning', bw.warning),
    ('danger', bw.danger),
    ('neutral', bw.neutral),
    ('accentStatus', BW.accentStatus),
    ('hitFirst', bw.hitFirst),
    ('hitSecond', bw.hitSecond),
    ('lost', bw.lost),
  ];

  return [
    section(
      'Colour tokens',
      GalleryGrid(
        columns: breakpoint.tileColumns,
        children: [for (final (label, color) in colours) swatch(label, color)],
      ),
    ),
    section(
      'Status sets',
      Wrap(
        spacing: BWMetrics.s2,
        runSpacing: BWMetrics.s2,
        children: [for (final (label, status) in statuses) BWPill(label, status: status, dot: true)],
      ),
    ),
    section(
      'Record panel numbers',
      BWCard(
        child: Text.rich(
          TextSpan(
            style: BWFont.display(BWTextSize.title3).copyWith(letterSpacing: BWTracking.display),
            children: [
              TextSpan(
                text: 'TARGET 13',
                style: TextStyle(color: bw.targetNumber),
              ),
              TextSpan(
                text: ' · ',
                style: TextStyle(color: bw.ink),
              ),
              TextSpan(
                text: 'STATION 2',
                style: TextStyle(color: bw.stationNumber),
              ),
            ],
          ),
          textAlign: TextAlign.center,
        ),
      ),
    ),
    section(
      'Typography',
      BWCard(
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: BWMetrics.s3,
            children: [
              for (final size in BWTextSize.values) type('inter(${size.name})', BWFont.inter(size), 'Capri Range 25'),
              type('heading', BWFont.heading, 'Heading'),
              type('subheading', BWFont.subheading, 'Subheading'),
              type('body', BWFont.body, 'Body text, Inter Regular'),
              type('secondary', BWFont.secondary, 'Secondary text'),
              type('note', BWFont.note, 'Notes and footers'),
              const BWLabel('Label: field and KPI labels'),
              type('value', BWFont.value(), '0.684 s  20261022-0930-MT'),
              type('inter medium', BWFont.inter(BWTextSize.body, FontWeight.w500), 'Inter Medium'),
              type('inter semibold', BWFont.inter(BWTextSize.body, FontWeight.w600), 'Inter SemiBold'),
              const BWDisplayText('Display · target 13 · station 2'),
              type('display(title)', BWFont.display(BWTextSize.title), 'DISPLAY TITLE'),
              type('valueLarge', BWFont.valueLarge, '22 / 25'),
              type('displaySized(32)', BWFont.displaySized(BWMetrics.s8), 'HERO 88', fixed: true),
              type('readout', BWFont.readout(), '0.000', fixed: true),
              type('interFixed(12)', BWFont.interFixed(BWMetrics.s3), '15-11-2026 11:27', fixed: true),
              type('figuresFixed(12)', BWFont.figuresFixed(BWMetrics.s3), '0.775  32.4 m  88.0%', fixed: true),
              type('numericFixed(24)', BWFont.numericFixed(BWMetrics.s6), 'LIGOWSKY 25', fixed: true),
              Text(
                'Tracking: display ${BWTracking.display} · brand ${BWTracking.brand} · label ${BWTracking.label} · '
                'section ${BWTracking.section} · heading ${BWTracking.heading} · Bebas scale ${BWFont.bebasScale}',
                style: caption(),
              ),
            ],
          ),
        ),
      ),
    ),
    section(
      'Spacing',
      Column(
        spacing: BWMetrics.s2,
        children: [
          bar('s1', BWMetrics.s1),
          bar('s2', BWMetrics.s2),
          bar('s3', BWMetrics.s3),
          bar('s4', BWMetrics.s4),
          bar('s5', BWMetrics.s5),
          bar('s6', BWMetrics.s6),
          bar('s8', BWMetrics.s8),
          bar('s12', BWMetrics.s12),
          bar('gutter', BWMetrics.gutter),
        ],
      ),
    ),
    section(
      'Radii',
      wrap([
        box('XS 4', radius: BWMetrics.radiusXS),
        box('SM 10'),
        box('MD 12', radius: BWMetrics.radiusMD),
        box('item 14', radius: BWMetrics.radiusItem),
        box('LG 16', radius: BWMetrics.radiusLG),
        box('XL 18', radius: BWMetrics.radiusXL),
      ]),
    ),
    section(
      'Strokes',
      wrap([
        box('hairline 1', stroke: BWMetrics.hairline),
        box('stroke 1.5', stroke: BWMetrics.stroke),
        box('rule 2', stroke: BWMetrics.rule),
      ]),
    ),
    section(
      'Shadows',
      wrap([
        box('control', radius: BWMetrics.radiusMD, shadow: BWShadow.control),
        box('card', radius: BWMetrics.radiusLG, shadow: BWShadow.card),
        box('raised', radius: BWMetrics.radiusLG, shadow: BWShadow.raised),
        box('sheet', radius: BWMetrics.radiusXL, shadow: BWShadow.sheet),
        box('none', radius: BWMetrics.radiusMD),
      ]),
    ),
    section(
      'Control sizes',
      Column(
        spacing: BWMetrics.s2,
        children: [
          bar('controlHeight', BWMetrics.controlHeight, vertical: true),
          bar('actionHeight', BWMetrics.actionHeight, vertical: true),
          bar('iconButton', BWMetrics.iconButton, vertical: true),
          bar('minTapTarget (Android)', BWMetrics.minTapTarget, vertical: true),
          bar('statusDot', BWMetrics.statusDot, vertical: true),
          bar('featureBullet', BWMetrics.featureBullet, vertical: true),
        ],
      ),
    ),
    section('Motion', const _MotionDemo()),
    section(
      'This window',
      BWCard(
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: BWMetrics.s6,
            runSpacing: BWMetrics.s3,
            children: [
              BWField('Breakpoint', value: breakpoint.name),
              BWField('Width', value: '${_n(MediaQuery.sizeOf(context).width.roundToDouble())} dp', mono: true),
              BWField('Split', value: AdaptiveSplit.activeOf(context) ? 'master and detail' : 'one column'),
              BWField('Master share', value: '${(breakpoint.masterFraction * 100).round()} %', mono: true),
              BWField('Sidebar', value: '${_n(breakpoint.sidebarWidth)} dp', mono: true),
              BWField('Tile columns', value: '${breakpoint.tileColumns}', mono: true),
              BWField('Tap target', value: '${_n(breakpoint.minTouchTarget)} dp', mono: true),
              BWField('Text scale', value: '${MediaQuery.textScalerOf(context).scale(100).round()} %', mono: true),
              BWField('Reduce motion', value: BWMotion.reduced(context) ? 'on' : 'off'),
            ],
          ),
        ),
      ),
    ),
  ];
}

/// The three timed animations, played by a button. Under reduced motion the dots jump instead of sliding.
class _MotionDemo extends StatefulWidget {
  const _MotionDemo();

  @override
  State<_MotionDemo> createState() => _MotionDemoState();
}

class _MotionDemoState extends State<_MotionDemo> {
  bool _end = false;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final reduced = BWMotion.reduced(context);
    Widget row(String label, BWAnimation animation) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedAlign(
          alignment: _end ? Alignment.centerRight : Alignment.centerLeft,
          duration: reduced ? Duration.zero : animation.duration,
          curve: animation.curve,
          child: const BWStatusDot(BW.accent),
        ),
        Text(
          '$label · ${animation.duration.inMilliseconds} ms',
          style: BWFont.inter(BWTextSize.caption).copyWith(color: bw.textSecondary),
        ),
      ],
    );
    return BWCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: BWMetrics.s3,
        children: [
          row('fast', BWMotion.fast),
          row('standard', BWMotion.standard),
          row('layout', BWMotion.layout),
          Text(
            'appear · spring, response ${BWMotion.appearResponse} s, damping ${BWMotion.appearDampingFraction} · '
            'pressed scale ${BWMotion.pressedScale}, opacity ${BWMotion.pressedOpacity}',
            style: BWFont.inter(BWTextSize.caption).copyWith(color: bw.textMuted),
          ),
          BWSecondaryButton(label: 'Play', onPressed: () => setState(() => _end = !_end)),
        ],
      ),
    );
  }
}
