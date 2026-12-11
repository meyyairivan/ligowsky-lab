import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, PopupMenuItem, showMenu;

import 'bw_color.dart';
import 'bw_components.dart';
import 'bw_metrics.dart';
import 'bw_typography.dart';

/// One place in [BWBottomNav].
@immutable
class BWNavItem<T> {
  /// Creates a nav item.
  const BWNavItem(this.id, {required this.title, required this.icon});

  /// What [BWBottomNav.onSelect] receives.
  final T id;

  /// The label under the icon.
  final String title;

  /// The icon (a filled Material icon, where Swift uses a filled SF Symbol).
  final IconData icon;
}

/// The theme's bottom navigation (`BWBottomNav` in Swift): a 16 dp frosted glass bar with the blue `card` shadow.
/// Each item is an icon over a label in the tint colour; the selected one sits on a 14 dp deep-blue tile in white.
/// Items in [more] share the last slot, a menu that takes the selected item's icon and title while one of them is
/// open. A nav bar does not grow with the text size beyond [maxTextScale].
class BWBottomNav<T extends Object> extends StatelessWidget {
  /// Creates the bar.
  const BWBottomNav({
    super.key,
    required this.items,
    this.more = const [],
    required this.selection,
    required this.onSelect,
  });

  /// The places with their own slot.
  final List<BWNavItem<T>> items;

  /// The places behind the More menu.
  final List<BWNavItem<T>> more;

  /// The open place.
  final T selection;

  /// Called with the id of the place the shooter picked.
  final ValueChanged<T> onSelect;

  /// Largest text scale the labels follow.
  static const double maxTextScale = 1.3;

  /// Minimum height of one item.
  static const double itemHeight = 52;

  Future<void> _openMore(BuildContext context) async {
    final button = context.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final bw = BW.of(context);
    final picked = await showMenu<T>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromPoints(
          button.localToGlobal(Offset.zero, ancestor: overlay),
          button.localToGlobal(button.size.bottomRight(Offset.zero), ancestor: overlay),
        ),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final item in more)
          PopupMenuItem<T>(
            value: item.id,
            child: Row(
              spacing: BWMetrics.s3,
              children: [
                Icon(item.icon, color: bw.tint, size: BWMetrics.s6),
                Flexible(
                  child: Text(item.title, style: BWFont.body.copyWith(color: bw.text)),
                ),
              ],
            ),
          ),
      ],
    );
    if (picked != null) onSelect(picked);
  }

  @override
  Widget build(BuildContext context) {
    final bw = BW.of(context);
    final radius = BorderRadius.circular(BWMetrics.radiusLG);
    final open = more.where((item) => item.id == selection).firstOrNull;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: maxTextScale,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: BWShadow.card.boxShadows),
        child: ClipRRect(
          borderRadius: radius,
          // the theme's glass: frosted backdrop under the fill, so content scrolling behind stays unread
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: BWMetrics.navBlurSigma, sigmaY: BWMetrics.navBlurSigma),
            child: Container(
              padding: const EdgeInsets.all(BWMetrics.s1 + 2),
              decoration: BoxDecoration(
                color: bw.navFill,
                borderRadius: radius,
                border: bwHairlineBorder(bw.glassBorder),
              ),
              child: Row(
                spacing: BWMetrics.s1,
                children: [
                  for (final item in items)
                    Expanded(
                      child: _NavButton(
                        title: item.title,
                        icon: item.icon,
                        selected: item.id == selection,
                        identifier: 'nav.${item.title.toLowerCase()}',
                        semanticLabel: item.title,
                        onPressed: () => onSelect(item.id),
                      ),
                    ),
                  if (more.isNotEmpty)
                    Expanded(
                      child: Builder(
                        builder: (context) => _NavButton(
                          title: open?.title ?? 'More',
                          icon: open?.icon ?? Icons.more_horiz,
                          selected: open != null,
                          identifier: 'nav.more',
                          semanticLabel: open == null ? 'More' : 'More, ${open.title}',
                          onPressed: () => unawaited(_openMore(context)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Icon over label; deep-blue tile with white content when selected.
class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.title,
    required this.icon,
    required this.selected,
    required this.identifier,
    required this.semanticLabel,
    required this.onPressed,
  });

  final String title;
  final IconData icon;
  final bool selected;
  final String identifier;
  final String semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = selected ? BW.onAccent : BW.of(context).tint;
    return BWPressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      selected: selected,
      identifier: identifier,
      builder: (context, pressed) => AnimatedContainer(
        duration: BWMotion.fast.duration,
        curve: BWMotion.fast.curve,
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: BWBottomNav.itemHeight),
        decoration: BoxDecoration(
          color: selected ? BW.accentFill : BW.accentFill.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(BWMetrics.radiusItem),
          boxShadow: selected ? BWShadow.control.boxShadows : const [],
        ),
        // as tall as the icon and label need, never as tall as the space offered
        child: Center(
          heightFactor: 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              SizedBox(
                height: BWMetrics.s6,
                child: Icon(icon, size: 22, color: color),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: BWFont.inter(
                    BWTextSize.caption2,
                    selected ? FontWeight.w600 : FontWeight.w500,
                  ).copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
