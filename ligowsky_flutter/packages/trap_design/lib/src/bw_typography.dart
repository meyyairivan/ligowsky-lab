import 'package:flutter/widgets.dart';

import 'bw_color.dart';
import 'tokens.dart';

/// The theme's type scale by text style, in dp at the default text size: the twin of `BWFont.size(_:)`.
enum BWTextSize {
  /// 28.
  largeTitle(tTypeLargeTitle),

  /// 24.
  title(tTypeTitle),

  /// 20.
  title2(tTypeTitle2),

  /// 18.
  title3(tTypeTitle3),

  /// 16.
  headline(tTypeHeadline),

  /// 15.
  body(tTypeBody),

  /// 14.
  callout(tTypeCallout),

  /// 14.
  subheadline(tTypeSubheadline),

  /// 13.
  footnote(tTypeFootnote),

  /// 12.
  caption(tTypeCaption),

  /// 11.
  caption2(tTypeCaption2);

  const BWTextSize(this.size);

  /// Size in dp before the system text scale.
  final double size;
}

/// PostScript names of the bundled faces (`BWFont.Face`). Flutter selects by family and weight; the names are kept
/// so the token test can show the same four files are used.
abstract final class BWFace {
  /// Inter 400.
  static const String regular = 'Inter-Regular';

  /// Inter 500.
  static const String medium = 'Inter-Medium';

  /// Inter 600, the heaviest weight: the theme never goes to 700.
  static const String semibold = 'Inter-SemiBold';

  /// Bebas Neue.
  static const String numeric = 'BebasNeue-Regular';
}

/// Typography of the Flat Glass theme: Inter 400/500/600 for text, Bebas Neue for display titles and big numbers.
/// The Dart twin of `BWFont` in `BWTypography.swift`.
///
/// Both faces are bundled in this package (SIL OFL 1.1, `fonts/`). Every style follows the system text scale through
/// `Text`; the styles the Swift app keeps at a fixed size ([readout], [displaySized], [interFixed], [numericFixed],
/// [figuresFixed]) are shown with `BWFixedText`. Values keep tabular digits so columns of times line up.
abstract final class BWFont {
  /// The package the fonts are declared in.
  static const String package = 'trap_design';

  /// Family of the text face.
  static const String interFamily = 'Inter';

  /// Family of the display face.
  static const String numericFamily = 'BebasNeue';

  /// Bebas Neue sits smaller than Inter at the same size (tall caps, narrow); this keeps titles and figures at the
  /// visual size the layout was made for.
  static const double bebasScale = tTypeBebasScale;

  /// Default size of [readout].
  static const double readoutSize = tTypeReadoutSize;

  /// Size of [readout] on the Timer page of a tablet, where the page has room: read from a few steps away. The
  /// figure is still scaled down to the panel's width.
  static const double readoutLargeSize = readoutSize * 4;

  /// Added to the Bebas title size for [valueLarge].
  static const double valueLargeExtra = tTypeValueLargeExtra;

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  /// 700 and above map to SemiBold, under 500 to Regular.
  static FontWeight _weight(FontWeight weight) =>
      weight.value >= 600 ? FontWeight.w600 : (weight.value >= 500 ? FontWeight.w500 : FontWeight.w400);

  /// Inter at a text style and weight.
  static TextStyle inter([BWTextSize style = BWTextSize.body, FontWeight weight = FontWeight.w400]) =>
      TextStyle(fontFamily: interFamily, package: package, fontSize: style.size, fontWeight: _weight(weight));

  /// Inter at a fixed size, for printed pages (the scorecard). Contextual alternates are off: Inter swaps "-" and
  /// ":" between digits for glyphs that have no character, and a PDF's text layer then loses them.
  static TextStyle interFixed(double size, [FontWeight weight = FontWeight.w400]) => TextStyle(
    fontFamily: interFamily,
    package: package,
    fontSize: size,
    fontWeight: _weight(weight),
    fontFeatures: const [FontFeature.disable('calt')],
  );

  /// Figures that must line up on a printed page: the system face with tabular digits (not Inter, whose tabular
  /// digits are glyphs with no character in a PDF text layer).
  static TextStyle figuresFixed(double size, [FontWeight weight = FontWeight.w400]) =>
      TextStyle(fontSize: size, fontWeight: _weight(weight), fontFeatures: _tabular);

