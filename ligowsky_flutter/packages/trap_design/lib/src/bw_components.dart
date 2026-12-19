import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'bw_color.dart';
import 'bw_metrics.dart';
import 'bw_typography.dart';

// ---- Surfaces

/// Glass card (`.bwCard()` in Swift): paper fill, 1 dp white glass edge, 16 dp radius, blue `card` shadow.
class BWCard extends StatelessWidget {
  /// Creates a card round [child].
  const BWCard({super.key, required this.child, this.padding = BWMetrics.s4});

  /// The content.
  final Widget child;

  /// Padding on all four sides.
  final double padding;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: bw.paper,
        borderRadius: BorderRadius.circular(BWMetrics.radiusLG),
        border: bwHairlineBorder(bw.glassBorder),
        boxShadow: BWShadow.card.boxShadows,
      ),
      child: child,
    );
  }
}

// ---- Text pieces

/// Section title (`BWSectionLabel`, `type.overline`): uppercase, tracked, secondary, no rule. Centred in its card by
/// default (owner's choice, 13 Nov 2026); a trailing control stays on the right edge. Pass `centered: false` for a
/// left-aligned title.
///
/// Title and control sit side by side while both fit whole; at large text sizes the control drops below the title
/// instead of covering it.
class BWSectionLabel extends StatelessWidget {
  /// Creates a section title.
  const BWSectionLabel(this.title, {super.key, this.centered = true, this.trailing});

  /// The title, shown in capitals.
  final String title;

  /// Whether the title sits on the centre line.
  final bool centered;

  /// A control on the right edge.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final label = Semantics(
      header: true,
      child: Text(
        title.toUpperCase(),
        textAlign: centered ? TextAlign.center : TextAlign.start,
        style: BWFont.inter(
          BWTextSize.caption,
          FontWeight.w600,
        ).copyWith(letterSpacing: BWTracking.section, color: BW.of(context).textSecondary),
      ),
    );
    final trailing = this.trailing;
    if (trailing == null) {
      return Align(alignment: centered ? Alignment.center : Alignment.centerLeft, heightFactor: 1, child: label);
    }
    return _FitsOrStacks(centered: centered, spacing: BWMetrics.s2, children: [label, trailing]);
  }
}

/// Lays a label and a trailing control in one row when both fit on one line, else the control under the label.
class _FitsOrStacks extends MultiChildRenderObjectWidget {
  const _FitsOrStacks({required this.centered, required this.spacing, required super.children});
  final bool centered;
  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFitsOrStacks(centered: centered, spacing: spacing);

  @override
  void updateRenderObject(BuildContext context, _RenderFitsOrStacks renderObject) {
    renderObject
      ..centered = centered
      ..spacing = spacing;
  }
}

class _FitsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFitsOrStacks extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FitsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FitsParentData> {
  _RenderFitsOrStacks({required this._centered, required this._spacing});

  bool _centered;
  set centered(bool value) {
    if (value == _centered) return;
    _centered = value;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FitsParentData) child.parentData = _FitsParentData();
  }

  @override
  void performLayout() {
    final label = firstChild!;
    final trailing = childAfter(label)!;
    trailing.layout(BoxConstraints(maxWidth: constraints.maxWidth), parentUsesSize: true);
    final sides = (_centered ? 2 : 1) * (trailing.size.width + _spacing);
    final oneLine = label.getMaxIntrinsicWidth(double.infinity);
    final width = constraints.hasBoundedWidth ? constraints.maxWidth : oneLine + sides;
    final labelData = label.parentData! as _FitsParentData;
    final trailingData = trailing.parentData! as _FitsParentData;
    if (oneLine + sides <= width) {
      label.layout(BoxConstraints(maxWidth: width - sides), parentUsesSize: true);
      final height = math.max(label.size.height, trailing.size.height);
      labelData.offset = Offset(_centered ? (width - label.size.width) / 2 : 0, (height - label.size.height) / 2);
      trailingData.offset = Offset(width - trailing.size.width, (height - trailing.size.height) / 2);
      size = constraints.constrain(Size(width, height));
    } else {
      label.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
      labelData.offset = Offset(_centered ? (width - label.size.width) / 2 : 0, 0);
      trailingData.offset = Offset(_centered ? (width - trailing.size.width) / 2 : 0, label.size.height + _spacing);
      size = constraints.constrain(Size(width, label.size.height + _spacing + trailing.size.height));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// `.card-title`: Bebas Neue display title.
class BWCardTitle extends StatelessWidget {
  /// Creates a card title.
  const BWCardTitle(this.title, {super.key});

  /// The title, shown in capitals.
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(header: true, child: BWDisplayText(title, style: BWTextSize.title3));
}

/// `.vm-field`: small uppercase label over a value.
class BWField extends StatelessWidget {
  /// Creates a field.
  const BWField(this.label, {super.key, required this.value, this.mono = false, this.dim = false});

  /// The label, shown in capitals.
  final String label;

  /// The value under it.
  final String value;

  /// Tabular digits, for ids and times.
  final bool mono;

  /// Muted value.
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: BWMetrics.s1,
        children: [
          BWLabel(label),
          Text(
            value,
            style: (mono ? BWFont.value(BWTextSize.subheadline) : BWFont.secondary).copyWith(
              color: dim ? bw.textMuted : bw.text,
            ),
          ),
        ],
      ),
    );
  }
}

