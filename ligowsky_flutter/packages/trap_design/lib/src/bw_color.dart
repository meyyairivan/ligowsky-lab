import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Theme, ThemeExtension;

import 'token_values.dart';
import 'tokens.dart';

/// One status set: text, fill, edge and dot (`BW.Status` in Swift).
@immutable
class BWStatus {
  /// Creates a status set.
  const BWStatus({required this.foreground, required this.background, required this.border, required this.dot});

  /// Text and icons.
  final Color foreground;

  /// Fill behind the text.
  final Color background;

  /// Edge of the pill or box.
  final Color border;

  /// The 8 dp status dot.
  final Color dot;

  /// Linear interpolation between two sets, for theme animation.
  static BWStatus lerp(BWStatus a, BWStatus b, double t) => BWStatus(
    foreground: Color.lerp(a.foreground, b.foreground, t)!,
    background: Color.lerp(a.background, b.background, t)!,
    border: Color.lerp(a.border, b.border, t)!,
    dot: Color.lerp(a.dot, b.dot, t)!,
  );
}

/// The palette: Flat Glass · Brand Blue, the Dart twin of `BW` in `BWColor.swift`.
///
/// Five brand colours: blue #2596BE, grey #666666, light grey #EBEAEA, black and white; green, amber and red only
/// for real status. Colours that do not change with the appearance are static constants; the ones Swift builds with
/// `Color.dynamic(light:dark:)` are fields of the two instances [BW.light] and [BW.dark], carried on the theme as a
/// [ThemeExtension] and read with [BW.of]. Contrast is checked against WCAG AA (4.5:1 for text) in
/// `test/contrast_test.dart`.
@immutable
class BW extends ThemeExtension<BW> {
  /// Creates a palette. Use [BW.light] and [BW.dark]; this is public for tests of other themes only.
  const BW({
    required this.ink,
    required this.paper,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.borderStrong,
    required this.glassFill,
    required this.glassBorder,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.onInk,
    required this.accentSoft,
    required this.tint,
    required this.navFill,
    required this.panelBorder,
    required this.success,
    required this.warning,
    required this.danger,
    required this.targetNumber,
    required this.stationNumber,
    required this.destructive,
  });

  // ---- brand

  /// Black.
  static const Color black = tBlack;

  /// White.
  static const Color white = tWhite;

  /// Brand blue (`brand.primary`). Fills, bars, rules, selection. Not for text on light backgrounds (2.8:1).
  static const Color brandBlue = tBrandBlue;

  /// Deep brand blue (`brand.link`). Carries white text at 5.7:1 and reads as text on light backgrounds at 4.7:1.
  static const Color brandBlueDeep = tBrandBlueDeep;

  /// Brand grey (`brand.secondary`).
  static const Color brandGrey = tBrandGrey;

  /// Brand light grey (`brand.tertiary`).
  static const Color brandLight = tBrandLight;

  // ---- semantic, light / dark

  /// The strongest text: scores, titles, values. Black, white in dark mode.
  final Color ink;

  /// Card and sheet background: the theme's glass as an opaque colour, so zebra rows and stacked cards keep one shade.
  final Color paper;

  /// Page background (`theme.bg`): flat, no gradients.
  final Color surface;

  /// Zebra rows and quiet boxes.
  final Color surfaceAlt;

  /// Hairlines and dividers (`theme.divider`).
  final Color border;

  /// Control borders (`theme.outline`, grey at 35 %).
  final Color borderStrong;

  /// Glass buttons and icon buttons (`glassStrong`, white 60 % / 8 %).
  final Color glassFill;

  /// The glass edge round cards and buttons (`glassBorder`, white 85 % / 16 %).
  final Color glassBorder;

  /// Body text.
  final Color text;

  /// Secondary text and field labels. 7.0:1 on [surface].
  final Color textSecondary;

  /// Muted text, units, hints (`theme.textMuted`, brand grey). 4.8:1 on [surface], 5.3:1 on [paper].
  final Color textMuted;

  /// Text on an ink fill.
  final Color onInk;

  /// Translucent fills on ink panels.
  Color inkOverlay(double opacity) => onInk.withValues(alpha: opacity);

  // ---- accent

  /// Brand blue for non-text marks: bars, rules, the current target, chart fills.
  static const Color accent = brandBlue;

  /// Filled controls that carry white text: primary buttons, selected choices, table headers (5.7:1).
  static const Color accentFill = brandBlueDeep;

  /// Text and icons on [accentFill].
  static const Color onAccent = white;

  /// Selected rows and soft highlights (`primaryTint`, blue 14 % / 24 %).
  final Color accentSoft;

  /// Tint (toggles, links, bottom-nav icons and labels): deep blue on light screens, brand blue on dark.
  final Color tint;

  /// The bottom nav's glass (`navSurface`, white 65 % / black 88 %).
  final Color navFill;

