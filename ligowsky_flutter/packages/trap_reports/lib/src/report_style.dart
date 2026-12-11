// The colours and text scale a report section is drawn with: white paper at a fixed size in a PDF, the design
// system's light or dark palette at the phone's text size on a screen. Swift carries the same choice in the
// environment (`reportMedium`, `colorScheme`, `dynamicTypeSize`).

import 'package:trap_design/trap_design.dart';

import 'page.dart';

/// Where a report section is drawn.
enum ReportMedium {
  /// Cards on a screen.
  screen,

  /// A printed page.
  paper,
}

/// Colours and text scale of a report section.
final class ReportStyle {
  /// A style from its colours.
  const ReportStyle({
    required this.medium,
    required this.textScale,
    required this.ink,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
    required this.surface,
    required this.surfaceAlt,
    required this.first,
    required this.second,
    required this.lost,
    required this.lostText,
    required this.gold,
  });

  /// The design system's palette [bw] (light or dark) at the phone's text scale. The scale stops at 2: beyond it a
  /// chart's labels would leave no room for the chart.
  factory ReportStyle.screen(BW bw, double textScale) => ReportStyle(
    medium: ReportMedium.screen,
    textScale: textScale.clamp(1, maxTextScale).toDouble(),
    ink: PaperColor.of(bw.ink),
    text: PaperColor.of(bw.text),
    textSecondary: PaperColor.of(bw.textSecondary),
    textMuted: PaperColor.of(bw.textMuted),
    border: PaperColor.of(bw.border),
    surface: PaperColor.of(bw.paper),
    surfaceAlt: PaperColor.of(bw.surfaceAlt),
    first: PaperColor.of(bw.hitFirst.dot),
    second: PaperColor.of(bw.hitSecond.dot),
    lost: PaperColor.of(bw.lost.dot),
    lostText: PaperColor.of(bw.lost.foreground),
    gold: PaperColor.of(bw.hitSecond.foreground),
  );

  /// The largest text scale a section follows.
  static const double maxTextScale = 2;

  /// White paper, light appearance, standard text size.
  static final ReportStyle paper = ReportStyle(
    medium: ReportMedium.paper,
    textScale: 1,
    ink: Paper.ink,
    text: Paper.text,
    textSecondary: Paper.textSecondary,
    textMuted: Paper.textMuted,
    border: Paper.border,
    surface: Paper.white,
    surfaceAlt: Paper.surfaceAlt,
    first: Paper.first,
    second: Paper.second,
    lost: Paper.lost,
    lostText: Paper.lostText,
    gold: PaperColor.of(BW.light.hitSecond.foreground),
  );

  /// Screen or paper.
  final ReportMedium medium;

  /// Multiplies every text size.
  final double textScale;

  /// Big figures.
  final PaperColor ink;

  /// Body text.
  final PaperColor text;

  /// Section labels and legends.
  final PaperColor textSecondary;

  /// Notes.
  final PaperColor textMuted;

  /// Grid lines and rules.
  final PaperColor border;

  /// What the section is drawn on.
  final PaperColor surface;

  /// Alternate rows and tiles inside a card.
  final PaperColor surfaceAlt;

  /// Broken with the 1st barrel.
  final PaperColor first;

  /// Broken with the 2nd barrel.
  final PaperColor second;

  /// Lost.
  final PaperColor lost;

  /// Text on a lost marker.
  final PaperColor lostText;

  /// The word "Gold" among the finishes.
  final PaperColor gold;

  /// Bands and table headers: the brand's deep blue in every appearance.
  PaperColor get brand => Paper.brand;

  /// Text on [brand].
  PaperColor get onBrand => Paper.white;

  /// Bullets and trend bars.
  PaperColor get accent => Paper.accent;

  /// A text style's size at this style's scale.
  double size(BWTextSize style) => style.size * textScale;

  @override
  bool operator ==(Object other) =>
      other is ReportStyle &&
      other.medium == medium &&
      other.textScale == textScale &&
      other.ink == ink &&
      other.text == text &&
      other.surface == surface &&
      other.surfaceAlt == surfaceAlt &&
      other.border == border;

  @override
  int get hashCode => Object.hash(medium, textScale, ink, text, surface, surfaceAlt, border);
}