// ---- KPI tile

/// KPI tile: label, large Bebas Neue figure with an optional unit, a sub line. A plain card, as wide as it is given.
class BWKPITile extends StatelessWidget {
  /// Creates a tile.
  const BWKPITile(this.label, {super.key, required this.value, this.unit, this.sub});

  /// The label, shown in capitals.
  final String label;

  /// The figure.
  final String value;

  /// Unit after the figure.
  final String? unit;

  /// A line under the figure.
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final unit = this.unit;
    final sub = this.sub;
    return MergeSemantics(
      child: BWCard(
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: BWMetrics.s2,
            children: [
              BWLabel(label, color: bw.textMuted),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 3,
                children: [
                  // a number never breaks across lines: it shrinks instead
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: BWFont.valueLarge.copyWith(color: bw.ink, letterSpacing: 0.5),
                      ),
                    ),
                  ),
                  if (unit != null)
                    Text(
                      unit.toUpperCase(),
                      softWrap: false,
                      style: BWFont.inter(
                        BWTextSize.caption,
                        FontWeight.w600,
                      ).copyWith(letterSpacing: BWTracking.label, color: bw.textMuted),
                    ),
                ],
              ),
              if (sub != null) Text(sub, style: BWFont.inter(BWTextSize.caption).copyWith(color: bw.textMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Pills and dots

/// `.status-dot`: 8 dp circle.
class BWStatusDot extends StatelessWidget {
  /// Creates a dot.
  const BWStatusDot(this.color, {super.key});

  /// Its colour.
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: BWMetrics.statusDot,
    height: BWMetrics.statusDot,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Chip (`BWPill`: `.status-badge`, `.vm-badge`, `.hint-pill`): capsule with a 1.5 dp border and small text.
/// Shows its full text at every size.
class BWPill extends StatelessWidget {
  /// Creates a pill; [status] defaults to the neutral grey set.
  const BWPill(this.text, {super.key, this.status, this.dot = false, this.uppercase = false});

  /// The text.
  final String text;

  /// Colours.
  final BWStatus? status;

  /// A leading status dot.
  final bool dot;

  /// Capitals, tracked.
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    final status = this.status ?? BW.of(context).neutral;
    final style = uppercase
        ? BWFont.inter(BWTextSize.caption2, FontWeight.w600).copyWith(letterSpacing: 0.5)
        : BWFont.value(BWTextSize.caption);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s3, vertical: 5),
      decoration: ShapeDecoration(
        color: status.background,
        shape: StadiumBorder(
          side: BorderSide(color: status.border, width: BWMetrics.borderStroke),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (dot) BWStatusDot(status.dot),
          Text(uppercase ? text.toUpperCase() : text, softWrap: false, style: style.copyWith(color: status.foreground)),
        ],
      ),
    );
  }
}

// ---- Buttons

/// Tap, press state, keyboard activation, focus ring, button semantics and the 48 dp tap target, shared by every
/// button of the design system.
class BWPressable extends StatefulWidget {
  /// Creates a pressable area; [builder] draws it for the current pressed state.
  const BWPressable({
    super.key,
    required this.onPressed,
    required this.builder,
    this.semanticLabel,
    this.semanticHint,
    this.selected,
    this.identifier,
  });