  // ---- panel

  /// The timer readout and the round-complete panel: black in both appearances, for sunlight on the range.
  static const Color panel = black;

  /// Text on [panel].
  static const Color onPanel = white;

  /// Edge of a [panel] so it stays a shape on the black dark-mode page.
  final Color panelBorder;

  /// Translucent fills and rings on a [panel].
  static Color panelOverlay(double opacity) => onPanel.withValues(alpha: opacity);

  // ---- status (the only colour in the system)

  /// #065F46 on #ECFDF5, border #A7F3D0, dot #10B981.
  final BWStatus success;

  /// #92400E on #FFFBEB, border #FDE68A, dot #F59E0B.
  final BWStatus warning;

  /// #991B1B on #FEF2F2, border #FECACA, dot #EF4444.
  final BWStatus danger;

  /// Grey pill (`.status-badge`, `.vm-badge-info`).
  BWStatus get neutral => BWStatus(foreground: textSecondary, background: surface, border: border, dot: textMuted);

  /// Selected choice: deep blue fill, white text.
  static const BWStatus accentStatus = BWStatus(
    foreground: onAccent,
    background: accentFill,
    border: accentFill,
    dot: onAccent,
  );

  // ---- shooting domain

  /// Hit with the first shot (G).
  BWStatus get hitFirst => success;

  /// Hit with the second shot (Y).
  BWStatus get hitSecond => warning;

  /// Lost (R).
  BWStatus get lost => danger;

  /// Target number on the Record panel ("TARGET 25"): amber-700 on light (4.6:1 on [paper]), amber-400 on dark.
  final Color targetNumber;

  /// Station number on the Record panel ("STATION 2"): emerald-700 on light (5.1:1 on [paper]), emerald-400 on dark.
  final Color stationNumber;

  /// Destructive button (`.btn-danger-red` #DC3545). Dark fill is red-600 so white text keeps 4.5:1.
  final Color destructive;

  /// Text on [destructive], white in both appearances.
  static const Color onDestructive = white;

  /// The light appearance.
  static final BW light = BW.fromTokens(tokenLight);

  /// The dark appearance.
  static final BW dark = BW.fromTokens(tokenDark);

  /// The palette built from one appearance of the generated tokens (`tokens.dart`).
  static BW fromTokens(ThemeTokenValues t) => BW(
    ink: t.ink,
    paper: t.paper,
    surface: t.surface,
    surfaceAlt: t.surfaceAlt,
    border: t.border,
    borderStrong: t.borderStrong,
    glassFill: t.glassFill,
    glassBorder: t.glassBorder,
    text: t.text,
    textSecondary: t.textSecondary,
    textMuted: t.textMuted,
    onInk: t.onInk,
    accentSoft: t.accentSoft,
    tint: t.tint,
    navFill: t.navFill,
    panelBorder: t.panelBorder,
    success: _status(t.success),
    warning: _status(t.warning),
    danger: _status(t.danger),
    targetNumber: t.targetNumber,
    stationNumber: t.stationNumber,
    destructive: t.destructive,
  );

  static BWStatus _status(TokenStatus s) =>
      BWStatus(foreground: s.foreground, background: s.background, border: s.border, dot: s.dot);

  /// The palette for a brightness.
  static BW forBrightness(Brightness brightness) => brightness == Brightness.dark ? dark : light;

  /// The palette of the nearest theme; without the extension, the one matching the theme's brightness.
  static BW of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<BW>() ?? forBrightness(theme.brightness);
  }

  @override
  BW copyWith() => this;

  @override
  BW lerp(covariant BW? other, double t) {
    if (other == null || identical(other, this)) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return BW(
      ink: c(ink, other.ink),
      paper: c(paper, other.paper),
      surface: c(surface, other.surface),
      surfaceAlt: c(surfaceAlt, other.surfaceAlt),
      border: c(border, other.border),
      borderStrong: c(borderStrong, other.borderStrong),
      glassFill: c(glassFill, other.glassFill),
      glassBorder: c(glassBorder, other.glassBorder),
      text: c(text, other.text),
      textSecondary: c(textSecondary, other.textSecondary),
      textMuted: c(textMuted, other.textMuted),
      onInk: c(onInk, other.onInk),
      accentSoft: c(accentSoft, other.accentSoft),
      tint: c(tint, other.tint),
      navFill: c(navFill, other.navFill),
      panelBorder: c(panelBorder, other.panelBorder),
      success: BWStatus.lerp(success, other.success, t),
      warning: BWStatus.lerp(warning, other.warning, t),
      danger: BWStatus.lerp(danger, other.danger, t),
      targetNumber: c(targetNumber, other.targetNumber),
      stationNumber: c(stationNumber, other.stationNumber),
      destructive: c(destructive, other.destructive),
    );
  }
}