  /// [figuresFixed] at a text style's size.
  static TextStyle figures(BWTextSize style, [FontWeight weight = FontWeight.w600]) => figuresFixed(style.size, weight);

  /// Bebas Neue at a fixed size, for printed pages.
  static TextStyle numericFixed(double size) =>
      TextStyle(fontFamily: numericFamily, package: package, fontSize: size, fontFeatures: _tabular);

  /// Display: Bebas Neue, uppercase titles ("TARGET 13 · STATION 2", session ids).
  static TextStyle display([BWTextSize style = BWTextSize.title2]) =>
      TextStyle(fontFamily: numericFamily, package: package, fontSize: style.size * bebasScale);

  /// Fixed-size display for hero numbers that should not grow without bound (scorecard, KPI).
  static TextStyle displaySized(double size) =>
      TextStyle(fontFamily: numericFamily, package: package, fontSize: size * bebasScale);

  /// Heading in the body face (`type.h1`, 600).
  static final TextStyle heading = inter(BWTextSize.title, FontWeight.w600);

  /// Card and sheet headings (`type.subtitle`).
  static final TextStyle subheading = inter(BWTextSize.title3, FontWeight.w600);

  /// Body (`type.body`, 15).
  static final TextStyle body = inter();

  /// Secondary text (14).
  static final TextStyle secondary = inter(BWTextSize.subheadline);

  /// Notes and footers (`type.caption`).
  static final TextStyle note = inter(BWTextSize.footnote);

  /// Field and KPI labels: 11 / 600 / uppercase / tracked (`type.micro`). Shown with `BWLabel`.
  static final TextStyle label = inter(BWTextSize.caption2, FontWeight.w600);

  /// Values that must line up: times, scores, ids. Inter with tabular digits.
  static TextStyle value([BWTextSize style = BWTextSize.body, FontWeight weight = FontWeight.w600]) =>
      inter(style, weight).copyWith(fontFeatures: _tabular);

  /// Big figure (`type.figure`): Bebas Neue with tabular digits. Scores, KPI values.
  static final TextStyle valueLarge = TextStyle(
    fontFamily: numericFamily,
    package: package,
    fontSize: BWTextSize.title.size * bebasScale + valueLargeExtra,
    fontFeatures: _tabular,
  );

  /// The timer readout (0.000): Bebas Neue, shown at a fixed size so the digits never jump.
  static TextStyle readout([double size = readoutSize]) => TextStyle(
    fontFamily: numericFamily,
    package: package,
    fontSize: size * bebasScale,
    fontFeatures: _tabular,
    height: 1,
  );
}

/// Letter spacing in dp: the twin of `BWTracking`.
abstract final class BWTracking {
  /// Bebas titles.
  static const double display = tTrackingDisplay;

  /// The brand line.
  static const double brand = tTrackingBrand;

  /// `type.micro`.
  static const double label = tTrackingLabel;

  /// `type.overline`.
  static const double section = tTrackingSection;

  /// `type.h1`.
  static const double heading = tTrackingHeading;
}

/// Uppercase, tracked, secondary small label (`.bwLabel()` in Swift).
class BWLabel extends StatelessWidget {
  /// Creates a label; [color] defaults to `BW.textSecondary`.
  const BWLabel(this.text, {super.key, this.color});

  /// The label, shown in capitals.
  final String text;

  /// Text colour.
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: BWFont.label.copyWith(letterSpacing: BWTracking.label, color: color ?? BW.of(context).textSecondary),
  );
}

/// Display text (`.bwDisplay(_:)` in Swift): Bebas Neue, uppercase, tracked, ink.
class BWDisplayText extends StatelessWidget {
  /// Creates a display title.
  const BWDisplayText(this.text, {super.key, this.style = BWTextSize.title2, this.color});

  /// The title, shown in capitals.
  final String text;

  /// Its size on the type scale.
  final BWTextSize style;

  /// Text colour; ink by default.
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: BWFont.display(style).copyWith(letterSpacing: BWTracking.display, color: color ?? BW.of(context).ink),
  );
}

/// Text that does not follow the system text scale: the timer readout and printed pages.
class BWFixedText extends StatelessWidget {
  /// Creates fixed-size text.
  const BWFixedText(this.text, {super.key, required this.style, this.textAlign});

  /// The text.
  final String text;

  /// Its style, with the colour set.
  final TextStyle style;

  /// Alignment.
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: style, textAlign: textAlign, textScaler: TextScaler.noScaling, maxLines: 1);
}