  /// Called on tap, Enter or Space; null disables the button.
  final VoidCallback? onPressed;

  /// Draws the button.
  final Widget Function(BuildContext context, bool pressed) builder;

  /// Spoken label; when set, the drawn content is not read a second time.
  final String? semanticLabel;

  /// What a screen reader adds after the label: what the button does, or why it does nothing now.
  final String? semanticHint;

  /// Whether this is the chosen one of a set (a nav item, a choice); null when it is not part of a set.
  final bool? selected;

  /// Identifier for UI tests (`nav.record`).
  final String? identifier;

  @override
  State<BWPressable> createState() => _BWPressableState();
}

class _BWPressableState extends State<BWPressable> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    final enabled = onPressed != null;
    final label = widget.semanticLabel;
    final drawn = widget.builder(context, _pressed && enabled);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      hint: widget.semanticHint,
      selected: widget.selected,
      identifier: widget.identifier,
      container: true,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: BWMetrics.minTapTarget, minHeight: BWMetrics.minTapTarget),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
                  border: _focused ? Border.all(color: BW.of(context).ink, width: BWMetrics.borderRule) : null,
                ),
                child: label == null ? drawn : ExcludeSemantics(child: drawn),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The pressed shrink of the filled and outlined buttons. Under reduced motion the button does not move; the colour
/// and opacity change still fade.
class BWPressEffect extends StatelessWidget {
  /// Creates the effect.
  const BWPressEffect({super.key, required this.pressed, this.fades = false, required this.child});

  /// Whether the button is held down.
  final bool pressed;

  /// Whether the pressed button also dims (filled buttons).
  final bool fades;

  /// The button.
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: pressed && !BWMotion.reduced(context) ? BWMotion.pressedScale : 1,
    duration: BWMotion.fast.duration,
    curve: BWMotion.fast.curve,
    child: AnimatedOpacity(
      opacity: pressed && fades ? BWMotion.pressedOpacity : 1,
      duration: BWMotion.fast.duration,
      curve: BWMotion.fast.curve,
      child: child,
    ),
  );
}

/// The body of a full-width button: fill, edge, shadow, an optional icon and the label.
class _ButtonBody extends StatelessWidget {
  const _ButtonBody({
    required this.label,
    required this.icon,
    required this.height,
    required this.fill,
    required this.foreground,
    required this.style,
    this.edge,
    this.shadow = BWShadow.none,
    this.leading,
  });

  final String label;
  final IconData? icon;
  final Widget? leading;
  final double height;
  final Color fill;
  final Color foreground;
  final TextStyle style;
  final Color? edge;
  final BWShadow shadow;

  @override
  Widget build(BuildContext context) {
    final edge = this.edge;
    final icon = this.icon;
    final leading = this.leading;
    // as tall as the label needs, never as tall as the space offered
    final body = Center(
      heightFactor: 1,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: BWMetrics.s2,
        children: [
          if (icon != null) Icon(icon, color: foreground, size: BWMetrics.s5, applyTextScaling: true),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: style.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
    return AnimatedContainer(
      duration: BWMotion.fast.duration,
      curve: BWMotion.fast.curve,
      width: double.infinity,
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s4, vertical: BWMetrics.s2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
        border: edge == null ? null : bwHairlineBorder(edge),
        boxShadow: shadow.boxShadows,
      ),
      // a leading widget sits at the start edge; the label stays centred on the button and clear of it
      child: leading == null
          ? body
          : Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s8),
                  child: body,
                ),
                leading,
              ],
            ),
    );
  }
}

/// Primary button (`.bwPrimary`): deep brand-blue fill, white Inter SemiBold, 48 dp tall, 12 dp radius.
class BWPrimaryButton extends StatelessWidget {
  /// Creates a primary button; a null [onPressed] disables it.
  const BWPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.semanticHint,
    this.height = BWMetrics.controlHeight,
  });

  /// The text.
  final String label;

  /// Called on tap.
  final VoidCallback? onPressed;

  /// A leading icon.
  final IconData? icon;

  /// A widget at the start edge (a status badge); the label stays centred.
  final Widget? leading;

  /// What a screen reader adds after the label.
  final String? semanticHint;

  /// Minimum height; grows with the text size.
  final double height;

  @override
  Widget build(BuildContext context) => BWPressable(
    onPressed: onPressed,
    semanticHint: semanticHint,
    builder: (context, pressed) => BWPressEffect(
      pressed: pressed,
      fades: true,
      child: _ButtonBody(
        label: label,
        icon: icon,
        leading: leading,
        height: height,
        fill: BW.accentFill,
        foreground: BW.onAccent,
        style: BWFont.inter(BWTextSize.headline, FontWeight.w600),
        shadow: onPressed != null ? BWShadow.control : BWShadow.none,
      ),
    ),
  );
}

/// Secondary, glass button (`.bwSecondary`): white glass fill, white edge, blue `control` shadow, ink Inter Medium.
class BWSecondaryButton extends StatelessWidget {
  /// Creates a glass button; a null [onPressed] disables it.
  const BWSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = BWMetrics.actionHeight,
    this.semanticHint,
  });

  /// The text.
  final String label;

  /// Called on tap.
  final VoidCallback? onPressed;

  /// A leading icon.
  final IconData? icon;

  /// Minimum drawn height; grows with the text size.
  final double height;

  /// What a screen reader adds after the label.
  final String? semanticHint;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return BWPressable(
      onPressed: onPressed,
      semanticHint: semanticHint,
      builder: (context, pressed) => BWPressEffect(
        pressed: pressed,
        child: _ButtonBody(
          label: label,
          icon: icon,
          height: height,
          fill: pressed ? bw.accentSoft : bw.glassFill,
          foreground: bw.ink,
          style: BWFont.inter(BWTextSize.body, FontWeight.w500),
          edge: bw.glassBorder,
          shadow: BWShadow.control,
        ),
      ),
    );
  }
}

/// Destructive button (`.bwDestructive`): for delete and NO TARGET-style actions.
class BWDestructiveButton extends StatelessWidget {
  /// Creates a destructive button; a null [onPressed] disables it.
  const BWDestructiveButton({super.key, required this.label, required this.onPressed, this.icon});

  /// The text.
  final String label;

  /// Called on tap.
  final VoidCallback? onPressed;

  /// A leading icon.
  final IconData? icon;

  @override
  Widget build(BuildContext context) => BWPressable(
    onPressed: onPressed,
    builder: (context, pressed) => BWPressEffect(
      pressed: pressed,
      fades: true,
      child: _ButtonBody(
        label: label,
        icon: icon,
        height: BWMetrics.actionHeight,
        fill: BW.of(context).destructive,
        foreground: BW.onDestructive,
        style: BWFont.inter(BWTextSize.headline, FontWeight.w600),
      ),
    ),
  );
}

/// Icon button (`.bwIcon`): 44 dp square in a 48 dp tap target, glass fill and edge; on a panel, a faint white fill.
class BWIconButton extends StatelessWidget {
  /// Creates an icon button. [semanticLabel] is what a screen reader says.
  const BWIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.onInk = false,
  });

  /// The icon.
  final IconData icon;

  /// Spoken label.
  final String semanticLabel;

  /// Called on tap.
  final VoidCallback? onPressed;

  /// Whether the button sits on a black panel.
  final bool onInk;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return BWPressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      builder: (context, pressed) => AnimatedContainer(
        duration: BWMotion.fast.duration,
        curve: BWMotion.fast.curve,
        width: BWMetrics.iconButton,
        height: BWMetrics.iconButton,
        decoration: BoxDecoration(
          color: onInk ? BW.panelOverlay(pressed ? 0.22 : 0.08) : (pressed ? bw.accentSoft : bw.glassFill),
          borderRadius: BorderRadius.circular(BWMetrics.radiusMD),
          border: bwHairlineBorder(onInk ? BW.panelOverlay(0.15) : bw.glassBorder),
        ),
        child: Icon(icon, size: BWMetrics.s5, color: onInk ? BW.onPanel : bw.ink),
      ),
    );
  }
}

// ---- Table

/// Largest text scale inside table cells: seven columns on a phone cannot hold the largest sizes, so cells stop
/// growing here and then shrink to fit.
const double _tableMaxTextScale = 1.35;

/// One column of a table row or header: an equal share of the width (or [maxWidth] for a narrow column), one line,
/// shrinking to fit before it would wrap or clip. Must be a direct child of [BWTableRow] or [BWTableHeader].
class BWTableCell extends StatelessWidget {
  /// Creates a cell.
  const BWTableCell({super.key, required this.child, this.alignment = Alignment.centerLeft, this.maxWidth});

  /// The value.
  final Widget child;

  /// Where the value sits in its column; `Alignment.center` for report tables.
  final Alignment alignment;

  /// Fixed width of a narrow column (a number, a code), so the wide ones get the rest of the row.
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final leading = alignment == Alignment.centerLeft;
    final maxWidth = this.maxWidth;
    final cell = Padding(
      padding: leading
          ? const EdgeInsets.only(right: BWMetrics.s1)
          : const EdgeInsets.symmetric(horizontal: BWMetrics.s1 / 2),
      child: Align(
        alignment: alignment,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: _tableMaxTextScale,
          child: FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: child),
        ),
      ),
    );
    return maxWidth == null ? Expanded(child: cell) : SizedBox(width: maxWidth, child: cell);
  }
}

/// Table header: deep brand-blue row with uppercase white labels (5.7:1).
class BWTableHeader extends StatelessWidget {
  /// Creates a header. [maxWidths] gives a fixed width per column, matching the rows' cells; missing entries share
  /// the rest equally.
  const BWTableHeader(this.columns, {super.key, this.alignment = Alignment.centerLeft, this.maxWidths = const []});

  /// Column titles, shown in capitals.
  final List<String> columns;

  /// Where each title sits in its column.
  final Alignment alignment;

  /// Fixed widths by column index.
  final List<double> maxWidths;

  @override
  Widget build(BuildContext context) => Container(
    color: BW.accentFill,
    padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s3, vertical: 10),
    child: Row(
      children: [
        for (final (i, column) in columns.indexed)
          BWTableCell(
            alignment: alignment,
            maxWidth: i < maxWidths.length ? maxWidths[i] : null,
            child: Semantics(
              header: true,
              child: Text(
                column.toUpperCase(),
                maxLines: 1,
                style: BWFont.inter(
                  BWTextSize.caption2,
                  FontWeight.w600,
                ).copyWith(letterSpacing: 0.8, color: BW.onAccent),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Table row (`.bwTableRow(index:)`): zebra background and a hairline under the row. [cells] are [BWTableCell]s.
class BWTableRow extends StatelessWidget {
  /// Creates a row.
  const BWTableRow({super.key, required this.index, required this.cells});

  /// Row number from 0; even rows are paper, odd rows the alternate surface.
  final int index;

  /// The cells, on the header's grid.
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: BWMetrics.s3, vertical: 10),
      decoration: BoxDecoration(
        color: index.isEven ? bw.paper : bw.surfaceAlt,
        border: Border(bottom: bwHairlineSide(bw.border)),
      ),
      child: Row(children: cells),
    );
  }
}

// ---- Ink panel

/// Black panel with faint circular rings and white text, black in both appearances (timer readout, round complete).
/// In dark mode a faint white edge keeps it apart from the black page.
class BWInkPanel extends StatelessWidget {
  /// Creates a panel round [child].
  const BWInkPanel({super.key, required this.child});

  /// The content; text and icons default to white.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(BWMetrics.radiusLG);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: BWShadow.card.boxShadows),
      child: Container(
        foregroundDecoration: BoxDecoration(borderRadius: radius, border: bwHairlineBorder(BW.of(context).panelBorder)),
        child: ClipRRect(
          borderRadius: radius,
          child: CustomPaint(
            painter: const _RingsPainter(),
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: BW.onPanel),
                child: IconTheme.merge(
                  data: const IconThemeData(color: BW.onPanel),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = BW.panel);
    final centre = size.center(Offset.zero);
    void ring(double diameter, Offset offset, double opacity) => canvas.drawCircle(
      centre + offset,
      diameter / 2 - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = BW.panelOverlay(opacity),
    );
    ring(450, const Offset(180, -180), 0.08);
    ring(350, const Offset(-160, 160), 0.05);
  }

  @override
  bool shouldRepaint(_RingsPainter oldDelegate) => false;
}
